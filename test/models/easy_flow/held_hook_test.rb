require "test_helper"

module EasyFlow
  class HeldHookTest < ActiveSupport::TestCase
    setup do
      @told = []
      EasyFlow.on_held = ->(run, time) { @told << [ run, time ] }
    end

    teardown { EasyFlow.on_held = nil }

    test "tells the host app the run and the time when an advance leaves a saved run held until a time" do
      run = run_waiting_half_an_hour
      travel_to(Time.zone.local(2026, 10, 12, 9, 0)) { run.record("a", "x") }

      travel_to(Time.zone.local(2026, 10, 12, 9, 10)) { run.advance }

      assert_equal [ [ run, Time.zone.local(2026, 10, 12, 9, 30) ] ], @told
    end

    private

    def run_waiting_half_an_hour
      flow = Definition.create!(host: "dummy", slug: "hold")
      flow.publish_version(flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "hold", "entry" => "a",
        "nodes" => [ { "id" => "a", "type" => "question", "text" => "A", "options" => [ "x" ] },
                     { "id" => "hold", "type" => "wait", "step" => "a", "minutes" => 30 },
                     { "id" => "b", "type" => "question", "text" => "B", "options" => [ "x" ] } ],
        "edges" => [ { "from" => "a", "to" => "hold" }, { "from" => "hold", "to" => "b" } ] })))
      Run.start(flow)
    end
  end
end
