require "test_helper"

module EasyFlow
  class RunTest < ActiveSupport::TestCase
    include ActiveJob::TestHelper

    test "going back removes the last answer along the path, not the last in list order" do
      flow = Definition.create!(host: "dummy", slug: "jump")
      flow.definition_versions.create!(number: 1, definition: flowing({
        "slug" => "jump", "entry" => "a",
        "nodes" => [
          { "id" => "a", "type" => "question", "text" => "A", "options" => [ "x" ] },
          { "id" => "b", "type" => "question", "text" => "B", "options" => [ "x" ] },
          { "id" => "c", "type" => "question", "text" => "C", "options" => [ "x" ] }
        ],
        "edges" => [ { "from" => "a", "to" => "c" }, { "from" => "c", "to" => "b" } ]
      }))
      flow.publish_version(flow.definition_versions.first)
      response = Run.start(flow)
      %w[a c b].each { |step| response.record(step, "x") }

      response.discard_last

      assert_equal({ a: "x", c: "x" }, response.reload.recorded)
    end

    def timed_run
      flow = Definition.create!(host: "dummy", slug: "timed")
      flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "timed", "entry" => "a", "nodes" => [ { "id" => "a", "type" => "question", "text" => "A", "options" => [ "x" ] } ] }))
      flow.publish_version(flow.definition_versions.first)
      Run.start(flow)
    end

    test "keeps each step visit's value and the time it completed together in one entry" do
      response = timed_run

      travel_to(Time.zone.local(2026, 10, 12, 9, 30)) { response.record("a", "x") }

      assert_equal({ "a" => { "value" => "x", "completed_at" => "2026-10-12T09:30:00Z" } }, response.reload.stored_visits)
    end

    test "a step with a run count of 0 that finishes with a pass has its run count set to 1" do
      response = timed_run

      response.record("a", { "result" => "passed" })

      assert_equal 1, response.reload.run_count(:a)
    end

    test "a step with a run count of 0 that finishes with a failure has its run count set to 1" do
      response = timed_run

      response.record("a", { "result" => "failed", "reason" => "the lookup timed out" })

      assert_equal 1, response.reload.run_count(:a)
    end

    test "a step that has run 2 times has its run count set to 3 when it finishes a third run" do
      response = timed_run
      response.record("a", { "result" => "passed" })
      response.record("a@2", { "result" => "passed" })

      response.record("a@3", { "result" => "passed" })

      assert_equal 3, response.reload.run_count(:a)
    end

    test "a run loaded fresh from storage holds a step's saved run count of 3" do
      response = timed_run
      3.times { response.record("a", { "result" => "passed" }) }

      assert_equal 3, Run.find(response.id).run_count(:a)
    end

    test "inspecting a run shows a count of 3 for a step that has run 3 times" do
      response = timed_run
      %w[a a@2 a@3].each { |visit| response.record(visit, { "result" => "passed" }) }

      assert_match(/run_counts: \{\s*"a"\s*=>\s*3\s*\}/, Run.find(response.id).inspect)
    end

    test "inspecting a run shows a count of 3 for a step that passed once and failed twice" do
      response = timed_run
      response.record("a", { "result" => "failed", "reason" => "the lookup timed out" })
      response.record("a@2", { "result" => "failed", "reason" => "the lookup timed out" })
      response.record("a@3", { "result" => "passed" })

      assert_match(/run_counts: \{\s*"a"\s*=>\s*3\s*\}/, Run.find(response.id).inspect)
    end

    test "asking a run with 10 recorded steps for its next step does not replay the run from its first step" do
      routed = []
      EasyFlow.step(:traced_question) { awaits_input; route { |node, _state| routed << node.id; nil } }
      ids = (1..11).map { |number| "s#{number}" }
      flow = Definition.create!(host: "dummy", slug: "long")
      flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "long", "entry" => "s1",
        "nodes" => ids.map { |id| { "id" => id, "type" => "traced_question" } },
        "edges" => ids.each_cons(2).map { |from, to| { "from" => from, "to" => to } } }))
      flow.publish_version(flow.definition_versions.first)
      response = Run.start(flow)
      ids.first(10).each { |id| response.record(id, "x") }
      loaded = Run.find(response.id)
      routed.clear

      loaded.next_step(loaded.recorded)

      assert_empty routed - [ "s10" ]
    end

    def pipeline_flow
      EasyFlow.step(:reported_step) { awaits_input; waits_until { |_node, _state| false }; route { |node, state| state[node.id].is_a?(Hash) ? state[node.id]["result"] : nil } }
      ids = (1..10).map { |number| "s#{number}" }
      published("pipeline", nodes: [ { "id" => "start", "type" => "start" } ] + ids.map { |id| { "id" => id, "type" => "reported_step" } } +
        [ { "id" => "enough", "type" => "compare", "step" => "s10", "output" => "pass", "comparison" => "at least", "amount" => 20 }, { "id" => "done", "type" => "terminal", "output" => "built" } ],
        edges: [ { "from" => "start", "to" => "s1" } ] + ids.each_cons(2).map { |from, to| { "from" => from, "to" => to, "on" => "passed" } } +
          [ { "from" => "s10", "to" => "enough", "on" => "passed" }, { "from" => "enough", "to" => "done", "on" => "true" }, { "from" => "enough", "to" => "s1", "on" => "false" } ])
    end

    def pipeline_run(flow, steps)
      visits = (0...steps).to_h do |index|
        pass = index / 10 + 1
        id = "s#{index % 10 + 1}"
        [ pass == 1 ? id : "#{id}@#{pass}", { "value" => { "result" => "passed", "pass" => pass }, "completed_at" => Time.current.utc.iso8601 } ]
      end
      Run.start(flow).tap { |run| run.store_visits(visits) }
    end

    def fastest_seconds(runs, samples: 60)
      originals = runs.map { |run| run.reload.stored_visits }
      timed = Array.new(samples + 5) do
        runs.zip(originals).map do |run, original|
          started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
          yield Run.find(run.id)
          Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
        ensure
          Run.find(run.id).store_visits(original)
        end
      end
      timed.drop(5).transpose.map(&:min)
    end

    test "asking a run with 99 recorded steps for its next step takes about the same time as asking a run with 1 recorded step" do
      flow = pipeline_flow
      short, long = fastest_seconds([ pipeline_run(flow, 1), pipeline_run(flow, 99) ]) { |run| run.next_step }

      assert_operator long, :<, short * 2
    end

    test "asking a run with 100 recorded steps for its next step takes within twice the time of asking a run with 5 recorded steps" do
      flow = pipeline_flow
      five, hundred = fastest_seconds([ pipeline_run(flow, 5), pipeline_run(flow, 100) ]) { |run| run.next_step }

      assert_operator hundred, :<, five * 2
    end

    test "recording a finished step on a run with 100 recorded steps takes within three times the time of recording one on a run with 5 recorded steps" do
      flow = pipeline_flow
      five, hundred = pipeline_run(flow, 5), pipeline_run(flow, 100)
      steps = { five.id => "s6", hundred.id => "s1@11" }
      on_five, on_hundred = fastest_seconds([ five, hundred ]) { |run| run.record(steps.fetch(run.id), { "result" => "passed", "pass" => 11 }) }

      assert_operator on_hundred, :<, on_five * 3
    end

    test "recording the hundredth finished step of a run takes within three times the time of recording the first step of a run" do
      flow = pipeline_flow
      empty, ninety_nine = pipeline_run(flow, 0), pipeline_run(flow, 99)
      steps = { empty.id => "s1", ninety_nine.id => "s10@10" }
      on_first, on_hundredth = fastest_seconds([ empty, ninety_nine ]) { |run| run.record(steps.fetch(run.id), { "result" => "passed", "pass" => 10 }) }

      assert_operator on_hundredth, :<, on_first * 3
    end

    test "moving on a run with 100 recorded steps takes within twice the time of moving on a run with 5 recorded steps" do
      flow = pipeline_flow
      five, hundred = fastest_seconds([ pipeline_run(flow, 5), pipeline_run(flow, 100) ], &:advance)

      assert_operator hundred, :<, five * 2
    end

    test "asking a run with 100 recorded steps for its ready steps takes within twice the time of asking a run with 5 recorded steps" do
      flow = pipeline_flow
      five, hundred = fastest_seconds([ pipeline_run(flow, 5), pipeline_run(flow, 100) ], &:ready_steps)

      assert_operator hundred, :<, five * 2
    end

    test "the calls a host makes on one step report take within twice the time on a run with 100 recorded steps as on a run with 5 recorded steps" do
      flow = pipeline_flow
      five, hundred = pipeline_run(flow, 5), pipeline_run(flow, 100)
      steps = { five.id => "s6", hundred.id => "s1@11" }
      on_five, on_hundred = fastest_seconds([ five, hundred ]) do |run|
        run.record(steps.fetch(run.id), { "result" => "passed", "pass" => 11 })
        run.advance
        run.next_step
        ended = run.ended_at_end?
        run.stopped_on_loop
        run.output if ended
        run.ready_steps
      end

      assert_operator on_hundred, :<, on_five * 2
    end

    test "the next step of a run with 10 recorded steps around a loop is computed from its last finished step and its stored run counts alone" do
      routed = []
      EasyFlow.step(:traced_loop_question) { awaits_input; route { |node, _state| routed << node.id; "again" if node.id == "s5" } }
      ids = (1..5).map { |number| "s#{number}" }
      flow = Definition.create!(host: "dummy", slug: "long-loop")
      flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "long-loop", "entry" => "s1",
        "nodes" => ids.map { |id| { "id" => id, "type" => "traced_loop_question" } },
        "edges" => ids.each_cons(2).map { |from, to| { "from" => from, "to" => to } } + [ { "from" => "s5", "to" => "s1", "on" => "again" } ] }))
      flow.publish_version(flow.definition_versions.first)
      response = Run.start(flow)
      (ids + ids.map { |id| "#{id}@2" }).each { |visit| response.record(visit, { "result" => "passed" }) }
      loaded = Run.find(response.id)
      routed.clear

      following = loaded.next_step(loaded.recorded)

      assert_equal [ "s1@3", [] ], [ following&.id, routed.uniq ]
    end

    test "a retrying step with a stored run count of 2 does not retry on a count of its recorded visits" do
      publish = lambda do |slug, nodes, edges|
        Definition.create!(host: "dummy", slug: slug).tap do |flow|
          flow.publish_version(flow.definition_versions.create!(number: 1, definition: { "slug" => slug, "entry" => "start", "nodes" => nodes, "edges" => edges }))
        end
      end
      quizzes = %w[history science].map { |slug| publish.call(slug, [ { "id" => "start", "type" => "start" }, { "id" => "done", "type" => "terminal" } ], [ { "from" => "start", "to" => "done" } ]) }
      event = publish.call("event",
        [ { "id" => "start", "type" => "start" }, { "id" => "play", "type" => "play_flows", "flows" => quizzes.map { |quiz| quiz.id.to_s } },
          { "id" => "after", "type" => "question", "text" => "Again?", "options" => [ "no" ] } ],
        [ { "from" => "start", "to" => "play" }, { "from" => "play", "to" => "after" } ])
      response = Run.start(event)
      response.store_visits({ "play" => { "value" => "ended", "completed_at" => Time.current.utc.iso8601, "run_count" => 2 } })
      loaded = Run.find(response.id)

      assert_equal "after", loaded.next_step(loaded.recorded)&.id
    end

    test "a loop whose step has a stored run count of 2 takes its next pass from that count, not from counting back through the run" do
      EasyFlow.step(:counted_loop_question) { awaits_input; route { |node, _state| "again" if node.id == "b" } }
      flow = Definition.create!(host: "dummy", slug: "counted-loop")
      flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "counted-loop", "entry" => "a",
        "nodes" => %w[a b].map { |id| { "id" => id, "type" => "counted_loop_question" } },
        "edges" => [ { "from" => "a", "to" => "b" }, { "from" => "b", "to" => "a", "on" => "again" } ] }))
      flow.publish_version(flow.definition_versions.first)
      response = Run.start(flow)
      2.times { %w[a b].each { |step| response.record(step, { "result" => "passed" }) } }
      loaded = Run.find(response.id)

      assert_equal "a@3", loaded.next_step(loaded.recorded)&.id
    end

    test "a loop whose step has a stored run count of 2 is checked for a pass with nothing new from that count, not by counting back through the run" do
      routed = []
      EasyFlow.step(:traced_pass) { process { |_node, _state| { "result" => "passed" } }; route { |node, _state| routed << node.id; nil } }
      flow = Definition.create!(host: "dummy", slug: "counted-circling")
      flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "counted-circling", "entry" => "a",
        "nodes" => %w[a b c].map { |id| { "id" => id, "type" => "traced_pass" } },
        "edges" => [ { "from" => "a", "to" => "b" }, { "from" => "b", "to" => "c" }, { "from" => "c", "to" => "b" } ] }))
      flow.publish_version(flow.definition_versions.first)
      response = Run.start(flow)
      visit = { "value" => { "result" => "passed" }, "completed_at" => Time.current.utc.iso8601 }
      response.store_visits({ "a" => visit, "b" => visit.merge("run_count" => 2), "c" => visit.merge("run_count" => 2) })
      loaded = Run.find(response.id)
      routed.clear

      assert_equal [ "b", [] ], [ loaded.stopped_on_loop, routed.uniq ]
    end

    test "a loop is not said to have stopped a run while an earlier step is left unrun behind later ones recorded first" do
      EasyFlow.step(:ahead_pass) { process { |_node, _state| { "result" => "passed" } } }
      flow = Definition.create!(host: "dummy", slug: "ahead-circling")
      flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "ahead-circling", "entry" => "a",
        "nodes" => %w[a b c].map { |id| { "id" => id, "type" => "ahead_pass" } },
        "edges" => [ { "from" => "a", "to" => "b" }, { "from" => "b", "to" => "c" }, { "from" => "c", "to" => "b" } ] }))
      flow.publish_version(flow.definition_versions.first)
      response = Run.start(flow)
      %w[b c].each { |step| response.record(step, { "result" => "passed" }) }

      assert_nil response.stopped_on_loop
    end

    test "a loop with nothing new recorded in its pass stops after that one pass, as in 0.60.0, without replaying the run" do
      routed = []
      EasyFlow.step(:traced_single_pass) { process { |_node, _state| { "result" => "passed" } }; route { |node, _state| routed << node.id; nil } }
      flow = Definition.create!(host: "dummy", slug: "single-pass-circling")
      flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "single-pass-circling", "entry" => "a",
        "nodes" => %w[a b c].map { |id| { "id" => id, "type" => "traced_single_pass" } },
        "edges" => [ { "from" => "a", "to" => "b" }, { "from" => "b", "to" => "c" }, { "from" => "c", "to" => "b" } ] }))
      flow.publish_version(flow.definition_versions.first)
      response = Run.start(flow)
      %w[a b c].each { |step| response.record(step, { "result" => "passed" }) }
      loaded = Run.find(response.id)
      routed.clear

      following = loaded.next_step(loaded.recorded)

      assert_equal [ nil, [] ], [ following&.id, routed.uniq ]
    end

    test "a run whose last answered step leads through a routing step to its End step has no ready steps, without replaying the run" do
      routed = []
      EasyFlow.step(:traced_final_report) { awaits_input; route { |node, state| routed << node.id; state[node.id]["result"] } }
      flow = published("final-report", nodes: [ { "id" => "start", "type" => "start" } ] + %w[a b].map { |id| { "id" => id, "type" => "traced_final_report" } } +
        [ { "id" => "enough", "type" => "compare", "step" => "b", "output" => "pass", "comparison" => "at least", "amount" => 1 }, { "id" => "done", "type" => "terminal" } ],
        edges: [ { "from" => "start", "to" => "a" }, { "from" => "a", "to" => "b", "on" => "passed" }, { "from" => "b", "to" => "enough", "on" => "passed" },
                 { "from" => "enough", "to" => "done", "on" => "true" }, { "from" => "enough", "to" => "a", "on" => "false" } ])
      response = Run.start(flow)
      %w[a b].each { |step| response.record(step, { "result" => "passed", "pass" => 1 }) }
      loaded = Run.find(response.id)
      routed.clear

      assert_equal [ [], [] ], [ loaded.ready_steps, routed.uniq ]
    end

    test "a run whose last answered step leads through a routing step to its End step was not stopped by a loop, without replaying the run" do
      routed = []
      EasyFlow.step(:traced_ending_answer) { awaits_input; route { |node, state| routed << node.id; state[node.id]["result"] } }
      flow = published("ending-answer", nodes: [ { "id" => "start", "type" => "start" } ] + %w[a b].map { |id| { "id" => id, "type" => "traced_ending_answer" } } +
        [ { "id" => "enough", "type" => "compare", "step" => "b", "output" => "pass", "comparison" => "at least", "amount" => 1 }, { "id" => "done", "type" => "terminal" } ],
        edges: [ { "from" => "start", "to" => "a" }, { "from" => "a", "to" => "b", "on" => "passed" }, { "from" => "b", "to" => "enough", "on" => "passed" },
                 { "from" => "enough", "to" => "done", "on" => "true" }, { "from" => "enough", "to" => "a", "on" => "false" } ])
      response = Run.start(flow)
      %w[a b].each { |step| response.record(step, { "result" => "passed", "pass" => 1 }) }
      loaded = Run.find(response.id)
      routed.clear

      assert_equal [ nil, [] ], [ loaded.stopped_on_loop, routed.uniq ]
    end

    test "a loop whose last step acts and leads back to an answered step finds its next step without replaying the run" do
      routed = []
      EasyFlow.step(:traced_answer) { awaits_input; route { |node, _state| routed << node.id; nil } }
      EasyFlow.step(:traced_write) { process { |_node, _state| { "result" => "passed" } }; route { |node, _state| routed << node.id; nil } }
      flow = published("acting-loop", nodes: [ { "id" => "start", "type" => "start" }, { "id" => "a", "type" => "traced_answer" }, { "id" => "w", "type" => "traced_write" } ],
        edges: [ { "from" => "start", "to" => "a" }, { "from" => "a", "to" => "w" }, { "from" => "w", "to" => "a" } ])
      response = Run.start(flow)
      %w[a w a@2 w@2].each { |visit| response.record(visit, { "result" => "passed" }) }
      loaded = Run.find(response.id)
      routed.clear

      following = loaded.next_step(loaded.recorded)

      assert_equal [ "a@3", [] ], [ following&.id, routed.uniq ]
    end

    test "a loop whose last step acts and leads through a routing step back to an answered step finds its next step without replaying the run" do
      routed = []
      EasyFlow.step(:traced_routed_answer) { awaits_input; route { |node, _state| routed << node.id; nil } }
      EasyFlow.step(:traced_routed_write) { process { |_node, _state| { "result" => "passed" } }; route { |node, _state| routed << node.id; nil } }
      flow = published("acting-routed-loop", nodes: [ { "id" => "start", "type" => "start" }, { "id" => "a", "type" => "traced_routed_answer" }, { "id" => "w", "type" => "traced_routed_write" },
        { "id" => "enough", "type" => "compare", "step" => "a", "output" => "pass", "comparison" => "at least", "amount" => 3 }, { "id" => "done", "type" => "terminal" } ],
        edges: [ { "from" => "start", "to" => "a" }, { "from" => "a", "to" => "w" }, { "from" => "w", "to" => "enough" },
                 { "from" => "enough", "to" => "a", "on" => "false" }, { "from" => "enough", "to" => "done", "on" => "true" } ])
      response = Run.start(flow)
      [ [ "a", 1 ], [ "w", 1 ], [ "a@2", 2 ], [ "w@2", 2 ] ].each { |visit, pass| response.record(visit, { "result" => "passed", "pass" => pass }) }
      loaded = Run.find(response.id)
      routed.clear

      following = loaded.next_step(loaded.recorded)

      assert_equal [ "a@3", [] ], [ following&.id, routed.uniq ]
    end

    test "a run whose last step acts and leads through a routing step to its End step was not stopped by a loop, without replaying the run" do
      routed = []
      EasyFlow.step(:traced_ending_question) { awaits_input; route { |node, _state| routed << node.id; nil } }
      EasyFlow.step(:traced_ending_write) { process { |_node, _state| { "result" => "passed" } }; route { |node, _state| routed << node.id; nil } }
      flow = published("acting-ending", nodes: [ { "id" => "start", "type" => "start" }, { "id" => "a", "type" => "traced_ending_question" }, { "id" => "w", "type" => "traced_ending_write" },
        { "id" => "enough", "type" => "compare", "step" => "w", "output" => "pass", "comparison" => "at least", "amount" => 1 }, { "id" => "done", "type" => "terminal" } ],
        edges: [ { "from" => "start", "to" => "a" }, { "from" => "a", "to" => "w" }, { "from" => "w", "to" => "enough" },
                 { "from" => "enough", "to" => "a", "on" => "false" }, { "from" => "enough", "to" => "done", "on" => "true" } ])
      response = Run.start(flow)
      response.record("a", "x")
      response.record("w", { "result" => "passed", "pass" => 1 })
      loaded = Run.find(response.id)
      routed.clear

      assert_equal [ nil, [] ], [ loaded.stopped_on_loop, routed.uniq ]
    end

    test "a run that ended at an End step says how it ended as in 0.60.0, without replaying the run" do
      routed = []
      EasyFlow.step(:traced_ending_pass) { process { |_node, _state| { "result" => "passed" } }; route { |node, _state| routed << node.id; nil } }
      flow = Definition.create!(host: "dummy", slug: "traced-ending")
      flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "traced-ending", "entry" => "a",
        "nodes" => %w[a b c].map { |id| { "id" => id, "type" => "traced_ending_pass" } } + [ { "id" => "done", "type" => "terminal", "output" => "bought", "mark" => "success" } ],
        "edges" => [ { "from" => "a", "to" => "b" }, { "from" => "b", "to" => "c" }, { "from" => "c", "to" => "done" } ] }))
      flow.publish_version(flow.definition_versions.first)
      response = Run.start(flow)
      %w[a b c].each { |step| response.record(step, { "result" => "passed" }) }
      loaded = Run.find(response.id)
      routed.clear

      how_it_ended = [ loaded.ended_at_end?, loaded.end_mark, loaded.output ]

      assert_equal [ [ true, "success", "bought" ], [] ], [ how_it_ended, routed.uniq ]
    end

    test "a run that a loop stopped says how it ended as in 0.60.0, without replaying the run" do
      routed = []
      EasyFlow.step(:traced_stopped_pass) { process { |_node, _state| { "result" => "passed" } }; route { |node, _state| routed << node.id; nil } }
      flow = Definition.create!(host: "dummy", slug: "traced-stopped")
      flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "traced-stopped", "entry" => "a",
        "nodes" => %w[a b c].map { |id| { "id" => id, "type" => "traced_stopped_pass" } },
        "edges" => [ { "from" => "a", "to" => "b" }, { "from" => "b", "to" => "c" }, { "from" => "c", "to" => "b" } ] }))
      flow.publish_version(flow.definition_versions.first)
      response = Run.start(flow)
      %w[a b c].each { |step| response.record(step, { "result" => "passed" }) }
      loaded = Run.find(response.id)
      routed.clear

      how_it_ended = [ loaded.stopped_on_loop, loaded.ended_at_end?, loaded.end_mark, loaded.output ]

      assert_equal [ [ "b", false, nil, nil ], [] ], [ how_it_ended, routed.uniq ]
    end

    test "a run that a loop stopped through a routing step gives its output as in 0.60.0, without replaying the run" do
      routed = []
      EasyFlow.step(:traced_stopped_output_pass) { process { |_node, _state| { "result" => "passed" } }; route { |node, _state| routed << node.id; nil } }
      EasyFlow.step(:stopped_output_gate) { route { |_node, _state| "again" } }
      flow = Definition.create!(host: "dummy", slug: "traced-stopped-output")
      flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "traced-stopped-output", "entry" => "a",
        "nodes" => %w[a b c].map { |id| { "id" => id, "type" => "traced_stopped_output_pass" } } +
                   [ { "id" => "gate", "type" => "stopped_output_gate" } ],
        "edges" => [ { "from" => "a", "to" => "b" }, { "from" => "b", "to" => "c" }, { "from" => "c", "to" => "gate" },
                     { "from" => "gate", "to" => "b", "on" => "again" } ] }))
      flow.publish_version(flow.definition_versions.first)
      response = Run.start(flow)
      %w[a b c].each { |step| response.record(step, { "result" => "passed" }) }
      loaded = Run.find(response.id)
      routed.clear

      output = loaded.output

      assert_equal [ nil, [] ], [ output, routed.uniq ]
    end

    test "a run that reached its End step through a routing step gives its output as in 0.60.0, without replaying the run" do
      routed = []
      EasyFlow.step(:traced_output_pass) { process { |_node, _state| { "result" => "passed" } }; route { |node, _state| routed << node.id; nil } }
      EasyFlow.step(:output_gate) { route { |_node, _state| "yes" } }
      flow = Definition.create!(host: "dummy", slug: "traced-output")
      flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "traced-output", "entry" => "a",
        "nodes" => %w[a b c].map { |id| { "id" => id, "type" => "traced_output_pass" } } +
                   [ { "id" => "gate", "type" => "output_gate" },
                     { "id" => "done", "type" => "terminal", "output" => "bought" },
                     { "id" => "other", "type" => "terminal", "output" => "declined" } ],
        "edges" => [ { "from" => "a", "to" => "b" }, { "from" => "b", "to" => "c" }, { "from" => "c", "to" => "gate" },
                     { "from" => "gate", "to" => "other", "on" => "no" }, { "from" => "gate", "to" => "done", "on" => "yes" } ] }))
      flow.publish_version(flow.definition_versions.first)
      response = Run.start(flow)
      %w[a b c].each { |step| response.record(step, { "result" => "passed" }) }
      loaded = Run.find(response.id)
      routed.clear

      output = loaded.output

      assert_equal [ "bought", [] ], [ output, routed.uniq ]
    end

    test "saves the time each step visit completed" do
      response = timed_run

      travel_to(Time.zone.local(2026, 10, 12, 9, 30)) { response.record("a", "x") }

      assert_equal({ a: Time.zone.local(2026, 10, 12, 9, 30) }, response.reload.completed_at)
    end

    test "reading the completion time of one step returns that step's time keyed by the step" do
      response = timed_run
      travel_to(Time.zone.local(2026, 10, 12, 9, 30)) { response.record("a", "x") }

      assert_equal({ a: Time.zone.local(2026, 10, 12, 9, 30) }, response.reload.completed_at("a"))
    end

    test "reading the completion times of 2 named steps returns the time of each of those steps" do
      flow = Definition.create!(host: "dummy", slug: "three-timed")
      flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "three-timed", "entry" => "a",
        "nodes" => %w[a b c].map { |id| { "id" => id, "type" => "question", "text" => id.upcase, "options" => [ "x" ] } },
        "edges" => [ { "from" => "a", "to" => "b" }, { "from" => "b", "to" => "c" } ] }))
      flow.publish_version(flow.definition_versions.first)
      response = Run.start(flow)
      travel_to(Time.zone.local(2026, 10, 12, 9, 30)) { response.record("a", "x") }
      travel_to(Time.zone.local(2026, 10, 12, 10, 0)) { response.record("b", "x") }
      travel_to(Time.zone.local(2026, 10, 12, 10, 30)) { response.record("c", "x") }

      times = response.reload.completed_at("a", "c")

      assert_equal({ a: Time.zone.local(2026, 10, 12, 9, 30), c: Time.zone.local(2026, 10, 12, 10, 30) }, times)
    end

    test "reading every completion time leaves out visits that have no completion time" do
      response = timed_run
      response.store_visits({
        "a" => { "value" => "x", "completed_at" => "2026-10-12T09:30:00Z" },
        "b" => { "value" => "y" }
      })

      assert_equal({ a: Time.zone.local(2026, 10, 12, 9, 30) }, response.reload.completed_at)
    end

    test "saves a separate time for each later visit to the same step" do
      response = timed_run
      travel_to(Time.zone.local(2026, 10, 12, 9, 30)) { response.record("a", "x") }

      travel_to(Time.zone.local(2026, 10, 12, 10, 0)) { response.record("a@2", "x") }

      assert_equal({ a: Time.zone.local(2026, 10, 12, 9, 30), "a@2": Time.zone.local(2026, 10, 12, 10, 0) }, response.reload.completed_at)
    end

    test "going back removes the last value's completion time with it" do
      response = timed_run
      response.record("a", "x")

      response.discard_last

      assert_empty response.reload.completed_at
    end

    def run_routing_on_time
      flow = Definition.create!(host: "dummy", slug: "evening")
      flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "evening", "entry" => "a",
        "nodes" => [ { "id" => "a", "type" => "question", "text" => "A", "options" => [ "x" ] },
                     { "id" => "late", "type" => "compare", "step" => "a", "output" => "completed_hour", "comparison" => "at least", "amount" => 17 },
                     { "id" => "evening", "type" => "question", "text" => "E", "options" => [ "x" ] },
                     { "id" => "day", "type" => "question", "text" => "D", "options" => [ "x" ] } ],
        "edges" => [ { "from" => "a", "to" => "late" }, { "from" => "late", "to" => "evening", "on" => "true" }, { "from" => "late", "to" => "day", "on" => "false" } ] }))
      flow.publish_version(flow.definition_versions.first)
      Run.start(flow)
    end

    test "routes its next step on the times its step visits completed" do
      response = run_routing_on_time
      travel_to(Time.zone.local(2026, 10, 12, 18, 0)) { response.record("a", "x") }

      assert_equal "evening", response.next_step(response.recorded).id
    end

    test "moving a run on routes its steps that act on their own by the times its step visits completed" do
      flow = Definition.create!(host: "dummy", slug: "tally")
      flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "tally", "entry" => "a",
        "nodes" => [ { "id" => "a", "type" => "question", "text" => "A", "options" => [ "x" ] },
                     { "id" => "late", "type" => "compare", "step" => "a", "output" => "completed_hour", "comparison" => "at least", "amount" => 17 },
                     { "id" => "evening", "type" => "count", "step" => "a" },
                     { "id" => "day", "type" => "count", "step" => "a" } ],
        "edges" => [ { "from" => "a", "to" => "late" }, { "from" => "late", "to" => "evening", "on" => "true" }, { "from" => "late", "to" => "day", "on" => "false" } ] }))
      flow.publish_version(flow.definition_versions.first)
      response = Run.start(flow)
      travel_to(Time.zone.local(2026, 10, 12, 18, 0)) { response.record("a", "x") }

      response.advance

      assert_equal %i[a evening], response.reload.recorded.keys
    end

    test "going back removes the last value along the route its completion times took" do
      response = run_routing_on_time
      travel_to(Time.zone.local(2026, 10, 12, 18, 0)) { response.record("a", "x") }
      response.record("evening", "x")

      response.discard_last

      assert_equal({ a: "x" }, response.reload.recorded)
    end

    test "gives the output of the end its completion times led to" do
      flow = Definition.create!(host: "dummy", slug: "ends")
      flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "ends", "entry" => "a",
        "nodes" => [ { "id" => "a", "type" => "question", "text" => "A", "options" => [ "x" ] },
                     { "id" => "late", "type" => "compare", "step" => "a", "output" => "completed_hour", "comparison" => "at least", "amount" => 17 },
                     { "id" => "evening", "type" => "terminal", "output" => "evening" },
                     { "id" => "day", "type" => "terminal", "output" => "day" } ],
        "edges" => [ { "from" => "a", "to" => "late" }, { "from" => "late", "to" => "evening", "on" => "true" }, { "from" => "late", "to" => "day", "on" => "false" } ] }))
      flow.publish_version(flow.definition_versions.first)
      response = Run.start(flow)
      travel_to(Time.zone.local(2026, 10, 12, 18, 0)) { response.record("a", "x") }

      assert_equal "evening", response.output
    end

    def run_waiting_half_an_hour
      flow = Definition.create!(host: "dummy", slug: "hold")
      flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "hold", "entry" => "a",
        "nodes" => [ { "id" => "a", "type" => "question", "text" => "A", "options" => [ "x" ] },
                     { "id" => "hold", "type" => "wait", "step" => "a", "minutes" => 30 },
                     { "id" => "b", "type" => "question", "text" => "B", "options" => [ "x" ] } ],
        "edges" => [ { "from" => "a", "to" => "hold" }, { "from" => "hold", "to" => "b" } ] }))
      flow.publish_version(flow.definition_versions.first)
      Run.start(flow)
    end

    test "a run on a Wait step moves past it when moved on once its time has come" do
      response = run_waiting_half_an_hour
      travel_to(Time.zone.local(2026, 10, 12, 9, 0)) { response.record("a", "x") }

      travel_to(Time.zone.local(2026, 10, 12, 9, 31)) { response.advance }

      assert_equal "b", response.next_step(response.recorded).id
    end

    test "a run on a Wait step stays on it when moved on before its time" do
      response = run_waiting_half_an_hour
      travel_to(Time.zone.local(2026, 10, 12, 9, 0)) { response.record("a", "x") }

      travel_to(Time.zone.local(2026, 10, 12, 9, 10)) { response.advance }

      assert_equal "hold", response.next_step(response.recorded).id
    end

    test "says the time a Wait step is holding it until" do
      response = run_waiting_half_an_hour
      travel_to(Time.zone.local(2026, 10, 12, 9, 0)) { response.record("a", "x") }

      assert_equal Time.zone.local(2026, 10, 12, 9, 30), response.held_until
    end

    test "says the time a host step type declares it is holding the run until" do
      EasyFlow.step(:remind_later) { waits_until { |_node, _state| false }; holds_until { |_node, _state, times| times["a"] + 2.hours } }
      response = Run.start(published("reminding",
        nodes: [ { "id" => "start", "type" => "start" }, { "id" => "a", "type" => "question", "text" => "A", "options" => [ "x" ] }, { "id" => "remind", "type" => "remind_later" } ],
        edges: [ { "from" => "start", "to" => "a" }, { "from" => "a", "to" => "remind" } ]))
      travel_to(Time.zone.local(2026, 10, 12, 9, 0)) { response.record("a", "x") }

      assert_equal Time.zone.local(2026, 10, 12, 11, 0), response.held_until
    end

    def run_routing_to_an_end
      flow = Definition.create!(host: "dummy", slug: "finishing")
      flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "finishing", "entry" => "a",
        "nodes" => [ { "id" => "a", "type" => "question", "text" => "A", "options" => [ "x" ] }, { "id" => "done", "type" => "terminal" } ],
        "edges" => [ { "from" => "a", "to" => "done" } ] }))
      flow.publish_version(flow.definition_versions.first)
      Run.start(flow)
    end

    def run_looping_back_with_nothing_new
      flow = Definition.create!(host: "dummy", slug: "circling")
      flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "circling", "entry" => "a",
        "nodes" => [ { "id" => "a", "type" => "question", "text" => "A", "options" => [ "x" ] }, { "id" => "tally", "type" => "count", "step" => "a" },
                     { "id" => "again", "type" => "count", "step" => "tally" } ],
        "edges" => [ { "from" => "a", "to" => "tally" }, { "from" => "tally", "to" => "again" }, { "from" => "again", "to" => "tally" } ] }))
      flow.publish_version(flow.definition_versions.first)
      Run.start(flow)
    end

    test "names the step a loop came back to when it stopped the run" do
      response = run_looping_back_with_nothing_new
      response.record("a", "x")

      response.advance

      assert_equal "tally", response.stopped_on_loop
    end

    test "gives the mark of the End step it reached" do
      flow = Definition.create!(host: "dummy", slug: "marked")
      flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "marked", "entry" => "a",
        "nodes" => [ { "id" => "a", "type" => "question", "text" => "A", "options" => [ "x" ] }, { "id" => "done", "type" => "terminal", "mark" => "failure" } ],
        "edges" => [ { "from" => "a", "to" => "done" } ] }))
      flow.publish_version(flow.definition_versions.first)
      response = Run.start(flow)
      response.record("a", "x")

      assert_equal "failure", response.end_mark
    end

    test "gives no mark while an earlier step is left unanswered behind a later one recorded first" do
      flow = published("marked-out-of-order",
        nodes: [ { "id" => "start", "type" => "start" }, { "id" => "a", "type" => "question", "text" => "A", "options" => [ "x" ] },
                 { "id" => "b", "type" => "question", "text" => "B", "options" => [ "x" ] }, { "id" => "done", "type" => "terminal", "mark" => "failure" } ],
        edges: [ { "from" => "start", "to" => "a" }, { "from" => "a", "to" => "b" }, { "from" => "b", "to" => "done" } ])
      response = Run.start(flow)
      response.record("b", "x")

      assert_nil response.end_mark
    end

    test "says it ended at an End step once it reached one" do
      response = run_routing_to_an_end
      response.record("a", "x")

      assert response.ended_at_end?
    end

    test "does not say it ended at an End step when a loop stopped it" do
      response = run_looping_back_with_nothing_new
      response.record("a", "x")

      response.advance

      assert_not response.ended_at_end?
    end

    test "says neither while it is still going" do
      response = run_routing_to_an_end

      assert_equal [ false, nil ], [ response.ended_at_end?, response.stopped_on_loop ]
    end

    test "gives the output its flow wrote when it ended" do
      flow = Definition.create!(host: "dummy", slug: "sale")
      flow.definition_versions.create!(number: 1, definition: flowing({
        "slug" => "sale", "entry" => "a",
        "nodes" => [
          { "id" => "a", "type" => "question", "text" => "Buy?", "options" => [ "yes" ] },
          { "id" => "done", "type" => "terminal", "output" => "bought" }
        ],
        "edges" => [ { "from" => "a", "to" => "done" } ]
      }))
      flow.publish_version(flow.definition_versions.first)
      response = Run.start(flow)
      response.record("a", "yes")

      assert_equal "bought", response.output
    end

    test "gives no output while an earlier step is left unanswered behind a later one recorded first" do
      flow = published("sale-out-of-order",
        nodes: [ { "id" => "start", "type" => "start" }, { "id" => "a", "type" => "question", "text" => "Buy?", "options" => [ "yes" ] },
                 { "id" => "b", "type" => "question", "text" => "Pay?", "options" => [ "yes" ] }, { "id" => "done", "type" => "terminal", "output" => "bought" } ],
        edges: [ { "from" => "start", "to" => "a" }, { "from" => "a", "to" => "b" }, { "from" => "b", "to" => "done" } ])
      response = Run.start(flow)
      response.record("b", "yes")

      assert_nil response.output
    end

    test "pins to a chosen published version when started on one" do
      flow = Definition.create!(host: "dummy", slug: "choice")
      first = flow.definition_versions.create!(number: 1, definition: { "slug" => "choice" })
      flow.publish_version(first)
      flow.publish_version(flow.definition_versions.create!(number: 2, definition: { "slug" => "choice" }))

      assert_equal first, Run.start(flow, version: first).definition_version
    end

    test "refuses to start on a version the flow never published" do
      flow = Definition.create!(host: "dummy", slug: "draft")
      flow.publish_version(flow.definition_versions.create!(number: 1, definition: { "slug" => "draft" }))
      draft = flow.definition_versions.create!(number: 2, definition: { "slug" => "draft" })

      assert_raises(ActiveRecord::RecordInvalid) { Run.start(flow, version: draft) }
    end

    test "refuses to start on a version of another flow" do
      flow = Definition.create!(host: "dummy", slug: "mine")
      flow.publish_version(flow.definition_versions.create!(number: 1, definition: { "slug" => "mine" }))
      other = Definition.create!(host: "dummy", slug: "theirs")
      theirs = other.definition_versions.create!(number: 1, definition: { "slug" => "theirs" })
      other.publish_version(theirs)

      assert_raises(ActiveRecord::RecordInvalid) { Run.start(flow, version: theirs) }
    end

    test "an inner run says which run started it and at which step" do
      flow = Definition.create!(host: "dummy", slug: "nested")
      flow.publish_version(flow.definition_versions.create!(number: 1, definition: { "slug" => "nested" }))
      parent = Run.start(flow)

      inner = Run.start(flow).tap { |run| run.update!(parent_run: parent, parent_step: "inner") }

      assert_equal [ parent, "inner" ], [ inner.reload.parent_run, inner.parent_step ]
    end

    def published(slug, nodes:, edges:, number: 1)
      Definition.find_or_create_by!(host: "dummy", slug: slug).tap do |flow|
        flow.publish_version(flow.definition_versions.create!(number: number, definition: { "slug" => slug, "entry" => "start", "nodes" => nodes, "edges" => edges }))
      end
    end

    def inner_flow
      @inner_flow ||= published("inner",
        nodes: [ { "id" => "start", "type" => "start" }, { "id" => "ask", "type" => "question", "text" => "Buy?", "options" => [ "yes" ] }, { "id" => "done", "type" => "terminal", "output" => "bought" } ],
        edges: [ { "from" => "start", "to" => "ask" }, { "from" => "ask", "to" => "done" } ])
    end

    def parent_flow
      @parent_flow ||= published("parent",
        nodes: [ { "id" => "start", "type" => "start" }, { "id" => "offer", "type" => "flow_step", "flow" => inner_flow.id.to_s, "version" => 1 }, { "id" => "done", "type" => "terminal" } ],
        edges: [ { "from" => "start", "to" => "offer" }, { "from" => "offer", "to" => "done", "on" => "bought" } ])
    end

    PICKED = {}

    def picking_flow
      EasyFlow.step(:pick_from_run) { starts_a_flow; waits_until { |_node, _state| false }; chooses_flow_from_run { |_node, run| PICKED[run.id] } }
      @picking_flow ||= published("picking",
        nodes: [ { "id" => "start", "type" => "start" }, { "id" => "pick", "type" => "pick_from_run" }, { "id" => "done", "type" => "terminal" } ],
        edges: [ { "from" => "start", "to" => "pick" }, { "from" => "pick", "to" => "done" } ])
    end

    def circling_flow
      @circling_flow ||= published("circling-inner",
        nodes: [ { "id" => "start", "type" => "start" }, { "id" => "ask", "type" => "question", "text" => "Again?", "options" => [ "yes" ] },
                 { "id" => "tally", "type" => "count", "step" => "ask" }, { "id" => "again", "type" => "count", "step" => "tally" } ],
        edges: [ { "from" => "start", "to" => "ask" }, { "from" => "ask", "to" => "tally" }, { "from" => "tally", "to" => "again" }, { "from" => "again", "to" => "tally" } ])
    end

    test "an inner run that stopped on a loop records nothing at its parent's step" do
      parent = Run.start(picking_flow)
      PICKED[parent.id] = { flow: circling_flow.id, version: 1 }
      parent.advance
      inner = parent.inner_runs.sole
      inner.record(:ask, "yes")

      inner.advance

      assert_not parent.reload.recorded.key?(:pick)
    end

    test "an inner run that stopped on a loop does not move its parent run on" do
      parent = Run.start(picking_flow)
      PICKED[parent.id] = { flow: circling_flow.id, version: 1 }
      parent.advance
      inner = parent.inner_runs.sole
      inner.record(:ask, "yes")

      assert_no_enqueued_jobs(only: AdvanceParentJob) { inner.advance }
    end

    test "a run that reaches a step choosing from the run starts the flow and version chosen from that run" do
      parent = Run.start(picking_flow)
      PICKED[parent.id] = { flow: inner_flow.id, version: 1 }

      parent.advance

      assert_equal [ [ inner_flow, 1 ] ], parent.inner_runs.map { |inner| [ inner.flow, inner.definition_version.number ] }
    end

    test "two runs of one flow reaching a step that chooses from the run start two different inner flows" do
      other = published("other", nodes: [ { "id" => "start", "type" => "start" }, { "id" => "done", "type" => "terminal", "output" => "done" } ],
                                 edges: [ { "from" => "start", "to" => "done" } ])
      first = Run.start(picking_flow)
      second = Run.start(picking_flow)
      PICKED[first.id] = { flow: inner_flow.id, version: 1 }
      PICKED[second.id] = { flow: other.id, version: 1 }

      [ first, second ].each(&:advance)

      assert_equal [ inner_flow, other ], [ first, second ].map { |run| run.inner_runs.sole.flow }
    end

    test "a run whose step chooses no flow from the run stops with an error naming the step" do
      parent = Run.start(picking_flow)

      error = assert_raises(InnerFlowError) { parent.advance }

      assert_equal "The step pick chose no flow to run", error.message
    end

    test "an inner run that ends with no output still moves its parent on past a step that chose from the run" do
      silent = published("quiet", nodes: [ { "id" => "start", "type" => "start" }, { "id" => "done", "type" => "terminal" } ],
                                  edges: [ { "from" => "start", "to" => "done" } ])
      parent = Run.start(picking_flow)
      PICKED[parent.id] = { flow: silent.id, version: 1 }

      perform_enqueued_jobs { parent.advance }

      assert_equal [ "ended", nil ], [ parent.reload.recorded[:pick], parent.next_step(parent.recorded) ]
    end

    test "an inner run that ends with no output records ended on its parent's Flow step and moves the parent on" do
      silent = published("quiet", nodes: [ { "id" => "start", "type" => "start" }, { "id" => "done", "type" => "terminal" } ],
                                  edges: [ { "from" => "start", "to" => "done" } ])
      parent = Run.start(published("waiting", nodes: [ { "id" => "start", "type" => "start" }, { "id" => "offer", "type" => "flow_step", "flow" => silent.id.to_s, "version" => 1 }, { "id" => "done", "type" => "terminal" } ],
                                              edges: [ { "from" => "start", "to" => "offer" }, { "from" => "offer", "to" => "done", "on" => "ended" } ]))

      perform_enqueued_jobs { parent.advance }

      assert_equal [ "ended", nil ], [ parent.reload.recorded[:offer], parent.next_step(parent.recorded) ]
    end

    test "a stored run that reaches a Flow step starts one run of the chosen flow on the chosen version" do
      parent = Run.start(parent_flow)

      parent.advance

      assert_equal [ [ inner_flow, 1 ] ], parent.inner_runs.map { |inner| [ inner.flow, inner.definition_version.number ] }
    end

    test "advancing a parent run again while it waits starts no second inner run" do
      parent = Run.start(parent_flow)
      parent.advance

      parent.advance

      assert_equal 1, parent.inner_runs.count
    end

    test "an inner run's steps that act without a visitor run as soon as it starts" do
      acting = published("acting",
        nodes: [ { "id" => "start", "type" => "start" }, { "id" => "work", "type" => "deliver", "message" => "Hi" }, { "id" => "ask", "type" => "question", "text" => "Buy?", "options" => [ "yes" ] } ],
        edges: [ { "from" => "start", "to" => "work" }, { "from" => "work", "to" => "ask" } ])
      parent = Run.start(published("handing", nodes: [ { "id" => "start", "type" => "start" }, { "id" => "offer", "type" => "flow_step", "flow" => acting.id.to_s, "version" => 1 } ],
                                              edges: [ { "from" => "start", "to" => "offer" } ]))

      parent.advance

      assert_equal({ work: false }, parent.inner_runs.sole.recorded)
    end

    test "trying a parent flow without saving it stops at the Flow step and starts no run" do
      flow = parent_flow

      assert_no_difference -> { Run.count } do
        Runner.new(flow.live_definition).run(Progress::Loose.new(flow, {}))
      end
    end

    test "an inner run that reaches an End step records that step's output in its parent at the Flow step" do
      parent = Run.start(parent_flow)
      parent.advance
      inner = parent.inner_runs.sole
      inner.record(:ask, "yes")

      inner.advance

      assert_equal "bought", parent.reload.recorded[:offer]
    end

    test "an inner run that hands its output to its parent queues a job to move the parent on" do
      parent = Run.start(parent_flow)
      parent.advance
      inner = parent.inner_runs.sole
      inner.record(:ask, "yes")

      assert_enqueued_with(job: AdvanceParentJob, args: [ parent, "offer" ]) { inner.advance }
    end

    test "the job moves the parent on along the connection named after the recorded output" do
      parent = Run.start(published("continuing",
        nodes: [ { "id" => "start", "type" => "start" }, { "id" => "offer", "type" => "flow_step", "flow" => inner_flow.id.to_s, "version" => 1 },
                 { "id" => "thank", "type" => "deliver", "message" => "Thanks" }, { "id" => "done", "type" => "terminal" } ],
        edges: [ { "from" => "start", "to" => "offer" }, { "from" => "offer", "to" => "thank", "on" => "bought" }, { "from" => "thank", "to" => "done" } ]))
      parent.advance
      parent.inner_runs.sole.tap { |inner| inner.record(:ask, "yes") }.advance

      perform_enqueued_jobs

      assert_equal({ offer: "bought", thank: false }, parent.reload.recorded)
    end

    test "a finished inner run advanced again hands its output back only once" do
      parent = Run.start(parent_flow)
      parent.advance
      inner = parent.inner_runs.sole.tap { |run| run.record(:ask, "yes") }
      inner.advance

      assert_no_enqueued_jobs(only: AdvanceParentJob) { inner.advance }
    end

    test "a parent run says which inner run it is waiting on" do
      parent = Run.start(parent_flow)
      parent.advance

      assert_equal parent.inner_runs.sole, parent.waiting_on
    end

    test "an inner run belongs to the same owner as the parent run that started it" do
      customer = ::Customer.create!(name: "Sam")
      parent = Run.start(parent_flow).tap { |run| run.update!(owner: customer) }

      parent.advance

      assert_equal customer, parent.inner_runs.sole.owner
    end

    test "the job fails with an error naming the Flow step when nothing was recorded there" do
      parent = Run.start(parent_flow)
      parent.advance

      error = assert_raises(InnerFlowError) { AdvanceParentJob.perform_now(parent, "offer") }

      assert_includes error.message, "offer"
    end

    test "a parent run whose inner version was retired after it was published raises an error naming the Flow step" do
      parent = Run.start(parent_flow)
      inner_flow.definition_versions.find_by!(number: 1).update!(status: "retired")

      error = assert_raises(InnerFlowError) { parent.advance }

      assert_includes error.message, "offer"
    end

    test "removing a parent flow leaves the inner runs its runs started, with no parent" do
      parent = Run.start(parent_flow)
      parent.advance
      inner = parent.inner_runs.sole

      parent_flow.destroy!

      assert_nil inner.reload.parent_run
    end

    test "removing a flow a waiting parent run depends on is refused, naming the parent flow" do
      Run.start(parent_flow).advance

      inner_flow.destroy

      assert_equal [ "This flow cannot be removed while parent waits on one of its runs" ], inner_flow.errors.full_messages
    end

    test "pins to the flow's current definition version when started" do
      flow = Definition.create!(host: "dummy", slug: "demo")
      version = flow.definition_versions.create!(number: 1, definition: { "slug" => "demo" })
      flow.publish_version(version)

      response = Run.start(flow)

      assert_equal version, response.definition_version
    end

    test "pins to the newer version once that version is published" do
      flow = Definition.create!(host: "dummy", slug: "demo")
      flow.definition_versions.create!(number: 1, definition: { "slug" => "demo" })
      flow.publish_version(flow.definition_versions.first)
      republished = flow.definition_versions.create!(number: 2, definition: { "slug" => "demo" })
      flow.publish_version(republished)

      response = Run.start(flow.reload)

      assert_equal republished, response.definition_version
    end

    test "leaves an earlier response pinned to the version it began on" do
      flow = Definition.create!(host: "dummy", slug: "demo")
      began_on = flow.definition_versions.create!(number: 1, definition: { "slug" => "demo" })
      flow.publish_version(began_on)
      response = Run.start(flow)

      flow.definition_versions.create!(number: 2, definition: { "slug" => "demo" })

      assert_equal began_on, response.reload.definition_version
    end

    test "takes an owner of any type the host application supplies" do
      flow = Definition.create!(host: "dummy", slug: "demo")
      version = flow.definition_versions.create!(number: 1, definition: { "slug" => "demo" })
      flow.publish_version(version)
      owner = Definition.create!(host: "dummy", slug: "owning-record")

      response = flow.runs.create!(definition_version: version, owner: owner)

      assert_equal owner, response.reload.owner
    end

    test "is valid with no owner at all" do
      flow = Definition.create!(host: "dummy", slug: "demo")
      version = flow.definition_versions.create!(number: 1, definition: { "slug" => "demo" })
      flow.publish_version(version)

      response = flow.runs.build(definition_version: version, owner: nil)

      assert response.valid?
    end

    test "records an answer into its stored answers" do
      response = Run.start(flow_with_a_version)

      response.record(:pick, "a")

      assert_equal({ pick: "a" }, response.recorded)
    end

    test "reads its answers back from the database with symbol keys" do
      response = Run.start(flow_with_a_version)
      response.record(:pick, "a")

      assert_equal({ pick: "a" }, response.reload.recorded)
    end

    test "reads the steps of the flow it is pinned to" do
      run = Run.start(easy_flow_definitions(:db_guide))

      assert_includes run.pinned_definition["nodes"].map { |node| node["id"] }, "pick"
    end

    test "discards the answer it last recorded" do
      response = Run.start(easy_flow_definitions(:db_guide))
      response.record(:pick, "a")

      response.discard_last

      assert_empty response.reload.recorded
    end

    private

    def flow_with_a_version
      Definition.create!(host: "dummy", slug: "demo").tap do |flow|
        version = flow.definition_versions.create!(number: 1, definition: { "slug" => "demo" })
        flow.publish_version(version)
      end
    end

    test "stays on the flow it was pinned to when the weights change" do
      flow = weighted_flow
      run = Run.start(flow)
      flow.record_definition(flowing("slug" => "scored", "entry" => "budget", "edges" => [],
        "nodes" => [ { "id" => "budget", "type" => "question", "text" => "Budget?",
                       "options" => [ { "value" => "high", "weight" => 99 } ] } ]))

      assert_equal 5, run.reload.pinned_definition["nodes"].first["options"].first["weight"]
    end

    def weighted_flow
      Definition.create!(host: "dummy", slug: "scored").tap do |flow|
        flow.record_definition("slug" => "scored", "entry" => "budget", "edges" => [],
          "nodes" => [ { "id" => "budget", "type" => "question", "text" => "Budget?",
                         "options" => [ { "value" => "high", "weight" => 5 } ] } ])
        flow.publish
      end
    end

    test "a run starts on the live version" do
      flow = Definition.create!(host: "dummy", slug: "demo", document: { "slug" => "demo" })
      flow.publish

      run = Run.start(flow)

      assert_equal flow.live_version, run.definition_version
    end

    def pinned
      flow = Definition.create!(host: "dummy", slug: "pinned")
      flow.record_definition(flowing(
        "slug" => "pinned", "entry" => "a",
        "nodes" => [ { "id" => "a", "type" => "question", "question" => "A?",
                       "answers" => [ { "value" => "yes" } ] },
                     { "id" => "b", "type" => "question", "question" => "B?",
                       "answers" => [ { "value" => "yes" } ] },
                     { "id" => "end", "type" => "terminal" } ],
        "edges" => [ { "from" => "a", "to" => "b" }, { "from" => "b", "to" => "end" } ]))
      flow.publish
      Run.start(flow)
    end

    test "reads the flow it was pinned to" do
      assert_equal "pinned", pinned.pinned_definition["slug"]
    end

    test "waits at the first step nothing has been recorded for" do
      assert_equal "a", pinned.next_step({}).id
    end

    test "moves on once a step has been recorded" do
      assert_equal "b", pinned.next_step("a" => "yes").id
    end

    test "waits at an earlier step left unanswered when a later step was recorded before it" do
      run = pinned
      run.record("b", "yes")

      assert_equal "a", run.next_step(run.recorded)&.id
    end

    test "does not say it ended at an End step while an earlier step is left unanswered behind a later one recorded first" do
      run = pinned
      run.record("b", "yes")

      assert_not run.ended_at_end?
    end

    test "reports the steps walked so far" do
      assert_equal({ "a" => "yes" }, pinned.walked("a" => "yes"))
    end

    test "advancing a run carries it past a waiting step once what it waits for has happened" do
      flow = Definition.create!(host: "dummy", slug: "awaiting").tap do |built|
        built.record_definition(flowing({ "slug" => "awaiting", "entry" => "hold",
          "nodes" => [ { "id" => "hold", "type" => "await_signal" },
                       { "id" => "after", "type" => "question", "question" => "Next?", "answers" => [ { "value" => "ok" } ] } ],
          "edges" => [ { "from" => "hold", "to" => "after" } ] }))
        built.publish
      end
      run = Run.start(flow)
      ::Steps::AwaitSignal.signalled = true

      run.advance

      assert_equal({ hold: true }, run.reload.recorded)
    ensure
      ::Steps::AwaitSignal.signalled = false
    end

    test "a run is given a random code of 24 letters and digits where the app has run codes" do
      flow = Definition.create!(host: "dummy", slug: "coded")
      flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "coded", "entry" => "a", "nodes" => [ { "id" => "a", "type" => "question", "text" => "A", "options" => [ "x" ] } ], "edges" => [] }))
      flow.publish_version(flow.definition_versions.first)

      assert_match(/\A[a-zA-Z0-9]{24}\z/, Run.start(flow).public_code)
    end

    def growing_flow
      Definition.create!(host: "dummy", slug: "growing").tap do |flow|
        flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "growing", "entry" => "a",
          "nodes" => [ { "id" => "a", "type" => "question", "text" => "A", "options" => [ "x" ] } ] }))
        flow.publish_version(flow.definition_versions.first)
      end
    end

    def grow(flow)
      flow.definition_versions.create!(number: 2, definition: flowing({ "slug" => "growing", "entry" => "a",
        "nodes" => [ { "id" => "a", "type" => "question", "text" => "A", "options" => [ "x" ] },
                     { "id" => "b", "type" => "question", "text" => "B", "options" => [ "x" ] } ],
        "edges" => [ { "from" => "a", "to" => "b" } ] })).tap { |version| flow.publish_version(version) }
    end

    test "a run under way moves onto a newer published version of its flow keeping the answers it recorded" do
      flow = growing_flow
      response = Run.start(flow)
      response.record("a", "x")
      newer = grow(flow)

      response.move_to(newer)

      assert_equal [ newer, { a: "x" } ], [ response.reload.definition_version, response.recorded ]
    end

    test "a run moved onto a newer version that adds a step before the last one it answered waits at the added step" do
      steps = ->(ids) { ids.map { |id| { "id" => id, "type" => "question", "text" => id, "options" => [ "x" ] } } + [ { "id" => "done", "type" => "terminal" } ] }
      joined = ->(ids) { (ids + [ "done" ]).each_cons(2).map { |from, to| { "from" => from, "to" => to } } }
      flow = Definition.create!(host: "dummy", slug: "inserted")
      flow.publish_version(flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "inserted", "entry" => "a", "nodes" => steps.call(%w[a c]), "edges" => joined.call(%w[a c]) })))
      response = Run.start(flow)
      %w[a c].each { |step| response.record(step, "x") }
      newer = flow.definition_versions.create!(number: 2, definition: flowing({ "slug" => "inserted", "entry" => "a", "nodes" => steps.call(%w[a b c]), "edges" => joined.call(%w[a b c]) }))
      flow.publish_version(newer)

      response.move_to(newer)

      assert_equal "b", response.next_step(response.recorded)&.id
    end

    test "a run moved onto a newer version continues from the step its recorded answers lead to in that version" do
      flow = growing_flow
      response = Run.start(flow)
      response.record("a", "x")
      response.next_step(response.recorded)
      newer = grow(flow)

      response.move_to(newer)

      assert_equal "b", response.next_step(response.recorded)&.id
    end
  end
end
