require "test_helper"

module EasyFlow
  class StepRecordTest < ActiveSupport::TestCase
    def started_run
      flow = Definition.create!(host: "dummy", slug: "recorded-steps")
      flow.publish_version(flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "recorded-steps", "entry" => "a",
        "nodes" => [ { "id" => "a", "type" => "question", "text" => "A", "options" => [ "x" ] } ] })))
      Run.start(flow)
    end

    test "a step record reads back the outputs it was saved with" do
      record = StepRecord.create!(run: started_run, key: "a", step: "a", position: 1, outputs: { "result" => "passed", "coverage" => 91 })

      assert_equal({ "result" => "passed", "coverage" => 91 }, StepRecord.find(record.id).outputs)
    end

    test "recording a step with no named inputs saves an empty pointer list and loads no other visit keys" do
      run = started_run
      key_loads = []
      subscriber = ActiveSupport::Notifications.subscribe("sql.active_record") do |*, payload|
        key_loads << payload[:sql] if payload[:sql].match?(/SELECT\s+"easy_flow_step_records"\."key"\s+FROM/i)
      end

      run.record("a", "x")

      assert_equal [ [], [] ], [ run.step_records.find_by!(key: "a").inputs, key_loads ]
    ensure
      ActiveSupport::Notifications.unsubscribe(subscriber) if subscriber
    end

    class Shelf
      def reads
        %w[stock]
      end

      def carry_out(_name, _values)
        { "title" => "Boots" }
      end
    end

    def reading_run
      flow = Definition.create!(host: "dummy", slug: "reading-steps")
      flow.publish_version(flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "reading-steps", "entry" => "pick",
        "nodes" => [ { "id" => "pick", "type" => "question", "text" => "Which?", "options" => [ "good" ] },
                     { "id" => "lookup", "type" => "read_data", "data" => "stock", "inputs" => [ { "name" => "sku", "step" => "pick", "output" => "answer" } ] } ],
        "edges" => [ { "from" => "pick", "to" => "lookup" } ] })))
      Run.start(flow)
    end

    test "a saved step that reads one output of an earlier step records a pointer to that step's visit and the output" do
      EasyFlow.data_source = Shelf.new
      run = reading_run
      run.record("pick", "good")

      run.advance

      assert_equal [ { "visit" => "pick", "output" => "answer" } ], run.step_records.find_by!(key: "lookup").inputs
    ensure
      EasyFlow.data_source = nil
    end

    test "a saved step's record shows the step's own outputs alongside the pointers to its inputs" do
      EasyFlow.data_source = Shelf.new
      run = reading_run
      run.record("pick", "good")
      run.advance

      record = StepRecord.find_by!(run: run, key: "lookup")

      assert_equal({ "outputs" => { "title" => "Boots", "result" => "passed" }, "inputs" => [ { "visit" => "pick", "output" => "answer" } ] },
        record.attributes.slice("outputs", "inputs"))
    ensure
      EasyFlow.data_source = nil
    end

    test "reading a saved step's inputs through its pointers gives the values of the outputs the step was given" do
      EasyFlow.data_source = Shelf.new
      run = reading_run
      run.record("pick", "good")
      run.advance

      record = StepRecord.find_by!(run: run, key: "lookup")

      assert_equal [ "good" ], record.input_values
    ensure
      EasyFlow.data_source = nil
    end

    test "reading a saved step's inputs after the earlier step ran again does not give the later visit's values" do
      EasyFlow.data_source = Shelf.new
      run = reading_run
      run.record("pick", "good")
      run.advance

      run.record("pick@2", "bad")

      assert_equal [ "good" ], StepRecord.find_by!(run: run, key: "lookup").input_values
    ensure
      EasyFlow.data_source = nil
    end

    test "a saved step's record holds no copy of the value of an earlier output it read" do
      EasyFlow.data_source = Shelf.new
      run = reading_run
      run.record("pick", "good")

      run.advance

      assert_not_includes StepRecord.find_by!(run: run, key: "lookup").attributes.to_json, "\"good\""
    ensure
      EasyFlow.data_source = nil
    end

    def twice_reading_run
      flow = Definition.create!(host: "dummy", slug: "twice-reading-steps")
      flow.publish_version(flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "twice-reading-steps", "entry" => "pick",
        "nodes" => [ { "id" => "pick", "type" => "question", "text" => "Which?", "options" => [ "good" ] },
                     { "id" => "size", "type" => "question", "text" => "What size?", "options" => [ "large" ] },
                     { "id" => "lookup", "type" => "read_data", "data" => "stock",
                       "inputs" => [ { "name" => "sku", "step" => "pick", "output" => "answer" }, { "name" => "size", "step" => "size", "output" => "answer" } ] } ],
        "edges" => [ { "from" => "pick", "to" => "size" }, { "from" => "size", "to" => "lookup" } ] })))
      Run.start(flow)
    end

    test "a saved step that reads two outputs of earlier steps records a pointer to each of them" do
      EasyFlow.data_source = Shelf.new
      run = twice_reading_run
      run.record("pick", "good")
      run.record("size", "large")

      run.advance

      assert_equal [ { "visit" => "pick", "output" => "answer" }, { "visit" => "size", "output" => "answer" } ], run.step_records.find_by!(key: "lookup").inputs
    ensure
      EasyFlow.data_source = nil
    end

    test "recording a step that names two inputs points each at its matching earlier visit without loading every visit key" do
      EasyFlow.data_source = Shelf.new
      run = twice_reading_run
      run.record("pick", "good")
      run.record("size", "large")
      key_loads = []
      subscriber = ActiveSupport::Notifications.subscribe("sql.active_record") do |*, payload|
        key_loads << payload[:sql] if payload[:sql].match?(/SELECT\s+"easy_flow_step_records"\."key"\s+FROM/i)
      end

      run.advance

      assert_equal [ [ { "visit" => "pick", "output" => "answer" }, { "visit" => "size", "output" => "answer" } ], [] ],
        [ run.step_records.find_by!(key: "lookup").inputs, key_loads ]
    ensure
      ActiveSupport::Notifications.unsubscribe(subscriber) if subscriber
      EasyFlow.data_source = nil
    end

    def queries_recording_lookup_after(visits)
      Definition.where(slug: "twice-reading-steps").update_all(slug: "twice-reading-steps-earlier-#{SecureRandom.hex(4)}")
      run = twice_reading_run
      run.record("pick", "good")
      (2..(visits - 1)).each { |number| run.record("pick@#{number}", "good") }
      run.record("size", "large")
      queries = []
      subscriber = ActiveSupport::Notifications.subscribe("sql.active_record") do |*, payload|
        queries << payload[:sql] unless %w[SCHEMA TRANSACTION].include?(payload[:name]) || payload[:cached] || payload[:sql].match?(/\A\s*(BEGIN|COMMIT|SAVEPOINT|RELEASE)/i)
      end
      run.advance
      queries.size
    ensure
      ActiveSupport::Notifications.unsubscribe(subscriber) if subscriber
    end

    test "recording a visit for a step that names two inputs takes the same number of database queries on a run with 10 visits as on a run with 100" do
      EasyFlow.data_source = Shelf.new

      assert_equal queries_recording_lookup_after(10), queries_recording_lookup_after(100)
    ensure
      EasyFlow.data_source = nil
    end

    test "recording a visit for a step that names two inputs loads the key of no visit of a step it does not name, however many the run has" do
      EasyFlow.data_source = Shelf.new
      run = twice_reading_run
      run.record("pick", "good")
      run.record("size", "large")
      (1..100).each { |number| run.record("filler@#{number}", "x") }
      keys_loaded = []
      reading_again = false
      subscriber = ActiveSupport::Notifications.subscribe("sql.active_record") do |*, payload|
        next if reading_again
        next unless payload[:sql].match?(/\A\s*SELECT.*"key"/im) && payload[:sql].include?("easy_flow_step_records")

        reading_again = true
        keys_loaded.concat(ActiveRecord::Base.lease_connection.select_all(payload[:sql], "Read again", payload[:binds]).rows.flatten)
        reading_again = false
      end

      run.advance

      assert_equal [], keys_loaded.grep(/\Afiller/)
    ensure
      ActiveSupport::Notifications.unsubscribe(subscriber) if subscriber
      EasyFlow.data_source = nil
    end

    test "an input read from a step visited once points at that step's only visit" do
      EasyFlow.data_source = Shelf.new
      run = reading_run
      run.record("pick", "good")

      run.advance

      assert_equal [ "pick" ], run.step_records.find_by!(key: "lookup").inputs.map { |pointer| pointer["visit"] }
    ensure
      EasyFlow.data_source = nil
    end

    test "an input read from a step visited more than once points at that step's latest visit" do
      EasyFlow.data_source = Shelf.new
      run = reading_run
      run.record("pick", "good")
      run.record("pick@2", "good")
      run.record("pick@10", "good")
      run.record("pick@3", "good")

      run.advance

      assert_equal [ "pick@10" ], run.step_records.find_by!(key: "lookup").inputs.map { |pointer| pointer["visit"] }
    ensure
      EasyFlow.data_source = nil
    end

    test "an input read from a step never points at a visit of a different step whose name starts the same way" do
      EasyFlow.data_source = Shelf.new
      run = reading_run
      run.record("pick", "good")
      run.record("pick@2", "good")
      run.record("pickle@9", "x")
      run.record("pick_up@12", "x")
      run.record("pick2", "x")

      run.advance

      assert_equal [ "pick@2" ], run.step_records.find_by!(key: "lookup").inputs.map { |pointer| pointer["visit"] }
    ensure
      EasyFlow.data_source = nil
    end

    def owner_reading_run
      flow = Definition.create!(host: "dummy", slug: "owner-reading-steps")
      flow.publish_version(flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "owner-reading-steps", "entry" => "pick",
        "nodes" => [ { "id" => "pick", "type" => "question", "text" => "Which?", "options" => [ "good" ] },
                     { "id" => "lookup", "type" => "read_data", "data" => "stock",
                       "inputs" => [ { "name" => "sku", "from_run_owner" => true, "step" => "pick", "output" => "answer" } ] } ],
        "edges" => [ { "from" => "pick", "to" => "lookup" } ] })))
      Run.start(flow)
    end

    test "a saved step records no pointer for an input that reads the run's owner, even with an earlier step still named on it" do
      EasyFlow.data_source = Shelf.new
      run = owner_reading_run
      run.record("pick", "good")

      run.advance

      assert_equal [], run.step_records.find_by!(key: "lookup").inputs
    ensure
      EasyFlow.data_source = nil
    end

    def branch_skipping_run
      flow = Definition.create!(host: "dummy", slug: "branch-skipping-steps")
      flow.publish_version(flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "branch-skipping-steps", "entry" => "pick",
        "nodes" => [ { "id" => "pick", "type" => "question", "text" => "Which?", "options" => [ "good", "bad" ] },
                     { "id" => "reason", "type" => "question", "text" => "Why?", "options" => [ "worn" ] },
                     { "id" => "lookup", "type" => "read_data", "data" => "stock", "inputs" => [ { "name" => "sku", "step" => "reason", "output" => "answer" } ] } ],
        "edges" => [ { "from" => "pick", "to" => "lookup", "on" => "good" }, { "from" => "pick", "to" => "reason", "on" => "bad" },
                     { "from" => "reason", "to" => "lookup" } ] })))
      Run.start(flow)
    end

    test "a saved step records no pointer for an input naming an earlier step that has no recorded visit" do
      EasyFlow.data_source = Shelf.new
      run = branch_skipping_run
      run.record("pick", "good")

      run.advance

      assert_equal [], run.step_records.find_by!(key: "lookup").inputs
    ensure
      EasyFlow.data_source = nil
    end

    def per_item_reading_run
      flow = Definition.create!(host: "dummy", slug: "per-item-reading-steps", persists: :each_step)
      flow.publish_version(flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "per-item-reading-steps", "entry" => "outline",
        "nodes" => [ { "id" => "outline", "type" => "question", "text" => "Which?", "options" => [ "both" ] },
                     { "id" => "variants", "type" => "for_each", "list" => "outline.variants", "holds" => [ "write", "lookup" ] },
                     { "id" => "write", "type" => "question", "text" => "Copy?", "options" => [ "good" ] },
                     { "id" => "lookup", "type" => "read_data", "data" => "stock", "inputs" => [ { "name" => "sku", "step" => "write", "output" => "answer" } ] } ],
        "edges" => [ { "from" => "outline", "to" => "variants" }, { "from" => "variants", "to" => "write" }, { "from" => "write", "to" => "lookup" } ] })))
      Run.start(flow)
    end

    test "a saved step inside a For each records a pointer to the held step's visit for the same item and pass" do
      EasyFlow.data_source = Shelf.new
      run = per_item_reading_run
      run.record("outline", { "variants" => %w[short long] })
      run.record("write@item1", "good")
      run.advance
      run.record("write@item2", "good")

      run.advance

      assert_equal [ { "visit" => "write@item2", "output" => "answer" } ], run.step_records.find_by!(key: "lookup@item2").inputs
    ensure
      EasyFlow.data_source = nil
    end

    test "a saved step keeps its pointers when the run rewrites its step records to discard the last step" do
      EasyFlow.data_source = Shelf.new
      run = per_item_reading_run
      run.record("outline", { "variants" => %w[short long] })
      run.record("write@item1", "good")
      run.advance
      run.record("write@item2", "good")

      run.discard_last

      assert_equal [ { "visit" => "write@item1", "output" => "answer" } ], run.step_records.find_by!(key: "lookup@item1").inputs
    ensure
      EasyFlow.data_source = nil
    end

    def current_item_reading_run
      flow = Definition.create!(host: "dummy", slug: "current-item-reading-steps", persists: :each_step)
      flow.publish_version(flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "current-item-reading-steps", "entry" => "outline",
        "nodes" => [ { "id" => "outline", "type" => "question", "text" => "Which?", "options" => [ "both" ] },
                     { "id" => "variants", "type" => "for_each", "list" => "outline.variants", "holds" => [ "lookup" ] },
                     { "id" => "lookup", "type" => "read_data", "data" => "stock", "inputs" => [ { "name" => "sku", "current_item" => true } ] } ],
        "edges" => [ { "from" => "outline", "to" => "variants" }, { "from" => "variants", "to" => "lookup" } ] })))
      Run.start(flow)
    end

    test "a saved step that reads the current item records a pointer to that item within the list output of the earlier step's visit" do
      EasyFlow.data_source = Shelf.new
      run = current_item_reading_run
      run.record("outline", { "variants" => %w[short long] })

      run.advance

      assert_equal [ { "visit" => "outline", "output" => "variants", "item" => 2 } ], run.step_records.find_by!(key: "lookup@item2").inputs
    ensure
      EasyFlow.data_source = nil
    end

    test "reading the current item through its pointer gives the item the step was given, even after the list step runs again" do
      EasyFlow.data_source = Shelf.new
      run = current_item_reading_run
      run.record("outline", { "variants" => %w[short long] })
      run.advance

      run.record("outline@2", { "variants" => %w[wide narrow] })

      assert_equal [ "long" ], StepRecord.find_by!(run: run, key: "lookup@item2").input_values
    ensure
      EasyFlow.data_source = nil
    end

    test "a step that names inputs is not given the output of an earlier step it does not name" do
      given = []
      EasyFlow.step(:probe) do
        process do |_node, state|
          given << state["colour"]
          "done"
        end
      end
      flow = Definition.create!(host: "dummy", slug: "unnamed-reading-steps")
      flow.publish_version(flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "unnamed-reading-steps", "entry" => "pick",
        "nodes" => [ { "id" => "pick", "type" => "question", "text" => "Which?", "options" => [ "good" ] },
                     { "id" => "colour", "type" => "question", "text" => "What colour?", "options" => [ "red" ] },
                     { "id" => "work", "type" => "probe", "inputs" => [ { "name" => "sku", "step" => "pick", "output" => "answer" } ] } ],
        "edges" => [ { "from" => "pick", "to" => "colour" }, { "from" => "colour", "to" => "work" } ] })))
      run = Run.start(flow)
      run.record("pick", "good")
      run.record("colour", "red")

      run.advance

      assert_equal [ nil ], given
    ensure
      EasyFlow.registry.instance_variable_get(:@step_types).delete(:probe)
    end

    test "a step whose input names a step visited more than once is given the latest visit's output" do
      given = []
      EasyFlow.step(:probe) do
        process do |_node, state|
          given << state["pick"]
          "done"
        end
      end
      flow = Definition.create!(host: "dummy", slug: "revisited-reading-steps")
      flow.publish_version(flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "revisited-reading-steps", "entry" => "pick",
        "nodes" => [ { "id" => "pick", "type" => "question", "text" => "Which?", "options" => [ "good", "bad" ] },
                     { "id" => "fork", "type" => "switch", "step" => "pick" },
                     { "id" => "work", "type" => "probe", "inputs" => [ { "name" => "sku", "step" => "pick", "output" => "answer" } ] } ],
        "edges" => [ { "from" => "pick", "to" => "fork" }, { "from" => "fork", "to" => "pick", "on" => "bad" }, { "from" => "fork", "to" => "work", "on" => "good" } ] })))
      run = Run.start(flow)
      run.record("pick", "bad")
      run.record("pick@2", "good")

      run.advance

      assert_equal [ "good" ], given
    ensure
      EasyFlow.registry.instance_variable_get(:@step_types).delete(:probe)
    end

    test "a step whose type has no inputs setting is still given the earlier output it reads" do
      flow = Definition.create!(host: "dummy", slug: "counting-steps")
      flow.publish_version(flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "counting-steps", "entry" => "pick",
        "nodes" => [ { "id" => "pick", "type" => "question", "text" => "Which?", "options" => [ "good" ] },
                     { "id" => "tally", "type" => "count", "step" => "pick", "answer" => "good" } ],
        "edges" => [ { "from" => "pick", "to" => "tally" } ] })))
      run = Run.start(flow)
      run.record("pick", "good")

      run.advance

      assert_equal 1, run.recorded[:tally]
    end

    test "a step inside a For each with a current-item input is still given its own item from the list step's output" do
      given = []
      shelf = Shelf.new
      shelf.define_singleton_method(:carry_out) do |_name, values|
        given << values["sku"]
        {}
      end
      EasyFlow.data_source = shelf
      run = current_item_reading_run
      run.record("outline", { "variants" => %w[short long] })

      run.advance

      assert_equal %w[short long], given
    ensure
      EasyFlow.data_source = nil
    end
  end
end
