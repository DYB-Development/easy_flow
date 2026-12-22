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
  end
end
