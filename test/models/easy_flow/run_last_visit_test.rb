require "test_helper"

module EasyFlow
  class RunLastVisitTest < ActiveSupport::TestCase
    test "asking a run for its last recorded visit returns the last visit's key and value" do
      flow = Definition.create!(host: "dummy", slug: "last-visit")
      flow.publish_version(flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "last-visit", "entry" => "s1",
        "nodes" => [ { "id" => "s1", "type" => "question", "text" => "s1", "options" => [ "x" ] },
                     { "id" => "s2", "type" => "question", "text" => "s2", "options" => [ "x" ] } ],
        "edges" => [ { "from" => "s1", "to" => "s2" } ] })))
      run = Run.start(flow)
      run.store_visits({
        "s1" => { "value" => { "answer" => "first" } },
        "s2" => { "value" => { "answer" => "second" } }
      })
      run = Run.find(run.id)

      assert_equal [ "s2", { "answer" => "second" } ], run.last_visit
    end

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
