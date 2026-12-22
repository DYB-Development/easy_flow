require "test_helper"

module EasyFlow
  class RunLastVisitReadCountTest < ActiveSupport::TestCase
    def looping_key(index)
      step = %w[a b][index % 2]
      pass = index / 2 + 1
      pass == 1 ? step : "#{step}@#{pass}"
    end

    def looping_run(visits)
      flow = Definition.create!(host: "dummy", slug: "last-reads-#{visits}", persists: :each_step).tap do |made|
        made.publish_version(made.definition_versions.create!(number: 1, definition: flowing({ "slug" => "last-reads-#{visits}", "entry" => "a",
          "nodes" => %w[a b].map { |id| { "id" => id, "type" => "question", "text" => id, "options" => [ "x" ] } },
          "edges" => [ { "from" => "a", "to" => "b" }, { "from" => "b", "to" => "a" } ] })))
      end
      Run.start(flow).tap { |run| run.store_visits((0...visits).to_h { |index| [ looping_key(index), { "value" => "x" } ] }) }
    end

    def reads_asking_for_last_visit_after(visits)
      run = Run.find(looping_run(visits).id)
      reads = []
      subscriber = ActiveSupport::Notifications.subscribe("sql.active_record") do |*, payload|
        reads << payload[:sql] if payload[:sql].match?(/\A\s*SELECT/i)
      end
      run.last_visit
      reads.size
    ensure
      ActiveSupport::Notifications.unsubscribe(subscriber)
    end

    test "asking a run with 100 recorded visits for its last recorded visit makes the same number of reads as with 5" do
      assert_equal reads_asking_for_last_visit_after(5), reads_asking_for_last_visit_after(100)
    end
  end
end
