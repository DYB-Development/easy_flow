require "test_helper"
require "benchmark"

module EasyFlow
  class RunStoredVisitsReadTimeTest < ActiveSupport::TestCase
    def looping_key(index)
      step = %w[a b][index % 2]
      pass = index / 2 + 1
      pass == 1 ? step : "#{step}@#{pass}"
    end

    def visits_of(count)
      (0...count).to_h { |index| [ looping_key(index), { "value" => "x", "completed_at" => "2026-12-22T10:00:00Z" } ] }
    end

    def started_run(slug)
      flow = Definition.create!(host: "dummy", slug: slug, persists: :each_step).tap do |made|
        made.publish_version(made.definition_versions.create!(number: 1, definition: flowing({ "slug" => slug, "entry" => "a",
          "nodes" => %w[a b].map { |id| { "id" => id, "type" => "question", "text" => id, "options" => [ "x" ] } },
          "edges" => [ { "from" => "a", "to" => "b" }, { "from" => "b", "to" => "a" } ] })))
      end
      Run.start(flow)
    end

    def fastest_read(run_id)
      Array.new(15) { Benchmark.realtime { Run.find(run_id).stored_visits } }.min
    end

    test "reading the whole record of visits of a stored run with 1,000 recorded visits takes no more than twice as long as reading the same 1,000 visits from a single stored column of a run" do
      stored = started_run("whole-record-stored").tap { |run| run.store_visits(visits_of(1000)) }
      column = started_run("whole-record-column").tap { |run| run.update_columns(steps_kept: false, recorded: visits_of(1000)) }
      assert_equal 1000, Run.find(stored.id).stored_visits.size
      assert_equal 1000, Run.find(column.id).stored_visits.size

      assert_operator fastest_read(stored.id), :<=, 2 * fastest_read(column.id)
    end
  end
end
