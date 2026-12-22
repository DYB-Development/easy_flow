require "test_helper"

module EasyFlow
  class RunVisitKeysTest < ActiveSupport::TestCase
    test "asking an empty run for its visit keys returns an empty list" do
      flow = Definition.create!(host: "dummy", slug: "empty-visit-keys")
      flow.publish_version(flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "empty-visit-keys", "entry" => "s1",
        "nodes" => [ { "id" => "s1", "type" => "question", "text" => "s1", "options" => [ "x" ] } ],
        "edges" => [] })))
      run = Run.find(Run.start(flow).id)

      assert_equal [], run.visit_keys
    end
  end
end
