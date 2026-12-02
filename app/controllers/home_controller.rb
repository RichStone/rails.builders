class HomeController < ApplicationController
  def index
    @program = Program.current
    @facilitators = User.where(facilitator: true).publicly_visible.avatar_first
    @active_builders = User.active.avatar_first
    @waitlisted_builders = User.waitlisted.avatar_first
    inactive_builders = User.dormant
    @inactive_builders = inactive_builders.avatar_first
    @past_builders = User.og.where.not(enrollment_status: %w[active waitlisted]).where.not(id: inactive_builders.select(:id)).avatar_first
    @community_statistics = CommunityStatistic.current
    sessions = @program.builder_sessions
    @live_session = sessions.active.first
    @upcoming_sessions = sessions.upcoming.limit(3)
  end

  def cohort_stats
    stats = Rails.cache.fetch("public-cohort-stats", expires_in: 1.minute, skip_nil: true) do
      program = Program.first
      if program
        {
          starts: program.countdown_starts_at.iso8601,
          finishes: program.countdown_ends_at.iso8601,
          builders: User.active.count,
          allTime: CommunityStatistic.find_by(id: 1)&.cohort_finishers_count || 0
        }
      end
    end
    return head :not_found unless stats

    expires_in 1.minute, public: true
    render json: stats
  end

  def privacy; end
  def terms; end
end
