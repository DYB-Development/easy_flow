require "test_helper"

module EasyFlow
  class RunLatestVisitOfOlderRunTest < ActiveSupport::TestCase
    test "asking a run that holds its visits in one column for the latest visit of a step visited 3 times returns the third visit, not the first or second" do
      flow = Definition.create!(host: "dummy", slug: "older-run")
      flow.publish_version(flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "older-run", "entry" => "s1",
        "nodes" => [ { "id" => "s1", "type" => "question", "text" => "s1", "options" => [ "x" ] } ],
        "edges" => [ { "from" => "s1", "to" => "s1" } ] })))
      run = Run.start(flow)
      run.update_columns(steps_kept: false, step_summary: {}, recorded: {
        "s1" => { "value" => { "answer" => "first" } },
        "s1@2" => { "value" => { "answer" => "second" } },
        "s1@3" => { "value" => { "answer" => "third" } }
      })
      run = Run.find(run.id)

      assert_equal [ "s1@3", { "answer" => "third" } ], run.latest_visit("s1")
    end
  end
end
