module EasyFlow
  class StepRecord < ApplicationRecord
    self.table_name = "easy_flow_step_records"

    belongs_to :run, class_name: "EasyFlow::Run"

    def input_values
      inputs.map do |pointer|
        visit, output = pointer.values_at("visit", "output")
        CompletedAt.value_of({ visit => run.step_records.find_by!(key: visit).outputs }, {}, visit, output)
      end
    end
  end
end
