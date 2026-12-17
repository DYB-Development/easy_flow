module EasyFlow
  class StepRecord < ApplicationRecord
    self.table_name = "easy_flow_step_records"

    belongs_to :run, class_name: "EasyFlow::Run"
  end
end
