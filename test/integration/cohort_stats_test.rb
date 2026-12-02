require "test_helper"

class CohortStatsTest < ActionDispatch::IntegrationTest
  test "the public cohort snapshot returns only the homepage aggregates" do
    program = Program.create!(name: "Rails cohort", starts_on: Date.current, ends_on: 2.months.from_now.to_date, capacity: 9)
    User.create!(email: "active@example.com", verified_at: Time.current, enrollment_status: "active")
    User.create!(email: "inactive@example.com", verified_at: Time.current, enrollment_status: "inactive")
    CommunityStatistic.current.update!(cohort_finishers_count: 7)

    get "/cohort-stats.json"

    assert_response :success
    assert_equal "application/json", response.media_type
    assert_equal({
      "starts" => program.countdown_starts_at.iso8601,
      "finishes" => program.countdown_ends_at.iso8601,
      "builders" => 1,
      "allTime" => 7
    }, response.parsed_body)
  end
end
