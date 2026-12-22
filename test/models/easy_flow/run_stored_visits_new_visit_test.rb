require "test_helper"

module EasyFlow
  class RunStoredVisitsNewVisitTest < ActiveSupport::TestCase
    def stored_run
      flow = Definition.create!(host: "dummy", slug: "whole-record-new-visit", persists: :each_step).tap do |made|
        made.publish_version(made.definition_versions.create!(number: 1, definition: flowing({ "slug" => "whole-record-new-visit", "entry" => "a",
          "nodes" => %w[a b].map { |id| { "id" => id, "type" => "question", "text" => id, "options" => [ "x" ] } },
          "edges" => [ { "from" => "a", "to" => "b" } ] })))
      end
      Run.start(flow).tap { |run| run.store_visits("a" => { "value" => "x" }) }
    end

    test "reading the whole record of visits again after a new visit is recorded on the same run object includes the new visit" do
      run = Run.find(stored_run.id)
      assert_equal %w[a], run.stored_visits.keys

      run.record("b", "x")

      assert_equal %w[a b], run.stored_visits.keys
      assert_equal "x", run.stored_visits.dig("b", "value")
    end
  end
end
