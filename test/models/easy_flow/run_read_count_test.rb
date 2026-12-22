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
  end
end
