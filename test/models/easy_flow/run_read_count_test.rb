require "test_helper"

module EasyFlow
  class RunReadCountTest < ActiveSupport::TestCase
    def stored_flow
      Definition.create!(host: "dummy", slug: "read-count", persists: :each_step).tap do |flow|
        flow.publish_version(flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "read-count", "entry" => "s1",
          "nodes" => %w[s1 s2].map { |id| { "id" => id, "type" => "question", "text" => id, "options" => [ "x" ] } } + [ { "id" => "done", "type" => "terminal", "output" => "answered" } ],
          "edges" => [ { "from" => "s1", "to" => "s2" }, { "from" => "s2", "to" => "done" } ] })))
      end
    end

    def reads_during
      reads = []
      subscriber = ActiveSupport::Notifications.subscribe("sql.active_record") do |*, payload|
        reads << payload[:sql] if payload[:sql].match?(/\A\s*SELECT/i)
      end
      yield
      reads.size
    ensure
      ActiveSupport::Notifications.unsubscribe(subscriber)
    end

    test "recording a visit and asking for the next step on a stored run with no recorded visits makes a fixed number of reads" do
      run = Run.find(Run.start(stored_flow).id)

      reads = reads_during do
        run.record("s1", { "answer" => "x" })
        run.next_step
      end

      assert_operator reads, :<=, 6
    end

    def looping_key(index)
      step = %w[a b][index % 2]
      pass = index / 2 + 1
      pass == 1 ? step : "#{step}@#{pass}"
    end

    def looping_run(visits)
      flow = Definition.create!(host: "dummy", slug: "read-count-loop-#{visits}", persists: :each_step).tap do |made|
        made.publish_version(made.definition_versions.create!(number: 1, definition: flowing({ "slug" => "read-count-loop-#{visits}", "entry" => "a",
          "nodes" => %w[a b].map { |id| { "id" => id, "type" => "question", "text" => id, "options" => [ "x" ] } },
          "edges" => [ { "from" => "a", "to" => "b" }, { "from" => "b", "to" => "a" } ] })))
      end
      Run.start(flow).tap { |run| run.store_visits((0...visits).to_h { |index| [ looping_key(index), { "value" => "x" } ] }) }
    end

    def reads_recording_after(visits)
      run = Run.find(looping_run(visits).id)
      reads_during do
        run.record(looping_key(visits), "x")
        run.next_step
      end
    end

    test "recording a visit and asking for the next step makes the same number of reads on a stored run with 100 recorded visits as with 5" do
      assert_equal reads_recording_after(5), reads_recording_after(100)
    end

    test "recording a visit and asking for the next step on a stored run with 100 recorded visits gives the step that follows the recorded visit" do
      run = Run.find(looping_run(100).id)

      run.record(looping_key(100), "x")

      assert_equal looping_key(101), run.next_step.id
    end

    def seconds_recording_after(visits, tries: 5)
      flow = looping_run(visits).flow
      ids = Array.new(tries) { Run.start(flow).tap { |made| made.store_visits((0...visits).to_h { |index| [ looping_key(index), { "value" => "x" } ] }) }.id }
      ids.map do |id|
        run = Run.find(id)
        started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        run.record(looping_key(visits), "x")
        run.next_step
        Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
      end.min
    end

    test "recording a visit and asking for the next step on a stored run with 100 recorded visits takes no more than twice as long as on a run with 5" do
      with_five = seconds_recording_after(5)
      with_hundred = seconds_recording_after(100)

      assert_operator with_hundred, :<=, with_five * 2
    end

    test "checking whether each visit of a stored run is recorded uses one read of the run's stored keys" do
      run = Run.find(Run.start(stored_flow).id)
      run.record("s1", { "answer" => "x" })
      run.record("s2", { "answer" => "x" })
      run.record("done", { "answer" => "x" })
      run = Run.find(run.id)
      steps = StoredSteps.new(run, run.step_summary)
      keys = run.step_records.order(:position).pluck(:key)

      reads = reads_during { keys.each { |key| steps.state.key?(key) } }

      assert_operator reads, :<=, 1
    end

    test "a visit of a stored run that was never recorded is not reported as recorded once the stored keys have been read" do
      run = Run.find(Run.start(stored_flow).id)
      run.store_visits({ "s1" => { "value" => "x" }, "s1@3" => { "value" => "x" } })
      run = Run.find(run.id)
      steps = StoredSteps.new(run, run.step_summary)

      assert steps.state.key?("s1")
      assert_not steps.state.key?("s1@2")
    end

    test "a visit recorded on a stored run after its stored keys were read is reported as recorded" do
      run = Run.find(Run.start(stored_flow).id)
      run.record("s1", { "answer" => "x" })
      assert run.recorded_key?("s1")

      run.record("s2", { "answer" => "x" })
      run.record("done", { "answer" => "x" })

      assert run.recorded_key?("s2")
    end

    test "asking a stored run for the value at a visit key that is recorded returns that visit's value" do
      run = Run.find(looping_run(5).id)

      assert_equal "x", run.value_at(looping_key(3))
    end

    def reads_asking_for_value_after(visits)
      run = Run.find(looping_run(visits).id)
      reads_during { run.value_at(looping_key(3)) }
    end

    test "asking a stored run with 100 recorded visits for the value at a visit key makes the same number of reads as with 5" do
      assert_equal reads_asking_for_value_after(5), reads_asking_for_value_after(100)
    end

    test "asking a stored run for the value at a visit key that is not recorded returns nothing" do
      run = Run.find(looping_run(5).id)

      assert_nil run.value_at(looping_key(50))
    end

    test "asking a stored run for a step's latest visit returns its only visit's key and value" do
      run = Run.find(Run.start(stored_flow).id)
      run.store_visits({ "s1" => { "value" => { "answer" => "x" } } })
      run = Run.find(run.id)

      assert_equal [ "s1", { "answer" => "x" } ], run.latest_visit("s1")
    end

    test "asking a stored run for the latest visit of a step does not return another step's visit that was recorded later" do
      run = Run.find(looping_run(5).id)

      assert_equal [ "b@2", "x" ], run.latest_visit("b")
    end

    test "asking a stored run with 100 recorded visits for its visit keys returns every key in recorded order" do
      run = Run.find(looping_run(100).id)

      assert_equal (0...100).map { |index| looping_key(index) }, run.visit_keys
    end

    test "asking a stored run with 100 recorded visits for its visit keys loads no visit's outputs" do
      run = Run.find(looping_run(100).id)

      outputs_reads = []
      subscriber = ActiveSupport::Notifications.subscribe("sql.active_record") do |*, payload|
        sql = payload[:sql]
        outputs_reads << sql if sql.match?(/\A\s*SELECT/i) && sql.include?("easy_flow_step_records") && sql.match?(/outputs|\*/)
      end
      run.visit_keys

      assert_empty outputs_reads
    ensure
      ActiveSupport::Notifications.unsubscribe(subscriber) if subscriber
    end

    class Pantry
      def reads
        %w[stock]
      end

      def carry_out(_name, _values)
        { "title" => "Boots" }
      end
    end

    test "a stored run's step that names one earlier step's output reads no stored values of a step it does not name" do
      EasyFlow.data_source = Pantry.new
      flow = Definition.create!(host: "dummy", slug: "read-count-named", persists: :each_step)
      flow.publish_version(flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "read-count-named", "entry" => "pick",
        "nodes" => [ { "id" => "pick", "type" => "question", "text" => "Which?", "options" => [ "good" ] },
                     { "id" => "other", "type" => "question", "text" => "Other?", "options" => [ "x" ] },
                     { "id" => "lookup", "type" => "read_data", "data" => "stock", "inputs" => [ { "name" => "sku", "step" => "pick", "output" => "answer" } ] } ],
        "edges" => [ { "from" => "pick", "to" => "other" }, { "from" => "other", "to" => "lookup" } ] })))
      run = Run.start(flow)
      run.record("pick", "good")
      run.record("other", "x")
      run = Run.find(run.id)

      unnamed_reads = []
      subscriber = ActiveSupport::Notifications.subscribe("sql.active_record") do |*, payload|
        next unless payload[:sql].match?(/\A\s*SELECT/i) && payload[:sql].include?("easy_flow_step_records")

        unnamed_reads << payload[:sql] if Array(payload[:type_casted_binds]).flatten.include?("other") && payload[:sql].match?(/outputs/)
      end
      run.advance

      assert_empty unnamed_reads
    ensure
      ActiveSupport::Notifications.unsubscribe(subscriber) if subscriber
      EasyFlow.data_source = nil
    end
  end
end
