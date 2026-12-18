module EasyFlow
  class StepRecord < ApplicationRecord
    self.table_name = "easy_flow_step_records"

    belongs_to :run, class_name: "EasyFlow::Run"

    def input_values
      inputs.map do |pointer|
        visit, output, item = pointer.values_at("visit", "output", "item")
        value = CompletedAt.value_of({ visit => run.step_records.find_by!(key: visit).outputs }, {}, visit, output)
        item ? value[item - 1] : value
      end
    end
  end
end
