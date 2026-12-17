# frozen_string_literal: true

require "rails_helper"

RSpec.describe Moderator::Dashboard::Report do
  include_context "as admin"

  let(:member) { create(:user) }
  let(:other_member) { create(:user) }
  let(:admin) { create(:admin_user) }
  let(:report) { described_class.new(2.days.ago.to_date, UserLevel::MEMBER) }

  describe "#initialize" do
    it "parses string parameters" do
      parsed = described_class.new("2025-01-15", UserLevel::PRIVILEGED.to_s)
      expect(parsed.min_date).to eq(Date.new(2025, 1, 15))
      expect(parsed.max_level).to eq(UserLevel::PRIVILEGED)
    end

    it "falls back to defaults when parameters are blank" do
      defaulted = described_class.new("", nil)
      expect(defaulted.min_date).to be_within(5.seconds).of(1.week.ago)
      expect(defaulted.max_level).to eq(UserLevel::MEMBER)
    end
  end

  describe "when no records match" do
    it "returns empty results for every section" do
      expect(report.artists).to eq([])
      expect(report.comments).to eq([])
      expect(report.mod_actions).to eq([])
      expect(report.notes).to eq([])
      expect(report.posts).to eq([])
      expect(report.tags).to eq([])
      expect(report.user_feedbacks).to eq([])
      expect(report.wiki_pages).to eq([])
    end
  end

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

    it "limits results to the top 10 users" do
      top_user = create(:user)
      CurrentUser.scoped(top_user) { 2.times { create(:artist) } }
      10.times do
        user = create(:user)
        CurrentUser.scoped(user) { create(:artist) }
      end

      results = report.artists
      expect(results.length).to eq(10)
      expect(results.first.user).to eq(top_user)
      expect(results.first.count).to eq(2)
    end
  end

  describe "#notes" do
    it "counts recent note updates per user within max_level, ordered descending" do
      post = create(:post, uploader: admin)
      CurrentUser.scoped(member) { 2.times { create(:note, post: post) } }
      CurrentUser.scoped(other_member) { create(:note, post: post) }
      CurrentUser.scoped(admin) { create(:note, post: post) }
      old_note = CurrentUser.scoped(other_member) { create(:note, post: post) }
      old_note.versions.update_all(created_at: 1.week.ago)

      results = report.notes
      expect(results.map { |r| [r.user, r.count] }).to eq([
        [member, 2],
        [other_member, 1],
      ])
    end
  end

  describe "#wiki_pages" do
    it "counts recent wiki page updates per user within max_level" do
      CurrentUser.scoped(member) { create(:wiki_page) }
      CurrentUser.scoped(admin) { create(:wiki_page) }
      old_page = CurrentUser.scoped(other_member) { create(:wiki_page) }
      old_page.versions.update_all(created_at: 1.week.ago)

      results = report.wiki_pages
      expect(results.map { |r| [r.user, r.count] }).to eq([[member, 1]])
    end
  end

  describe "#posts" do
    it "counts recent uploads per user within max_level, ordered descending" do
      2.times { create(:post, uploader: member) }
      create(:post, uploader: other_member)
      create(:post, uploader: admin)
      old_post = create(:post, uploader: other_member)
      old_post.update_columns(created_at: 1.week.ago)

      results = report.posts
      expect(results.map { |r| [r.user, r.count] }).to eq([
        [member, 2],
        [other_member, 1],
      ])
    end
  end

  describe "#tags" do
    it "counts recent post version updates per user within max_level, ordered descending" do
      post = create(:post, uploader: admin)
      CurrentUser.scoped(member) { 2.times { create(:post_version, post: post) } }
      CurrentUser.scoped(other_member) { create(:post_version, post: post) }
      CurrentUser.scoped(admin) { create(:post_version, post: post) }
      old_version = CurrentUser.scoped(other_member) { create(:post_version, post: post) }
      old_version.update_columns(updated_at: 1.week.ago)

      results = report.tags
      expect(results.map { |r| [r.user, r.count] }).to eq([
        [member, 2],
        [other_member, 1],
      ])
    end

    it "limits results to the top 10 users" do
      post = create(:post, uploader: admin)
      top_user = create(:user)
      CurrentUser.scoped(top_user) { 2.times { create(:post_version, post: post) } }
      10.times do
        user = create(:user)
        CurrentUser.scoped(user) { create(:post_version, post: post) }
      end

      results = report.tags
      expect(results.length).to eq(10)
      expect(results.first.user).to eq(top_user)
      expect(results.first.count).to eq(2)
    end
  end

  describe "#comments" do
    it "returns negatively scored comments with at least 3 recent votes within max_level, ordered descending" do
      post = create(:post, uploader: admin)

      heavily_voted = CurrentUser.scoped(member) { create(:comment, post: post) }
      heavily_voted.update_columns(score: -4)
      4.times { create(:down_comment_vote, comment: heavily_voted, user: create(:user)) }

      flagged = CurrentUser.scoped(member) { create(:comment, post: post) }
      flagged.update_columns(score: -3)
      3.times { create(:down_comment_vote, comment: flagged, user: create(:user)) }

      few_votes = CurrentUser.scoped(member) { create(:comment, post: post) }
      few_votes.update_columns(score: -2)
      2.times { create(:down_comment_vote, comment: few_votes, user: create(:user)) }

      zero_score = CurrentUser.scoped(member) { create(:comment, post: post) }
      zero_score.update_columns(score: 0)
      3.times { create(:down_comment_vote, comment: zero_score, user: create(:user)) }

      positive = CurrentUser.scoped(member) { create(:comment, post: post) }
      positive.update_columns(score: 3)
      3.times { create(:comment_vote, comment: positive, user: create(:user)) }

      stale = CurrentUser.scoped(member) { create(:comment, post: post) }
      stale.update_columns(score: -3)
      3.times do
        vote = create(:down_comment_vote, comment: stale, user: create(:user))
        vote.update_columns(created_at: 1.week.ago)
      end

      admin_comment = CurrentUser.scoped(admin) { create(:comment, post: post) }
      admin_comment.update_columns(score: -3)
      3.times { create(:down_comment_vote, comment: admin_comment, user: create(:user)) }

      results = report.comments
      expect(results.map { |r| [r.comment, r.count] }).to eq([
        [heavily_voted, 4],
        [flagged, 3],
      ])
    end
  end

  describe "#mod_actions" do
    it "returns the newest 10 decorated mod actions" do
      created = Array.new(12) { create(:mod_action) }

      results = report.mod_actions
      expect(results.map(&:id)).to eq(created.last(10).reverse.map(&:id))
      expect(results.first).to be_a(ModActionDecorator)
    end
  end

  describe "#user_feedbacks" do
    it "returns the newest 10 user feedbacks" do
      created = Array.new(12) { create(:user_feedback, user: member) }

      expect(report.user_feedbacks.map(&:id)).to eq(created.last(10).reverse.map(&:id))
    end
  end
end
