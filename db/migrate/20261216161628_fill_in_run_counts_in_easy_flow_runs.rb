class FillInRunCountsInEasyFlowRuns < ActiveRecord::Migration[8.1]
  class Run < ActiveRecord::Base
    self.table_name = "easy_flow_runs"
  end

  def up
    Run.find_each do |run|
      run.update_columns(recorded: run.recorded.to_h.transform_values { |visit| { "run_count" => 1 }.merge(visit) })
    end
  end
end
