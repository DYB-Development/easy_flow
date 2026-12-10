require "application_system_test_case"

module EasyFlow
  class StepOfATypeSettingTest < ApplicationSystemTestCase
    def flow
      @flow ||= Definition.create!(host: "dummy", slug: "step-of-a-type").tap do |built|
        built.record_definition(flowing(
          "slug" => "step-of-a-type", "entry" => "sign_off",
          "nodes" => [ { "id" => "sign_off", "type" => "sign_off" },
                       { "id" => "demo", "type" => "question", "question" => "Demo", "answers" => [ { "value" => "done" } ] } ],
          "edges" => [ { "from" => "sign_off", "to" => "demo" } ]
        ))
      end
    end

    test "an author picks a later step by name and the step keeps its id" do
      canvas_for(flow)
      step_card("sign_off").click

      find("[data-inspector] select").select("Demo")
      find("[data-open-panel]").click
      assert_selector "[data-builder-panel] [data-change]"

      assert_equal "demo", flow.reload.document["nodes"].find { |node| node["id"] == "sign_off" }["demo"]
    end
  end
end
