require "test_helper"

module EasyFlow
  class RunLastVisitTest < ActiveSupport::TestCase
    test "asking an empty run for its last recorded visit returns nothing" do
      flow = Definition.create!(host: "dummy", slug: "empty-last-visit")
      flow.publish_version(flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "empty-last-visit", "entry" => "s1",
        "nodes" => [ { "id" => "s1", "type" => "question", "text" => "s1", "options" => [ "x" ] } ],
        "edges" => [] })))
      run = Run.find(Run.start(flow).id)

      assert_nil run.last_visit
    end
  end
end
