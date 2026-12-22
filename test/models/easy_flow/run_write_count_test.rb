require "test_helper"

module EasyFlow
  class RunWriteCountTest < ActiveSupport::TestCase
    def looping_key(index)
      step = %w[a b][index % 2]
      pass = index / 2 + 1
      pass == 1 ? step : "#{step}@#{pass}"
    end

    def looping_run(visits)
      flow = Definition.create!(host: "dummy", slug: "write-count-loop-#{visits}", persists: :each_step).tap do |made|
        made.publish_version(made.definition_versions.create!(number: 1, definition: flowing({ "slug" => "write-count-loop-#{visits}", "entry" => "a",
          "nodes" => %w[a b].map { |id| { "id" => id, "type" => "question", "text" => id, "options" => [ "x" ] } },
          "edges" => [ { "from" => "a", "to" => "b" }, { "from" => "b", "to" => "a" } ] })))
      end
      Run.start(flow).tap { |run| run.store_visits((0...visits).to_h { |index| [ looping_key(index), { "value" => "x" } ] }) }
    end

    def writes_recording_after(visits)
      run = Run.find(looping_run(visits).id)
      writes = []
      subscriber = ActiveSupport::Notifications.subscribe("sql.active_record") do |*, payload|
        writes << payload[:sql] if payload[:sql].match?(/\A\s*(INSERT|UPDATE|DELETE)/i)
      end
      run.record(looping_key(visits), "x")
      writes.size
    ensure
      ActiveSupport::Notifications.unsubscribe(subscriber) if subscriber
    end

    test "recording a visit on a stored run with 100 recorded visits makes the same number of writes as on a stored run with 5" do
      assert_equal writes_recording_after(5), writes_recording_after(100)
    end
  end
end
