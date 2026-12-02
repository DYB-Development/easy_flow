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

    test "does not tell the host app about an unsaved run, a finished run, or a run stopped at a step with no held-until time" do
      flow = waiting_flow
      travel_to(Time.zone.local(2026, 10, 12, 9, 10)) { Runner.new(flow.live_definition).run(Progress::Loose.new(flow, { a: "x" }, nil, { a: Time.zone.local(2026, 10, 12, 9, 0) })) }
      asking = run_waiting_half_an_hour
      asking.advance
      finished = run_waiting_half_an_hour
      travel_to(Time.zone.local(2026, 10, 12, 9, 0)) { finished.record("a", "x") }
      travel_to(Time.zone.local(2026, 10, 12, 9, 31)) { finished.record("b", "x") && finished.advance }

      assert_empty @told
    end

    test "a run held until a time advances as before when the host app sets no hook" do
      EasyFlow.on_held = nil
      run = run_waiting_half_an_hour
      travel_to(Time.zone.local(2026, 10, 12, 9, 0)) { run.record("a", "x") }

      travel_to(Time.zone.local(2026, 10, 12, 9, 10)) { run.advance }

      assert_equal "hold", run.next_step(run.recorded).id
    end

    private

    def run_waiting_half_an_hour
      Run.start(waiting_flow)
    end

    def waiting_flow
      @waiting_flow ||= Definition.create!(host: "dummy", slug: "hold").tap do |flow|
        flow.publish_version(flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "hold", "entry" => "a",
        "nodes" => [ { "id" => "a", "type" => "question", "text" => "A", "options" => [ "x" ] },
                     { "id" => "hold", "type" => "wait", "step" => "a", "minutes" => 30 },
                     { "id" => "b", "type" => "question", "text" => "B", "options" => [ "x" ] } ],
        "edges" => [ { "from" => "a", "to" => "hold" }, { "from" => "hold", "to" => "b" } ] })))
      end
    end
  end
end
