require "test_helper"

module EasyFlow
  class ForEachTest < ActiveSupport::TestCase
    def registry
      @registry ||= Registry.new.tap do |built|
        built.register(Start.step_type)
        built.register(ForEach.step_type)
        built.register(StepType.define(:ask) { awaits_input })
        built.register(StepType.define(:stamp) { process { |node, _state| "stamped #{node.id}" } })
        built.register(StepType.define(:reported) do
          awaits_input
          output :result, values: %w[passed failed retry]
          route { |node, state| state[node.id]["result"] }
        end)
      end
    end

    def drawing
      { "nodes" => [ { "id" => "start", "type" => "start" }, { "id" => "outline", "type" => "ask" },
                     { "id" => "variants", "type" => "for_each", "list" => "outline.variants", "holds" => [ "write" ] },
                     { "id" => "write", "type" => "ask" }, { "id" => "after", "type" => "ask" } ],
        "edges" => [ { "from" => "start", "to" => "outline" }, { "from" => "outline", "to" => "variants" },
                     { "from" => "variants", "to" => "write" }, { "from" => "write", "to" => "after" } ] }
    end

    def digest(document = drawing)
      Digest.new(Document.new(document, registry: registry), registry: registry)
    end

    def retrying
      drawing.merge("nodes" => drawing["nodes"].map { |node| node["id"] == "write" ? node.merge("type" => "reported") : node },
                    "edges" => drawing["edges"].map { |edge| edge["from"] == "write" ? edge.merge("on" => "passed") : edge } + [ { "from" => "write", "to" => "write", "on" => "retry" } ])
    end

    def failing
      retried = retrying
      retried.merge("nodes" => retried["nodes"].map { |node| node["id"] == "variants" ? node.merge("holds" => %w[write fix]) : node } + [ { "id" => "fix", "type" => "ask" } ],
                    "edges" => retried["edges"] + [ { "from" => "write", "to" => "fix", "on" => "failed" }, { "from" => "fix", "to" => "after" } ])
    end

    def advanced(document, state)
      progress = Class.new(Progress::Loose) { define_method(:saved?) { true } }.new(nil, state, document)
      Runner.new(document, registry: registry).run(progress)
      progress.recorded
    end

    def outlined
      { "outline" => { "variants" => %w[short long plain] } }
    end

    def stored_run
      flow = Definition.create!(host: "dummy", slug: "per-item", persists: :each_step)
      flow.publish_version(flow.definition_versions.create!(number: 1, definition: drawing.merge("slug" => "per-item", "nodes" => drawing["nodes"].map { |node| node["type"] == "ask" ? node.merge("type" => "question") : node })))
      Run.start(flow).tap { |run| run.record("outline", outlined["outline"]) }
    end

    test "after a visit to a held step followed by another held step in the same item, the run's next step is that held step, as replaying the whole run gives" do
      two_held = drawing.merge("slug" => "per-item-two",
                               "nodes" => drawing["nodes"].map { |node| node["type"] == "ask" ? node.merge("type" => "question") : node }
                                                          .map { |node| node["id"] == "variants" ? node.merge("holds" => %w[write check]) : node } + [ { "id" => "check", "type" => "question" } ],
                               "edges" => drawing["edges"].map { |edge| edge["from"] == "write" && edge["to"] == "after" ? edge.merge("to" => "check") : edge } + [ { "from" => "check", "to" => "after" } ])
      flow = Definition.create!(host: "dummy", slug: "per-item-two", persists: :each_step)
      flow.publish_version(flow.definition_versions.create!(number: 1, definition: two_held))
      run = Run.start(flow)
      run.record("outline", outlined["outline"])
      run.record("write@item1", "short-copy")

      replayed = run.digest.next_step(run.recorded.transform_keys(&:to_s)).id

      assert_equal [ "check@item1", "check@item1" ], [ run.reload.next_step.id, replayed ]
    end

    test "after the last held step's visit for an item that has more items after it, the run's next step is the first held step for the following item, as replaying the whole run gives, with no earlier visit's outputs read but the list's" do
      two_held = drawing.merge("slug" => "per-item-last",
                               "nodes" => drawing["nodes"].map { |node| node["type"] == "ask" ? node.merge("type" => "question") : node }
                                                          .map { |node| node["id"] == "variants" ? node.merge("holds" => %w[write check]) : node } + [ { "id" => "check", "type" => "question" } ],
                               "edges" => drawing["edges"].map { |edge| edge["from"] == "write" && edge["to"] == "after" ? edge.merge("to" => "check") : edge } + [ { "from" => "check", "to" => "after" } ])
      flow = Definition.create!(host: "dummy", slug: "per-item-last", persists: :each_step)
      flow.publish_version(flow.definition_versions.create!(number: 1, definition: two_held))
      run = Run.start(flow)
      [ [ "outline", outlined["outline"] ], [ "write@item1", "a" ], [ "check@item1", "b" ], [ "write@item2", "c" ] ].each { |key, value| run.record(key, value) }
      run = Run.find(run.id)
      rows = 0
      subscriber = ActiveSupport::Notifications.subscribe("sql.active_record") do |*, payload|
        rows += payload[:row_count].to_i if payload[:sql].match?(/\A\s*SELECT/i) && payload[:sql].include?("easy_flow_step_records")
      end
      begin
        run.record("check@item2", "d")
      ensure
        ActiveSupport::Notifications.unsubscribe(subscriber)
      end

      replayed = run.digest.next_step(run.recorded.transform_keys(&:to_s)).id

      assert_equal [ "write@item3", "write@item3", true ], [ run.reload.next_step.id, replayed, rows <= 2 ]
    end

    test "after a routing held step's visit in a run with 100 recorded visits, the run's next step is the held step of the following item, as replaying the whole run gives, with no other visit's outputs read but the list's" do
      EasyFlow.step(:box_reported) { awaits_input; route { |node, state| state[node.id].is_a?(Hash) ? state[node.id]["result"] : nil } }
      routed = drawing.merge("slug" => "per-item-routed",
                             "nodes" => drawing["nodes"].map { |node| node["type"] == "ask" ? node.merge("type" => node["id"] == "write" ? "box_reported" : "question") : node },
                             "edges" => drawing["edges"].map { |edge| edge["from"] == "write" ? edge.merge("on" => "passed") : edge })
      flow = Definition.create!(host: "dummy", slug: "per-item-routed", persists: :each_step)
      flow.publish_version(flow.definition_versions.create!(number: 1, definition: routed))
      run = Run.start(flow)
      done = { "value" => { "result" => "passed" }, "completed_at" => Time.current.utc.iso8601 }
      run.store_visits({ "outline" => { "value" => { "variants" => (1..100).map { |number| "v#{number}" } }, "completed_at" => Time.current.utc.iso8601 } }
                         .merge((1..98).to_h { |item| [ "write@item#{item}", done ] }))
      run = Run.find(run.id)
      rows = 0
      subscriber = ActiveSupport::Notifications.subscribe("sql.active_record") do |*, payload|
        rows += payload[:row_count].to_i if payload[:sql].match?(/\A\s*SELECT/i) && payload[:sql].include?("easy_flow_step_records")
      end
      begin
        run.record("write@item99", { "result" => "passed" })
      ensure
        ActiveSupport::Notifications.unsubscribe(subscriber)
      end

      replayed = run.digest.next_step(run.recorded.transform_keys(&:to_s)).id

      assert_equal [ "write@item100", "write@item100", true ], [ run.reload.next_step.id, replayed, rows <= 2 ]
    end

    test "after a visit inside the box in a run with 100 recorded visits, no earlier visit's outputs are read but the list's" do
      flow = Definition.create!(host: "dummy", slug: "per-item-unread", persists: :each_step)
      flow.publish_version(flow.definition_versions.create!(number: 1, definition: drawing.merge("slug" => "per-item-unread", "nodes" => drawing["nodes"].map { |node| node["type"] == "ask" ? node.merge("type" => "question") : node })))
      run = Run.start(flow)
      done = { "value" => "copy", "completed_at" => Time.current.utc.iso8601 }
      run.store_visits({ "outline" => { "value" => { "variants" => (1..100).map { |number| "v#{number}" } }, "completed_at" => Time.current.utc.iso8601 } }
                         .merge((1..99).to_h { |item| [ "write@item#{item}", done ] }))
      run = Run.find(run.id)
      read = []
      subscriber = ActiveSupport::Notifications.subscribe("sql.active_record") do |*, payload|
        read << payload[:row_count].to_i if payload[:sql].match?(/\A\s*SELECT/i) && payload[:sql].include?("easy_flow_step_records")
      end
      begin
        run.record("write@item100", "copy")
      ensure
        ActiveSupport::Notifications.unsubscribe(subscriber)
      end

      assert_operator read.sum, :<=, 2
    end

    test "after the last held step's visit for the last item in a run with 100 recorded visits, working out the next step names the step after the box with no other visit's outputs read but the list's" do
      flow = Definition.create!(host: "dummy", slug: "per-item-after-unread", persists: :each_step)
      flow.publish_version(flow.definition_versions.create!(number: 1, definition: drawing.merge("slug" => "per-item-after-unread", "nodes" => drawing["nodes"].map { |node| node["type"] == "ask" ? node.merge("type" => "question") : node })))
      run = Run.start(flow)
      done = { "value" => "copy", "completed_at" => Time.current.utc.iso8601 }
      run.store_visits({ "outline" => { "value" => { "variants" => (1..100).map { |number| "v#{number}" } }, "completed_at" => Time.current.utc.iso8601 } }
                         .merge((1..99).to_h { |item| [ "write@item#{item}", done ] }))
      run = Run.find(run.id)
      run.record("write@item100", "copy")
      run = Run.find(run.id)
      rows = 0
      subscriber = ActiveSupport::Notifications.subscribe("sql.active_record") do |*, payload|
        rows += payload[:row_count].to_i if payload[:sql].match?(/\A\s*SELECT/i) && payload[:sql].include?("easy_flow_step_records")
      end
      begin
        following = run.next_step&.id
      ensure
        ActiveSupport::Notifications.unsubscribe(subscriber)
      end

      assert_equal [ "after", true ], [ following, rows <= 2 ]
    end

    test "after the last held step's visit for the last item in a run with 100 recorded visits, working out the next step after the box reads no visit's outputs but the list's and the items' held steps" do
      reading = [ { "name" => "items", "step" => "variants", "output" => "items" } ]
      document = drawing.merge("slug" => "per-item-needed",
                               "nodes" => drawing["nodes"].map { |node| node["id"] == "after" ? node.merge("inputs" => reading) : node }
                                                          .map { |node| node["type"] == "ask" ? node.merge("type" => "question") : node } + [ { "id" => "prep", "type" => "question" } ],
                               "edges" => drawing["edges"].map { |edge| edge["from"] == "start" ? edge.merge("to" => "prep") : edge } + [ { "from" => "prep", "to" => "outline" } ])
      flow = Definition.create!(host: "dummy", slug: "per-item-needed", persists: :each_step)
      flow.publish_version(flow.definition_versions.create!(number: 1, definition: document))
      run = Run.start(flow)
      done = { "value" => "copy", "completed_at" => Time.current.utc.iso8601 }
      run.store_visits({ "prep" => { "value" => "ready", "completed_at" => Time.current.utc.iso8601 },
                         "outline" => { "value" => { "variants" => (1..100).map { |number| "v#{number}" } }, "completed_at" => Time.current.utc.iso8601 } }
                         .merge((1..99).to_h { |item| [ "write@item#{item}", done ] }))
      run = Run.find(run.id)
      rows = 0
      subscriber = ActiveSupport::Notifications.subscribe("sql.active_record") do |*, payload|
        rows += payload[:row_count].to_i if payload[:sql].match?(/\A\s*SELECT/i) && payload[:sql].include?("easy_flow_step_records")
      end
      begin
        run.record("write@item100", "copy")
        following = run.next_step&.id
      ensure
        ActiveSupport::Notifications.unsubscribe(subscriber)
      end

      assert_equal [ "after", true ], [ following, rows <= 101 ]
    end

    test "recording a visit on a for_each box run takes the same number of database queries with 10 recorded visits as with 100" do
      counts = [ 10, 100 ].map do |visits|
        slug = "per-item-queries-#{visits}"
        flow = Definition.create!(host: "dummy", slug: slug, persists: :each_step)
        flow.publish_version(flow.definition_versions.create!(number: 1, definition: drawing.merge("slug" => slug, "nodes" => drawing["nodes"].map { |node| node["type"] == "ask" ? node.merge("type" => "question") : node })))
        run = Run.start(flow)
        done = { "value" => "copy", "completed_at" => Time.current.utc.iso8601 }
        run.store_visits({ "outline" => { "value" => { "variants" => (1..visits).map { |number| "v#{number}" } }, "completed_at" => Time.current.utc.iso8601 } }
                           .merge((1..(visits - 2)).to_h { |item| [ "write@item#{item}", done ] }))
        run = Run.find(run.id)
        queries = 0
        subscriber = ActiveSupport::Notifications.subscribe("sql.active_record") do |*, payload|
          queries += 1 unless payload[:name] == "SCHEMA"
        end
        begin
          run.record("write@item#{visits - 1}", "copy")
        ensure
          ActiveSupport::Notifications.unsubscribe(subscriber)
        end
        queries
      end

      assert_equal counts.first, counts.last
    end

    test "recording a visit inside a for_each box that holds two steps reads the same number of visit outputs with 10 recorded visits as with 100" do
      rows = [ 10, 100 ].map do |visits|
        slug = "per-item-rows-#{visits}"
        two_held = drawing.merge("slug" => slug,
                                 "nodes" => drawing["nodes"].map { |node| node["type"] == "ask" ? node.merge("type" => "question") : node }
                                                            .map { |node| node["id"] == "variants" ? node.merge("holds" => %w[write check]) : node } + [ { "id" => "check", "type" => "question" } ],
                                 "edges" => drawing["edges"].map { |edge| edge["from"] == "write" && edge["to"] == "after" ? edge.merge("to" => "check") : edge } + [ { "from" => "check", "to" => "after" } ])
        flow = Definition.create!(host: "dummy", slug: slug, persists: :each_step)
        flow.publish_version(flow.definition_versions.create!(number: 1, definition: two_held))
        run = Run.start(flow)
        done = { "value" => "copy", "completed_at" => Time.current.utc.iso8601 }
        run.store_visits({ "outline" => { "value" => { "variants" => (1..visits).map { |number| "v#{number}" } }, "completed_at" => Time.current.utc.iso8601 } }
                           .merge((1..(visits - 2)).to_h { |item| [ "write@item#{item}", done ] }))
        run = Run.find(run.id)
        read = 0
        subscriber = ActiveSupport::Notifications.subscribe("sql.active_record") do |*, payload|
          read += payload[:row_count].to_i if payload[:sql].match?(/\A\s*SELECT/i) && payload[:sql].include?("easy_flow_step_records")
        end
        begin
          run.record("write@item#{visits - 1}", "copy")
        ensure
          ActiveSupport::Notifications.unsubscribe(subscriber)
        end
        read
      end

      assert_equal rows.first, rows.last
    end

    test "after the last held step's visit for the last item, the run's next step is the step after the box, as replaying the whole run gives" do
      run = stored_run
      run.record("write@item1", "a")
      run.record("write@item2", "b")
      run.record("write@item3", "c")

      replayed = run.digest.next_step(run.recorded.transform_keys(&:to_s)).id

      assert_equal [ "after", "after" ], [ Run.find(run.id).next_step.id, replayed ]
    end

    test "after the last held step's visit for the last item, the run holds the box's result, items, passed and failed counts" do
      run = stored_run
      run.record("write@item1", "a")
      run.record("write@item2", "b")
      run.record("write@item3", "c")

      assert_equal({ "result" => "passed", "items" => [ { "write" => "a" }, { "write" => "b" }, { "write" => "c" } ], "passed" => 3, "failed" => 0 },
                   Run.find(run.id).recorded[:variants])
    end

    test "after the last held step's visit for the last item, the run holds the box's items output listing each item's held-step values in item order" do
      run = stored_run
      run.record("write@item1", "first-copy")
      run.record("write@item2", "second-copy")
      run.record("write@item3", "third-copy")

      assert_equal [ { "write" => "first-copy" }, { "write" => "second-copy" }, { "write" => "third-copy" } ],
                   Run.find(run.id).recorded[:variants]["items"]
    end

    test "after the last held step's visit for the last item, the step after the box is given every item's values with the same number of database queries and step lookups for 5 items as for 100" do
      results = [ 5, 100 ].map do |count|
        slug = "per-item-every-#{count}"
        reading = [ { "name" => "items", "step" => "variants", "output" => "items" } ]
        document = drawing.merge("slug" => slug, "nodes" => drawing["nodes"].map { |node| node["id"] == "after" ? node.merge("inputs" => reading) : node }
                                                                           .map { |node| node["type"] == "ask" ? node.merge("type" => "question") : node })
        flow = Definition.create!(host: "dummy", slug: slug, persists: :each_step)
        flow.publish_version(flow.definition_versions.create!(number: 1, definition: document))
        run = Run.start(flow)
        stamp = Time.current.utc.iso8601
        run.store_visits({ "outline" => { "value" => { "variants" => (1..count).map { |number| "v#{number}" } }, "completed_at" => stamp } }
                           .merge((1...count).to_h { |item| [ "write@item#{item}", { "value" => "copy#{item}", "completed_at" => stamp } ] }))
        run = Run.find(run.id)
        queries = 0
        subscriber = ActiveSupport::Notifications.subscribe("sql.active_record") do |*, payload|
          queries += 1 unless payload[:name] == "SCHEMA"
        end
        built = 0
        counter_on = { on: true }
        counter = Module.new { define_method(:nodes) { |*args| built += 1 if counter_on[:on]; super(*args) } }
        Document.prepend(counter)
        begin
          run.record("write@item#{count}", "copy#{count}")
          following = run.next_step
          given = Inputs.values_of(following, run.state.transform_keys(&:to_s), run: run)
        ensure
          counter_on[:on] = false
          ActiveSupport::Notifications.unsubscribe(subscriber)
        end
        [ [ queries, built ], given["items"].map { |item| item["write"] } ]
      end

      assert_equal [ results.first.first, (1..100).map { |item| "copy#{item}" } ], [ results.last.first, results.last.last ]
    end

    test "a step after a box over 3 items, each with a recorded held-step value, that names the box's items output as an input is given the 3 items' values in order" do
      run = stored_run
      run.record("write@item1", "first-copy")
      run.record("write@item2", "second-copy")
      run.record("write@item3", "third-copy")
      run = Run.find(run.id)
      reading = Node.new(id: "after", type: "question", config: { "inputs" => [ { "name" => "items", "step" => "variants", "output" => "items" } ] })

      assert_equal({ "items" => [ { "write" => "first-copy" }, { "write" => "second-copy" }, { "write" => "third-copy" } ] },
                   Inputs.values_of(reading, run.state.transform_keys(&:to_s), run: run))
    end

    test "advancing a run past a box over 3 items hands a data step after the box that names the box's items output the 3 items' values in order" do
      shelf = Class.new do
        attr_reader :given

        def reads = %w[stock]
        def writes = []

        def carry_out(_name, values)
          @given = values
          {}
        end
      end.new
      EasyFlow.data_source = shelf
      kinds = { "ask" => "question" }
      document = drawing.merge("slug" => "per-item-data",
                               "nodes" => drawing["nodes"].map do |node|
                                 next node.merge("type" => "read_data", "data" => "stock", "inputs" => [ { "name" => "items", "step" => "variants", "output" => "items" } ]) if node["id"] == "after"

                                 node.merge("type" => kinds.fetch(node["type"], node["type"]))
                               end)
      flow = Definition.create!(host: "dummy", slug: "per-item-data", persists: :each_step)
      flow.publish_version(flow.definition_versions.create!(number: 1, definition: document))
      run = Run.start(flow)
      [ [ "outline", outlined["outline"] ], [ "write@item1", "first-copy" ], [ "write@item2", "second-copy" ], [ "write@item3", "third-copy" ] ].each { |key, value| run.record(key, value) }

      Run.find(run.id).advance

      assert_equal({ "items" => [ { "write" => "first-copy" }, { "write" => "second-copy" }, { "write" => "third-copy" } ] }, shelf.given)
    ensure
      EasyFlow.data_source = nil
    end

    test "after the last held step's visit for the last item of the box's second pass, the run holds the second pass's items under the box's second visit" do
      document = looping.merge("slug" => "per-item-twice", "nodes" => looping["nodes"].map { |node| node["type"] == "ask" || node["type"] == "reported" ? node.merge("type" => "question") : node })
      flow = Definition.create!(host: "dummy", slug: "per-item-twice", persists: :each_step)
      flow.publish_version(flow.definition_versions.create!(number: 1, definition: document))
      run = Run.start(flow)
      [ [ "outline", { "variants" => %w[a b] } ], [ "write@item1", "a" ], [ "write@item2", "b" ], [ "review", "again" ],
        [ "outline@2", { "variants" => %w[x y z] } ], [ "write@item1@pass2", "x" ], [ "write@item2@pass2", "y" ], [ "write@item3@pass2", "z" ] ].each { |key, value| run.record(key, value) }

      assert_equal [ { "write" => "x" }, { "write" => "y" }, { "write" => "z" } ], Run.find(run.id).recorded[:"variants@2"]&.fetch("items")
    end

    test "after a visit to a step after the box, the run's next step is the one that replaying the whole run gives" do
      extended = drawing.merge("slug" => "per-item-beyond",
                               "nodes" => drawing["nodes"].map { |node| node["type"] == "ask" ? node.merge("type" => "question") : node } + [ { "id" => "finish", "type" => "question" } ],
                               "edges" => drawing["edges"] + [ { "from" => "after", "to" => "finish" } ])
      flow = Definition.create!(host: "dummy", slug: "per-item-beyond", persists: :each_step)
      flow.publish_version(flow.definition_versions.create!(number: 1, definition: extended))
      run = Run.start(flow)
      [ [ "outline", outlined["outline"] ], [ "write@item1", "a" ], [ "write@item2", "b" ], [ "write@item3", "c" ], [ "after", "d" ] ].each { |key, value| run.record(key, value) }

      replayed = run.digest.next_step(run.recorded.transform_keys(&:to_s)).id

      assert_equal [ "finish", "finish" ], [ Run.find(run.id).next_step.id, replayed ]
    end

    test "a for_each step holds steps and offers a list,a concurrency, an item-failure rule and an item limit" do
      step_type = ForEach.step_type

      assert_equal [ true, { list: :string, concurrency: :integer, on_item_failure: :select, item_limit: :integer } ], [ step_type.holds_steps?, step_type.settings.fields ]
    end

    test "walks its held steps once for each item of the list, one item after another in list order" do
      reached = [ outlined, outlined.merge("write@item1" => "a"), outlined.merge("write@item1" => "a", "write@item2" => "b") ]

      assert_equal %w[write@item1 write@item2 write@item3], reached.map { |state| digest.next_step(state).id }
    end

    test "records each item's visit of a held step under its item number with its own value" do
      run = stored_run
      %w[short-copy long-copy plain-copy].each { |copy| run.record(run.next_step(run.recorded).id, copy) }

      assert_equal({ "write@item1": "short-copy", "write@item2": "long-copy", "write@item3": "plain-copy" }, run.reload.recorded.slice(:"write@item1", :"write@item2", :"write@item3"))
    end

    test "records a held step retried inside one item as a further visit of that item and leaves the next item's visits as they were" do
      retried = outlined.merge("write@item1" => { "result" => "retry" })
      reached = [ retried, retried.merge("write@item1@2" => { "result" => "passed" }) ]

      assert_equal %w[write@item1@2 write@item2], reached.map { |state| digest(retrying).next_step(state).id }
    end

    test "gives a held step's input naming the current item that item's value from the list" do
      writing = Node.new(id: "write@item2", type: "ask", config: { "inputs" => [ { "name" => "variant", "current_item" => true } ] })

      assert_equal({ "variant" => "long" }, Inputs.values_of(writing, outlined, run: Struct.new(:digest).new(digest)))
    end

    test "gives a held step's input naming an earlier held step that step's output for the same item" do
      reviewing = Node.new(id: "review@item2", type: "ask", config: { "inputs" => [ { "name" => "title", "step" => "write", "output" => "title" } ] })
      written = outlined.merge("write@item1" => { "title" => "Short" }, "write@item2" => { "title" => "Long" }, "write@item1@2" => { "title" => "Shorter" })

      assert_equal({ "title" => "Long" }, Inputs.values_of(reviewing, written))
    end

    test "ends an item whose held step ended failed and starts the next item" do
      assert_equal "write@item2", digest(failing).next_step(outlined.merge("write@item1" => { "result" => "failed" })).id
    end

    test "records its result, each item's reported values and how many items passed and failed once every item has ended" do
      ended = outlined.merge("write@item1" => { "result" => "passed" }, "write@item2" => { "result" => "failed" }, "write@item3" => { "result" => "passed" })

      assert_equal({ "result" => "failed", "passed" => 2, "failed" => 1,
                     "items" => [ { "write" => { "result" => "passed" } }, { "write" => { "result" => "failed" } }, { "write" => { "result" => "passed" } } ] },
                   advanced(retrying, ended)[:variants])
    end

    test "offers a later step's inputs its result, items, passed and failed outputs" do
      assert_equal %w[result items passed failed], digest.outputs_of("variants").map { |output| output["value"] }
    end

    test "gives a step after the box its items, passed and failed outputs as inputs" do
      ended = advanced(retrying, outlined.merge("write@item1" => { "result" => "passed" }, "write@item2" => { "result" => "failed" }, "write@item3" => { "result" => "passed" }))
      reading = Node.new(id: "after", type: "ask", config: { "inputs" => %w[items passed failed].map { |output| { "name" => output, "step" => "variants", "output" => output } } })

      assert_equal({ "items" => ended[:variants]["items"], "passed" => 2, "failed" => 1 }, Inputs.values_of(reading, ended.transform_keys(&:to_s), run: Struct.new(:digest).new(digest(retrying))))
    end

    test "records no items over an empty list and goes on to the step after the box" do
      ended = advanced(drawing, "outline" => { "variants" => [] })

      assert_equal [ [], "after" ], [ ended[:variants]["items"], digest.next_step(ended.transform_keys(&:to_s)).id ]
    end

    def concurrent(document = drawing, concurrency: 3)
      document.merge("nodes" => document["nodes"].map { |node| node["id"] == "variants" ? node.merge("concurrency" => concurrency) : node })
    end

    def five_outlined
      { "outline" => { "variants" => %w[a b c d e] } }
    end

    test "names the first held step of as many items as its concurrency allows as ready at once" do
      assert_equal %w[write@item1 write@item2 write@item3], digest(concurrent).ready_steps(five_outlined).map(&:id)
    end

    test "names the first held step of the next item as ready once one of the ready items ends" do
      assert_equal %w[write@item1 write@item3 write@item4], digest(concurrent).ready_steps(five_outlined.merge("write@item2" => "b")).map(&:id)
    end

    test "counts an item still running its held steps among the unfinished items its concurrency allows" do
      started = five_outlined.merge("write@item1" => { "result" => "retry" }, "write@item2" => { "result" => "retry" }, "write@item3" => { "result" => "retry" })

      assert_equal %w[write@item1@2 write@item2@2 write@item3@2], digest(concurrent(retrying)).ready_steps(started).map(&:id)
    end

    test "names one item's held step as ready at a time when no concurrency is set" do
      assert_equal [ "write@item1" ], digest.ready_steps(five_outlined).map(&:id)
    end

    test "runs an acting held step of a later ready item while an earlier ready item waits for its answer" do
      stamping = concurrent(drawing.merge("nodes" => drawing["nodes"].map { |node| node["id"] == "variants" ? node.merge("holds" => %w[write stamp]) : node } + [ { "id" => "stamp", "type" => "stamp" } ],
                                          "edges" => drawing["edges"].map { |edge| edge["from"] == "write" ? edge.merge("to" => "stamp") : edge } + [ { "from" => "stamp", "to" => "after" } ]), concurrency: 2)

      assert_equal "stamped stamp", advanced(stamping, five_outlined.merge("write@item2" => "b"))[:"stamp@item2"]
    end

    test "names only the run's next step as ready outside a for_each step" do
      run = stored_run.tap { |started| started.store_visits({}) }

      assert_equal [ "outline" ], run.ready_steps(run.recorded).map(&:id)
    end

    def stopping(concurrency: 1)
      retried = concurrent(retrying, concurrency: concurrency)
      retried.merge("nodes" => retried["nodes"].map { |node| node["id"] == "variants" ? node.merge("on_item_failure" => "stop") : node } + [ { "id" => "rescue", "type" => "ask" } ],
                    "edges" => retried["edges"] + [ { "from" => "write", "to" => "rescue", "on" => "failed" } ])
    end

    test "starts no item after an item has failed when its rule is stop" do
      assert_equal [ "variants" ], digest(stopping).ready_steps(outlined.merge("write@item1" => { "result" => "failed" })).map(&:id)
    end

    test "lets an item already running end after another item has failed when its rule is stop" do
      running = outlined.merge("write@item1" => { "result" => "failed" }, "write@item2" => { "result" => "retry" })

      assert_equal [ "write@item2@2" ], digest(stopping(concurrency: 2)).ready_steps(running).map(&:id)
    end

    test "leaves the box on the failed held step's failed connection once the running items have ended under the stop rule" do
      ended = advanced(stopping, outlined.merge("write@item1" => { "result" => "failed" }))

      assert_equal "rescue", digest(stopping).next_step(ended.transform_keys(&:to_s)).id
    end

    test "records a failed result holding only the items that ran when stopped by a failed item" do
      assert_equal({ "result" => "failed", "items" => [ { "write" => { "result" => "failed" } } ], "passed" => 0, "failed" => 1 },
                   advanced(stopping, outlined.merge("write@item1" => { "result" => "failed" }))[:variants])
    end

    test "ends only the failed item and starts the next one when its rule is continue" do
      continuing = stopping.merge("nodes" => stopping["nodes"].map { |node| node["id"] == "variants" ? node.merge("on_item_failure" => "continue") : node })

      assert_equal [ "write@item2" ], digest(continuing).ready_steps(outlined.merge("write@item1" => { "result" => "failed" })).map(&:id)
    end

    test "records a failed result naming the step and output when the earlier step recorded no value under the named output" do
      assert_equal({ "result" => "failed", "reason" => "The step outline recorded no value under variants.", "items" => [], "passed" => 0, "failed" => 0 },
                   advanced(drawing, "outline" => { "titles" => %w[a b] })[:variants])
    end

    test "records a failed result naming the value's kind when the named value is not a list" do
      reasons = [ "short", 3, { "title" => "short" } ].map { |value| advanced(drawing, "outline" => { "variants" => value })[:variants]["reason"] }

      assert_equal [ "The list outline.variants is text, not a list.", "The list outline.variants is a number, not a list.", "The list outline.variants is a hash, not a list." ], reasons
    end

    def rescuing
      drawing.merge("nodes" => drawing["nodes"] + [ { "id" => "rescue", "type" => "ask" } ], "edges" => drawing["edges"] + [ { "from" => "write", "to" => "rescue", "on" => "failed" } ])
    end

    test "leaves on the box's failed connection when its list is not a list" do
      ended = advanced(rescuing, "outline" => { "variants" => "short" })

      assert_equal "rescue", digest(rescuing).next_step(ended.transform_keys(&:to_s)).id
    end

    test "stops the run with no next step when a box whose list is not a list has no failed connection" do
      ended = advanced(drawing, "outline" => { "variants" => "short" })

      assert_nil digest.next_step(ended.transform_keys(&:to_s))
    end

    def limited(limit)
      drawing.merge("nodes" => drawing["nodes"].map { |node| node["id"] == "variants" ? node.merge("item_limit" => limit) : node })
    end

    test "records a failed result naming the limit and starts no item when the list is longer than the step's limit" do
      assert_equal({ "result" => "failed", "reason" => "The list outline.variants holds 3 items, more than the limit of 2.", "items" => [], "passed" => 0, "failed" => 0 },
                   advanced(limited(2), outlined)[:variants])
    end

    test "fails a list longer than 100 items when the step sets no item limit" do
      assert_equal "The list outline.variants holds 101 items, more than the limit of 100.", advanced(drawing, "outline" => { "variants" => (1..101).to_a })[:variants]["reason"]
    end

    test "records a failed result naming only the step when a list named by a step alone has no value" do
      listing_step = drawing.merge("nodes" => drawing["nodes"].map { |node| node["id"] == "variants" ? node.merge("list" => "listing") : node })

      assert_equal "The step listing recorded no value.", advanced(listing_step, outlined)[:variants]["reason"]
    end

    def looping
      drawing.merge("nodes" => drawing["nodes"] + [ { "id" => "review", "type" => "reported" } ],
                    "edges" => drawing["edges"].map { |edge| edge["from"] == "write" ? edge.merge("to" => "review") : edge } +
                               [ { "from" => "review", "to" => "after", "on" => "passed" }, { "from" => "review", "to" => "outline", "on" => "retry" } ])
    end

    def sent_back
      { "outline" => { "variants" => %w[a b] }, "write@item1" => "a", "write@item2" => "b",
        "variants" => { "result" => "passed", "items" => [ { "write" => "a" }, { "write" => "b" } ], "passed" => 2, "failed" => 0 },
        "review" => { "result" => "retry" }, "outline@2" => { "variants" => %w[x y z] } }
    end

    test "runs its held steps again for each item of the list as it stands when a run reaches it a second time" do
      reached = [ sent_back, sent_back.merge("write@item1@pass2" => "x"), sent_back.merge("write@item1@pass2" => "x", "write@item2@pass2" => "y") ]

      assert_equal %w[write@item1@pass2 write@item2@pass2 write@item3@pass2], reached.map { |state| digest(looping).next_step(state).id }
    end

    test "records a held step retried in the second pass as a further visit of that pass apart from the first pass's visits" do
      looped = looping.merge("nodes" => looping["nodes"].map { |node| node["id"] == "write" ? node.merge("type" => "reported") : node },
                             "edges" => looping["edges"].map { |edge| edge["from"] == "write" ? edge.merge("on" => "passed") : edge } + [ { "from" => "write", "to" => "write", "on" => "retry" } ])
      first_pass = sent_back.merge("write@item1" => { "result" => "retry" }, "write@item1@2" => { "result" => "passed" }, "write@item2" => { "result" => "passed" })

      assert_equal "write@item1@pass2@2", digest(looped).next_step(first_pass.merge("write@item1@pass2" => { "result" => "retry" })).id
    end

    def second_pass_written
      sent_back.merge("write@item1@pass2" => "x", "write@item2@pass2" => "y", "write@item3@pass2" => "z")
    end

    test "records the second pass's items under the for_each step's second visit" do
      assert_equal [ { "write" => "x" }, { "write" => "y" }, { "write" => "z" } ], advanced(looping, second_pass_written)[:"variants@2"]["items"]
    end

    test "keeps both passes' items readable after the run" do
      ended = advanced(looping, second_pass_written)

      assert_equal [ [ { "write" => "a" }, { "write" => "b" } ], [ { "write" => "x" }, { "write" => "y" }, { "write" => "z" } ] ], ended.values_at(:variants, :"variants@2").map { |result| result["items"] }
    end

    test "gives a step after the box the items, passed and failed outputs of the latest pass" do
      ended = advanced(looping, second_pass_written).transform_keys(&:to_s)
      reading = Node.new(id: "after", type: "ask", config: { "inputs" => %w[items passed failed].map { |output| { "name" => output, "step" => "variants", "output" => output } } })

      assert_equal({ "items" => [ { "write" => "x" }, { "write" => "y" }, { "write" => "z" } ], "passed" => 3, "failed" => 0 }, Inputs.values_of(reading, ended, run: Struct.new(:digest).new(digest(looping))))
    end

    test "gives a held step in the second pass the output an earlier held step recorded for the same item in that pass" do
      reviewing = Node.new(id: "review@item1@pass2", type: "ask", config: { "inputs" => [ { "name" => "title", "step" => "write", "output" => "title" } ] })
      written = outlined.merge("write@item1" => { "title" => "First" }, "write@item1@pass2" => { "title" => "Second" })

      assert_equal({ "title" => "Second" }, Inputs.values_of(reviewing, written))
    end

    test "goes on past a second visit already recorded by an earlier release without running its items again" do
      stored = sent_back.merge("variants@2" => sent_back["variants"])

      assert_equal "review@2", digest(looping).next_step(stored).id
    end

    test "refuses a run that keeps nothing at a held step as it refuses one at the for_each step" do
      assert_equal "Steps can only be run for each item in a flow that saves its runs.", Runner.new(drawing, registry: registry).unsaved_refusal(outlined)
    end
  end
end
