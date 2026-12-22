require "test_helper"

module EasyFlow
  class RunLatestVisitLoadsOneVisitTest < ActiveSupport::TestCase
    test "asking a run with 100 recorded visits for a step's latest visit reads only that one visit's row" do
      flow = Definition.create!(host: "dummy", slug: "latest-loads-one", persists: :each_step).tap do |made|
        made.publish_version(made.definition_versions.create!(number: 1, definition: flowing({ "slug" => "latest-loads-one", "entry" => "a",
          "nodes" => %w[a b].map { |id| { "id" => id, "type" => "question", "text" => id, "options" => [ "x" ] } },
          "edges" => [ { "from" => "a", "to" => "b" }, { "from" => "b", "to" => "a" } ] })))
      end
      visits = (0...100).to_h do |index|
        step = %w[a b][index % 2]
        pass = index / 2 + 1
        [ pass == 1 ? step : "#{step}@#{pass}", { "value" => "x#{index}" } ]
      end
      started = Run.start(flow)
      started.store_visits(visits)
      run = Run.find(started.id)

      reads = []
      subscriber = ActiveSupport::Notifications.subscribe("sql.active_record") do |*, payload|
        reads << payload[:sql] if payload[:sql].match?(/\A\s*SELECT/i) && payload[:sql].include?("easy_flow_step_records")
      end
      latest = run.latest_visit("b")
      ActiveSupport::Notifications.unsubscribe(subscriber)

      assert_equal [ "b@50", "x99" ], latest
      assert reads.all? { |sql| sql.match?(/"key"\s*=/) }, "a read loaded visits without asking for one key: #{reads.inspect}"
    end
  end
end
