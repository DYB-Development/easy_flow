require "test_helper"

module EasyFlow
  class RunStoredVisitsSecondReadTest < ActiveSupport::TestCase
    def stored_run
      flow = Definition.create!(host: "dummy", slug: "whole-record-second-read", persists: :each_step).tap do |made|
        made.publish_version(made.definition_versions.create!(number: 1, definition: flowing({ "slug" => "whole-record-second-read", "entry" => "a",
          "nodes" => %w[a b].map { |id| { "id" => id, "type" => "question", "text" => id, "options" => [ "x" ] } },
          "edges" => [ { "from" => "a", "to" => "b" } ] })))
      end
      Run.start(flow).tap { |run| run.store_visits("a" => { "value" => "x" }, "b" => { "value" => "x" }) }
    end

    test "reading the whole record of visits a second time on the same run object makes no database query" do
      run = Run.find(stored_run.id)
      run.stored_visits
      queries = []
      subscriber = ActiveSupport::Notifications.subscribe("sql.active_record") do |*, payload|
        queries << payload[:sql] unless payload[:name] == "SCHEMA"
      end
      visits = run.stored_visits
      ActiveSupport::Notifications.unsubscribe(subscriber)

      assert_equal 2, visits.size
      assert_empty queries, queries.join("\n")
    end
  end
end
