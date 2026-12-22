require "test_helper"

module EasyFlow
  class RunStepsTest < ActiveSupport::TestCase
    STEPS = %w[s1 s2 s3 s4 s5 s6].freeze

    def five_step_flow
      Definition.create!(host: "dummy", slug: "five-steps").tap do |flow|
        flow.publish_version(flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "five-steps", "entry" => "s1",
          "nodes" => STEPS.map { |id| { "id" => id, "type" => "question", "text" => id, "options" => [ "x" ] } } + [ { "id" => "done", "type" => "terminal", "output" => "answered" } ],
          "edges" => STEPS.each_cons(2).map { |from, to| { "from" => from, "to" => to } } + [ { "from" => "s6", "to" => "done" } ] })))
      end
    end

    def five_step_run
      Run.start(five_step_flow).tap do |run|
        STEPS.first(5).each_with_index { |id, index| run.record(id, { "answer" => "answer #{index + 1}" }) }
      end
    end

    test "a run with 5 recorded steps reads back the same 5 steps as its whole recorded history" do
      assert_equal %i[s1 s2 s3 s4 s5], Run.find(five_step_run.id).recorded.keys
    end

    test "a run with 5 recorded steps reads back the same values as its whole recorded history" do
      assert_equal (1..5).map { |number| { "answer" => "answer #{number}" } }, Run.find(five_step_run.id).recorded.values
    end

    test "a run given whole visits to store reads them back as its recorded steps" do
      run = Run.start(five_step_flow)

      run.store_visits("s1" => { "value" => "x", "completed_at" => "2026-12-01T09:30:00Z" }, "s2" => { "value" => "y" })

      assert_equal({ s1: "x", s2: "y" }, Run.find(run.id).recorded)
    end

    def traced_flow(routed)
      EasyFlow.step(:saved_once_answer) { awaits_input; route { |node, _state| routed << node.id; nil } }
      Definition.create!(host: "dummy", slug: "traced-steps").tap do |flow|
        flow.publish_version(flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "traced-steps", "entry" => "s1",
          "nodes" => STEPS.map { |id| { "id" => id, "type" => "saved_once_answer" } } + [ { "id" => "s7", "type" => "saved_once_answer" } ],
          "edges" => (STEPS + [ "s7" ]).each_cons(2).map { |from, to| { "from" => from, "to" => to } } })))
      end
    end

    test "saving a 6th step on a run with 5 recorded steps works out the run's next step once" do
      routed = []
      run = Run.start(traced_flow(routed))
      STEPS.first(5).each { |id| run.record(id, "x") }
      routed.clear

      run.record("s6", "x")
      3.times { Run.find(run.id).next_step }

      assert_equal [ "s6" ], routed
    end

    test "asking a run for its next step answers with the step kept at its last save" do
      run = five_step_run
      run.update_columns(next_step_key: "s2@2")

      assert_equal "s2@2", Run.find(run.id).next_step.id
    end

    def written_during
      statements = []
      subscriber = ActiveSupport::Notifications.subscribe("sql.active_record") do |*, payload|
        binds = payload[:type_casted_binds]
        binds = binds.call if binds.respond_to?(:call)
        statements << [ payload[:sql], *Array(binds) ].join(" ") if payload[:sql].match?(/\A\s*(INSERT|UPDATE)/i)
      end
      yield
      statements.join("\n")
    ensure
      ActiveSupport::Notifications.unsubscribe(subscriber)
    end

    test "saving a 6th step on a run with 5 recorded steps writes the 6th step's outputs and no other step's as step data" do
      run = Run.find(five_step_run.id)

      written = written_during { run.record("s6", { "answer" => "answer 6" }) }

      assert_equal [ "answer 6" ], (1..6).map { |number| "answer #{number}" }.select { |answer| written.include?(answer) }
    end

    def looping_run(visits)
      flow = Definition.create!(host: "dummy", slug: "looping-steps").tap do |made|
        made.publish_version(made.definition_versions.create!(number: 1, definition: flowing({ "slug" => "looping-steps", "entry" => "a",
          "nodes" => %w[a b].map { |id| { "id" => id, "type" => "question", "text" => id, "options" => [ "x" ] } },
          "edges" => [ { "from" => "a", "to" => "b" }, { "from" => "b", "to" => "a" } ] })))
      end
      keys = (0...visits).map { |index| [ %w[a b][index % 2], index / 2 + 1 ] }.map { |step, pass| pass == 1 ? step : "#{step}@#{pass}" }
      Run.start(flow).tap { |run| run.store_visits(keys.to_h { |key| [ key, { "value" => { "result" => "passed", "output" => "output of #{key}" } } ] }) }
    end

    def outputs_rows_read_during
      rows = 0
      subscriber = ActiveSupport::Notifications.subscribe("sql.active_record") do |*, payload|
        sql = payload[:sql]
        rows += payload[:row_count].to_i if sql.match?(/\A\s*SELECT/i) && sql.include?("easy_flow_step_records") && sql.match?(/outputs|\*/)
      end
      yield
      rows
    ensure
      ActiveSupport::Notifications.unsubscribe(subscriber)
    end

    test "saving the 101st step on a run with 100 step records loads none of the other 100 steps' outputs" do
      run = Run.find(looping_run(100).id)

      assert_equal 0, outputs_rows_read_during { run.record("a@51", { "result" => "passed" }) }
    end

    def step_record_rows_read_during
      rows = 0
      subscriber = ActiveSupport::Notifications.subscribe("sql.active_record") do |*, payload|
        sql = payload[:sql]
        rows += payload[:row_count].to_i if sql.match?(/\A\s*SELECT/i) && sql.include?("easy_flow_step_records")
      end
      yield
      rows
    ensure
      ActiveSupport::Notifications.unsubscribe(subscriber)
    end

    test "reading the completion time of one step on a run with 100 recorded visits loads no other visit" do
      visits = (1..100).to_h { |number| [ "v#{number}", { "value" => "x", "completed_at" => "2026-12-01T09:30:00Z" } ] }
      run = Run.start(five_step_flow)
      run.store_visits(visits)
      run = Run.find(run.id)
      times = nil

      rows = step_record_rows_read_during { times = run.completed_at("v42") }

      assert_equal({ v42: Time.utc(2026, 12, 1, 9, 30) }, times)
      assert_equal 1, rows
    end

    test "reading the value at one visit key on a run with 100 recorded visits loads no other visit's outputs" do
      visits = (1..100).to_h { |number| [ "v#{number}", { "value" => "value of v#{number}" } ] }
      run = Run.start(five_step_flow)
      run.store_visits(visits)
      run = Run.find(run.id)
      value = nil

      rows = step_record_rows_read_during { value = run.value_at("v42") }

      assert_equal "value of v42", value
      assert_equal 1, rows
    end

    test "reading the completion times of 2 named steps on a run with 100 recorded visits loads no visit of any other step" do
      visits = (1..100).to_h { |number| [ "v#{number}", { "value" => "x", "completed_at" => "2026-12-01T09:30:00Z" } ] }
      run = Run.start(five_step_flow)
      run.store_visits(visits)
      run = Run.find(run.id)
      times = nil

      rows = step_record_rows_read_during { times = run.completed_at("v7", "v42") }

      assert_equal %i[v42 v7], times.keys.sort
      assert_equal 2, rows
    end

    test "reading the completion times of 2 named steps leaves out a named step with no completion time" do
      run = Run.start(five_step_flow)
      run.store_visits("v1" => { "value" => "x", "completed_at" => "2026-12-01T09:30:00Z" }, "v2" => { "value" => "y" })
      run = Run.find(run.id)

      times = run.completed_at("v1", "v2")

      assert_equal %i[v1], times.keys
    end

    test "reading every completion time of a run returns each visit's time under its visit's key" do
      run = Run.start(five_step_flow)
      run.store_visits("v1" => { "value" => "x", "completed_at" => "2026-12-01T09:30:00Z" },
        "v1@2" => { "value" => "x", "completed_at" => "2026-12-01T09:45:00Z" },
        "v2" => { "value" => "y" })

      times = Run.find(run.id).completed_at

      assert_equal({ v1: Time.zone.parse("2026-12-01T09:30:00Z"), "v1@2": Time.zone.parse("2026-12-01T09:45:00Z") }, times)
    end

    def values_read_from_step_records_during
      values = []
      reading_again = false
      subscriber = ActiveSupport::Notifications.subscribe("sql.active_record") do |*, payload|
        next if reading_again || !payload[:sql].match?(/\A\s*SELECT.*easy_flow_step_records/im)

        reading_again = true
        values.concat(ActiveRecord::Base.lease_connection.select_all(payload[:sql], "Read again", payload[:binds]).rows.flatten)
        reading_again = false
      end
      yield
      values.join("\n")
    ensure
      ActiveSupport::Notifications.unsubscribe(subscriber)
    end

    test "running a step that names 2 of its 5 earlier steps reads no unnamed step's outputs from storage" do
      EasyFlow.step(:probe) { process { |_node, _state| "done" } }
      earlier = STEPS.first(5)
      flow = Definition.create!(host: "dummy", slug: "two-of-five-steps")
      flow.publish_version(flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "two-of-five-steps", "entry" => "s1",
        "nodes" => earlier.map { |id| { "id" => id, "type" => "question", "text" => id, "options" => [ "x" ] } } +
          [ { "id" => "work", "type" => "probe", "inputs" => [ { "name" => "first", "step" => "s2", "output" => "answer" }, { "name" => "second", "step" => "s4", "output" => "answer" } ] },
            { "id" => "later", "type" => "question", "text" => "later", "options" => [ "x" ] } ],
        "edges" => (earlier + %w[work later]).each_cons(2).map { |from, to| { "from" => from, "to" => to } } })))
      run = Run.start(flow)
      earlier.each { |id| run.record(id, "answer of #{id}") }
      run = Run.find(run.id)

      read = values_read_from_step_records_during { run.advance }

      assert_equal [], %w[s1 s3 s5].select { |id| read.include?("answer of #{id}") }
    ensure
      EasyFlow.registry.instance_variable_get(:@step_types).delete(:probe)
    end

    test "running a step whose input names a step visited more than once reads no earlier visit's outputs from storage" do
      EasyFlow.step(:probe) { process { |_node, _state| "done" } }
      flow = Definition.create!(host: "dummy", slug: "revisited-input-steps")
      flow.publish_version(flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "revisited-input-steps", "entry" => "pick",
        "nodes" => [ { "id" => "pick", "type" => "question", "text" => "Which?", "options" => [ "accepted-answer", "rejected-answer" ] },
                     { "id" => "fork", "type" => "switch", "step" => "pick" },
                     { "id" => "work", "type" => "probe", "inputs" => [ { "name" => "sku", "step" => "pick", "output" => "answer" } ] },
                     { "id" => "later", "type" => "question", "text" => "later", "options" => [ "x" ] } ],
        "edges" => [ { "from" => "pick", "to" => "fork" }, { "from" => "fork", "to" => "pick", "on" => "rejected-answer" },
                     { "from" => "fork", "to" => "work", "on" => "accepted-answer" }, { "from" => "work", "to" => "later" } ] })))
      run = Run.start(flow)
      run.record("pick", "rejected-answer")
      run.record("pick@2", "accepted-answer")
      run = Run.find(run.id)

      read = values_read_from_step_records_during { run.advance }

      assert_not_includes read, "rejected-answer"
    ensure
      EasyFlow.registry.instance_variable_get(:@step_types).delete(:probe)
    end

    test "recording a step that reads a step visited 3 times points at its 3rd visit without looking up its 2nd" do
      EasyFlow.step(:probe) { process { |_node, _state| "done" } }
      flow = Definition.create!(host: "dummy", slug: "pointer-to-latest-visit")
      flow.publish_version(flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "pointer-to-latest-visit", "entry" => "pick",
        "nodes" => [ { "id" => "pick", "type" => "question", "text" => "Which?", "options" => [ "again", "accepted" ] },
                     { "id" => "fork", "type" => "switch", "step" => "pick" },
                     { "id" => "work", "type" => "probe", "inputs" => [ { "name" => "sku", "step" => "pick", "output" => "answer" } ] },
                     { "id" => "finish", "type" => "terminal" } ],
        "edges" => [ { "from" => "pick", "to" => "fork" }, { "from" => "fork", "to" => "pick", "on" => "again" },
                     { "from" => "fork", "to" => "work", "on" => "accepted" }, { "from" => "work", "to" => "finish" } ] })))
      run = Run.start(flow)
      %w[pick pick@2].each { |key| run.record(key, "again"); run.advance }
      run.record("pick@3", "accepted")
      run = Run.find(run.id)

      read = values_read_from_step_records_during { run.record("work", "done") }

      assert_equal [ { "visit" => "pick@3", "output" => "answer" } ], run.step_records.find_by!(key: "work").inputs
      assert_not_includes read, "pick@2"
