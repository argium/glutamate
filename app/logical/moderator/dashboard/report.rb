# frozen_string_literal: true

module Moderator
  module Dashboard
    class Report
      UserCount = Data.define(:user, :count)
      CommentCount = Data.define(:comment, :count)

      attr_reader :min_date, :max_level

      def initialize(min_date, max_level)
        @min_date = min_date.present? ? min_date.to_date : 1.week.ago
        @max_level = max_level.present? ? max_level.to_i : UserLevel::MEMBER
      end

      def artists
        top_user_counts(ArtistVersion, :updater)
      end

      def comments
        ApplicationRecord.without_timeout do
          CommentVote.joins(comment: :creator)
                     .where(comments: { score: ...0 })
                     .where("comment_votes.created_at > ?", min_date)
                     .where(users: { level: ..max_level })
                     .group(:comment)
                     .having("count(*) >= 3")
                     .order(Arel.sql("count(*) desc"))
                     .limit(10)
                     .count
                     .map { |comment, count| CommentCount.new(comment, count) }
        end
      end

      def mod_actions
        ApplicationRecord.without_timeout do
          ModActionDecorator.decorate_collection(
            ModAction.includes(:creator).order(id: :desc).limit(10),
          )
        end
      end

      def notes
        top_user_counts(NoteVersion, :updater)
      end

      def tags
        PostVersion.where("updated_at > ?", min_date)
                   .group(:updater)
                   .count
                   .filter_map { |user, count| UserCount.new(user, count) if user.level <= max_level }
                   .sort_by(&:count)
                   .reverse
                   .take(10)
      end

      def posts
        top_user_counts(Post, :uploader)
      end

      def user_feedbacks
        ApplicationRecord.without_timeout do
          UserFeedback.includes(:user).order(id: :desc).limit(10)
        end
      end

      def wiki_pages
        top_user_counts(WikiPageVersion, :updater)
      end

      private

      def top_user_counts(model, association)
        ApplicationRecord.without_timeout do
          model.joins(association)
               .where("#{model.table_name}.created_at > ?", min_date)
               .where(users: { level: ..max_level })
               .group(association)
               .order(Arel.sql("count(*) desc"))
               .limit(10)
               .count
               .map { |user, count| UserCount.new(user, count) }
        end
      end
    end
  end
end
