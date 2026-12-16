class MarkStepsRecordedAheadInEasyFlowRuns < ActiveRecord::Migration[8.1]
  def up
    EasyFlow::Run.includes(:definition_version).find_each do |run|
      stored = run.read_attribute(:recorded).to_h
      next if run.definition_version.nil? || run.walked(run.recorded).keys == stored.keys

      run.update_columns(recorded: stored.transform_values { |visit| visit.merge("ahead" => true) })
    end
  end
end
