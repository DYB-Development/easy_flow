require "test_helper"

module EasyFlow
  class RunStoredVisitsReadCountTest < ActiveSupport::TestCase
    def looping_key(index)
      step = %w[a b][index % 2]
      pass = index / 2 + 1
      pass == 1 ? step : "#{step}@#{pass}"
    end

    def stored_run(visits)
      flow = Definition.create!(host: "dummy", slug: "whole-record-reads", persists: :each_step).tap do |made|
        made.publish_version(made.definition_versions.create!(number: 1, definition: flowing({ "slug" => "whole-record-reads", "entry" => "a",
          "nodes" => %w[a b].map { |id| { "id" => id, "type" => "question", "text" => id, "options" => [ "x" ] } },
          "edges" => [ { "from" => "a", "to" => "b" }, { "from" => "b", "to" => "a" } ] })))
      end
      Run.start(flow).tap { |run| run.store_visits((0...visits).to_h { |index| [ looping_key(index), { "value" => "x" } ] }) }
    end

    test "reading the whole record of visits of a stored run with 1,000 recorded visits makes exactly one database query" do
      run = Run.find(stored_run(1000).id)
      queries = []
      subscriber = ActiveSupport::Notifications.subscribe("sql.active_record") do |*, payload|
        queries << payload[:sql] unless payload[:name] == "SCHEMA"
      end
      visits = run.stored_visits
      ActiveSupport::Notifications.unsubscribe(subscriber)

      assert_equal 1000, visits.size
      assert_equal 1, queries.size, queries.join("\n")
    end
  end
end
