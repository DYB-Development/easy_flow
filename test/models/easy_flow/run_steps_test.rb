require "test_helper"

module EasyFlow
  class RunStepsTest < ActiveSupport::TestCase
    STEPS = %w[s1 s2 s3 s4 s5 s6].freeze

    def five_step_flow
      Definition.create!(host: "dummy", slug: "five-steps").tap do |flow|
        flow.publish_version(flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "five-steps", "entry" => "s1",
          "nodes" => STEPS.map { |id| { "id" => id, "type" => "question", "text" => id, "options" => [ "x" ] } } + [ { "id" => "done", "type" => "terminal", "output" => "answered" } ],
          "edges" => STEPS.each_cons(2).map { |from, to| { "from" => from, "to" => to } } + [ { "from" => "s6", "to" => "done" } ] })))
      end
    end

    def five_step_run
      Run.start(five_step_flow).tap do |run|
        STEPS.first(5).each_with_index { |id, index| run.record(id, { "answer" => "answer #{index + 1}" }) }
      end
    end

    test "a run with 5 recorded steps reads back the same 5 steps as its whole recorded history" do
      assert_equal %i[s1 s2 s3 s4 s5], Run.find(five_step_run.id).recorded.keys
    end

    test "a run with 5 recorded steps reads back the same values as its whole recorded history" do
      assert_equal (1..5).map { |number| { "answer" => "answer #{number}" } }, Run.find(five_step_run.id).recorded.values
    end

    test "a run given whole visits to store reads them back as its recorded steps" do
      run = Run.start(five_step_flow)

      run.store_visits("s1" => { "value" => "x", "completed_at" => "2026-12-01T09:30:00Z" }, "s2" => { "value" => "y" })

      assert_equal({ s1: "x", s2: "y" }, Run.find(run.id).recorded)
    end
  end
end