ensure
      EasyFlow.registry.instance_variable_get(:@step_types).delete(:probe)
    end

    test "a run ending on a step that names 2 of its 5 earlier steps reads no unnamed step's record from storage" do
      EasyFlow.step(:probe) { process { |_node, _state| "done" } }
      earlier = STEPS.first(5)
      flow = Definition.create!(host: "dummy", slug: "ends-on-named-inputs")
      flow.publish_version(flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "ends-on-named-inputs", "entry" => "s1",
        "nodes" => earlier.map { |id| { "id" => id, "type" => "question", "text" => id, "options" => [ "x" ] } } +
          [ { "id" => "work", "type" => "probe", "inputs" => [ { "name" => "first", "step" => "s2", "output" => "answer" }, { "name" => "second", "step" => "s4", "output" => "answer" } ] },
            { "id" => "done", "type" => "terminal", "output" => "answered" } ],
        "edges" => (earlier + %w[work done]).each_cons(2).map { |from, to| { "from" => from, "to" => to } } })))
      run = Run.start(flow)
      earlier.each { |id| run.record(id, "answer of #{id}") }
      run = Run.find(run.id)

      read = values_read_from_step_records_during { run.advance }

      assert_equal [], %w[s1 s3 s5].select { |id| read.include?("answer of #{id}") }
    ensure
      EasyFlow.registry.instance_variable_get(:@step_types).delete(:probe)
    end

    test "asking a run for the latest visit of a step that was never visited returns nothing" do
      run = Run.start(five_step_flow)
      run.store_visits({ "s1" => { "value" => "x" } })
      run = Run.find(run.id)

      assert_nil run.latest_visit("s2")
    end
  end
end
