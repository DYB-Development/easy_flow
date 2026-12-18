class MoveEasyFlowRunsIntoStepRecords < ActiveRecord::Migration[8.1]
  def up
    EasyFlow::Run.reset_column_information
    EasyFlow::Run.where(steps_kept: false).find_each do |run|
      run.store_visits(run.stored_visits)
    end
  end
end
