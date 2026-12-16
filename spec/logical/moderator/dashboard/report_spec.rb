# frozen_string_literal: true

require "rails_helper"

RSpec.describe Moderator::Dashboard::Report do
  include_context "as admin"

  let(:member) { create(:user) }
  let(:other_member) { create(:user) }
  let(:admin) { create(:admin_user) }
  let(:report) { described_class.new(2.days.ago.to_date, UserLevel::MEMBER) }

  describe "#artists" do
    it "counts recent artist updates per user within max_level, ordered descending" do
      CurrentUser.scoped(member) { 2.times { create(:artist) } }
      CurrentUser.scoped(other_member) { create(:artist) }
      CurrentUser.scoped(admin) { create(:artist) }
      old_artist = CurrentUser.scoped(other_member) { create(:artist) }
      old_artist.versions.update_all(created_at: 1.week.ago)

      results = report.artists
      expect(results.map { |r| [r.user, r.count] }).to eq([
        [member, 2],
        [other_member, 1],
      ])
    end
  end

  describe "#notes" do
    it "counts recent note updates per user within max_level" do
      post = create(:post, uploader: admin)
      CurrentUser.scoped(member) { create(:note, post: post) }
      CurrentUser.scoped(admin) { create(:note, post: post) }

      results = report.notes
      expect(results.map { |r| [r.user, r.count] }).to eq([[member, 1]])
    end
  end

  describe "#wiki_pages" do
    it "counts recent wiki page updates per user within max_level" do
      CurrentUser.scoped(member) { create(:wiki_page) }
      CurrentUser.scoped(admin) { create(:wiki_page) }

      results = report.wiki_pages
      expect(results.map { |r| [r.user, r.count] }).to eq([[member, 1]])
    end
  end

  describe "#posts" do
    it "counts recent uploads per user within max_level" do
      create(:post, uploader: member)
      create(:post, uploader: admin)
      old_post = create(:post, uploader: other_member)
      old_post.update_columns(created_at: 1.week.ago)

      results = report.posts
      expect(results.map { |r| [r.user, r.count] }).to eq([[member, 1]])
    end
  end

  describe "#tags" do
    it "counts recent post version updates per user within max_level" do
      CurrentUser.scoped(member) { create(:post, uploader: member) }
      CurrentUser.scoped(admin) { create(:post, uploader: admin) }

      results = report.tags
      expect(results.map { |r| [r.user, r.count] }).to eq([[member, 1]])
    end
  end

  describe "#comments" do
    it "returns negatively scored comments with at least 3 recent votes within max_level" do
      post = create(:post, uploader: admin)
      flagged = CurrentUser.scoped(member) { create(:comment, post: post) }
      flagged.update_columns(score: -3)
      3.times { create(:down_comment_vote, comment: flagged, user: create(:user)) }

      few_votes = CurrentUser.scoped(member) { create(:comment, post: post) }
      few_votes.update_columns(score: -2)
      2.times { create(:down_comment_vote, comment: few_votes, user: create(:user)) }

      positive = CurrentUser.scoped(member) { create(:comment, post: post) }
      positive.update_columns(score: 3)
      3.times { create(:comment_vote, comment: positive, user: create(:user)) }

      admin_comment = CurrentUser.scoped(admin) { create(:comment, post: post) }
      admin_comment.update_columns(score: -3)
      3.times { create(:down_comment_vote, comment: admin_comment, user: create(:user)) }

      results = report.comments
      expect(results.map { |r| [r.comment, r.count] }).to eq([[flagged, 3]])
    end
  end

  describe "#mod_actions" do
    it "returns up to 10 decorated mod actions ordered newest first" do
      older = create(:mod_action)
      newer = create(:mod_action)

      results = report.mod_actions
      expect(results.map(&:id)).to eq([newer.id, older.id])
      expect(results.first).to be_a(ModActionDecorator)
    end
  end

  describe "#user_feedbacks" do
    it "returns up to 10 user feedbacks ordered newest first" do
      older = create(:user_feedback, user: member)
      newer = create(:user_feedback, user: member)

      expect(report.user_feedbacks.map(&:id)).to eq([newer.id, older.id])
    end
  end
end
