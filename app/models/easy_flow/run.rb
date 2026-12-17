module EasyFlow
  class Run < ApplicationRecord
    self.table_name = "easy_flow_runs"

    has_public_code

    belongs_to :flow, class_name: "EasyFlow::Definition"
    belongs_to :definition_version, class_name: "EasyFlow::Version"
    belongs_to :owner, polymorphic: true, optional: true
    belongs_to :parent_run, class_name: "EasyFlow::Run", optional: true
    has_many :inner_runs, class_name: "EasyFlow::Run", foreign_key: :parent_run_id, inverse_of: :parent_run, dependent: :nullify

    validate :started_on_a_published_version, on: :create

    def self.start(flow, version: flow.live_version)
      create!(flow: flow, definition_version: version)
    end

    def record(step_id, value)
      visit = { "value" => value, "completed_at" => Time.current.utc.iso8601 }
      runs = Visits.runs_of(stored_visits[step_id.to_s]) + (Visits.finished?(value) ? 1 : 0)
      visit["run_count"] = runs if runs > 1
      visit["ahead"] = true unless stored_visits.key?(step_id.to_s) || awaited?(step_id)
      update!(recorded: stored_visits.merge(step_id.to_s => visit))
    end

    def stored_visits
      read_attribute(:recorded).to_h
    end

    def store_visits(stored)
      update!(recorded: stored)
    end

    def move_to(version)
      update!(definition_version: version)
      @digest = nil
      update!(recorded: stored_visits.transform_values { |visit| visit.merge("ahead" => true) }) unless walked(recorded).keys == stored_visits.keys
    end

    def recorded
      visit_summary.recorded.dup
    end

    def run_count(step_id)
      visit_summary.run_count(step_id)
    end

    def inspect
      step_ids = stored_visits.keys.map { |visit_id| visit_id.split("@").first }.uniq
      run_counts = step_ids.index_with { |step_id| run_count(step_id) }
      "#{super.delete_suffix(">")}, run_counts: #{run_counts.inspect}>"
    end

    def latest_completed_at
      visit_summary.latest_completed_at
    end

    def completed_at
      stored_visits.select { |_step_id, visit| visit["completed_at"] }.to_h { |step_id, visit| [ step_id.to_sym, Time.zone.parse(visit["completed_at"]) ] }
    end

    def advance
      Runner.new(pinned_definition, host: EasyFlow.host_named(flow.host)).run(Progress::Kept.new(self))
    end

    def pinned_definition
      definition_version.definition.to_h
    end

    def next_step(state)
      return replayed_next_step(state) unless state == visit_summary.recorded && !recorded_ahead?
      return if digest.loops_after_last?(visit_summary)

      digest.step_after_last(visit_summary) || (replayed_next_step(state) unless digest.ends_after_last?(visit_summary))
    end

    def ready_steps(state = recorded)
      return digest.ready_steps(state.transform_keys(&:to_s), completed_at.transform_keys(&:to_s)) if digest.repeats_held_steps?

      [ next_step(state) ].compact
    end

    def ended_at_end?
      return false if waiting_after_last

      digest.ended_at_end?(recorded.transform_keys(&:to_s), completed_at.transform_keys(&:to_s), fast_visits)
    end

    def stopped_on_loop
      return if waiting_after_last || (fast_visits && digest.reaches_its_end_after_last?(fast_visits))

      digest.stopped_on_loop(recorded.transform_keys(&:to_s), completed_at.transform_keys(&:to_s), fast_visits)
    end

    def output
      digest.output(recorded.transform_keys(&:to_s), completed_at.transform_keys(&:to_s), fast_visits)
    end

    def end_mark
      digest.end_mark(recorded.transform_keys(&:to_s), completed_at.transform_keys(&:to_s), fast_visits)
    end

    def held_until
      stopped_at = next_step(recorded) or return
      node = digest.step(stopped_at.id)
      EasyFlow.registry.fetch(stopped_at.type).held_until(node, recorded.transform_keys(&:to_s), latest_completed_at)
    end

    def waiting_on
      stopped_at = next_step(recorded)
      inner_runs.find_by(parent_step: stopped_at.id) if stopped_at
    end

    def walked(state)
      digest.state_on_path(state.transform_keys(&:to_s), completed_at.transform_keys(&:to_s))
    end

    def digest
      @digest ||= Digest.new(Document.new(pinned_definition))
    end

    def discard_last
      last = walked(recorded).keys.map(&:to_sym).last
      update!(recorded: stored_visits.except(last.to_s)) if last
    end

    def pinned_steps
      Array(definition_version.definition.to_h["nodes"]).index_by { |node| node["id"] }
    end

    private

    def visit_summary
      stored = stored_visits
      @visit_summary = Visits.new(stored) unless @visit_summary&.of?(stored)
      @visit_summary
    end

    def recorded_ahead?
      stored_visits.each_value.any? { |visit| visit["ahead"] }
    end

    def awaited?(step_id)
      ready_steps.any? { |node| digest.step(node.id) == digest.step(step_id) }
    end

    def fast_visits
      visit_summary unless recorded_ahead?
    end

    def waiting_after_last
      fast_visits && digest.step_after_last(fast_visits)
    end

    def replayed_next_step(state)
      digest.next_step(state.transform_keys(&:to_s), completed_at.transform_keys(&:to_s))
    end


    def started_on_a_published_version
      errors.add(:definition_version, "must be a published version of the flow") unless definition_version&.flow_id == flow_id && (definition_version.live? || definition_version.superseded?)
    end
  end
end
