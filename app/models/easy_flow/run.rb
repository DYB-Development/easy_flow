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
      runs = runs_of(visits[step_id.to_s]) + (finished?(value) ? 1 : 0)
      visit["run_count"] = runs if runs > 1
      update!(recorded: visits.merge(step_id.to_s => visit))
    end

    def move_to(version)
      update!(definition_version: version)
      @digest = nil
    end

    def recorded
      visits.to_h { |step_id, visit| [ step_id.to_sym, visit["value"] ] }
    end

    def run_count(step_id)
      visits.sum { |visit_id, visit| visit_id.split("@").first == step_id.to_s ? runs_of(visit) : 0 }
    end

    def inspect
      step_ids = visits.keys.map { |visit_id| visit_id.split("@").first }.uniq
      run_counts = step_ids.index_with { |step_id| run_count(step_id) }
      "#{super.delete_suffix(">")}, run_counts: #{run_counts.inspect}>"
    end

    def completed_at
      visits.select { |_step_id, visit| visit["completed_at"] }.to_h { |step_id, visit| [ step_id.to_sym, Time.zone.parse(visit["completed_at"]) ] }
    end

    def advance
      Runner.new(pinned_definition, host: EasyFlow.host_named(flow.host)).run(Progress::Kept.new(self))
    end

    def pinned_definition
      definition_version.definition.to_h
    end

    def next_step(state)
      values = state.transform_keys(&:to_s)
      times = completed_at.transform_keys(&:to_s)
      return if state == recorded && digest.loops_after_last?(values, times, method(:run_count), method(:stored_runs))

      (state == recorded && digest.step_after_last(values, times, method(:run_count), method(:stored_runs))) || digest.next_step(values, times)
    end

    def ready_steps(state = recorded)
      digest.ready_steps(state.transform_keys(&:to_s), completed_at.transform_keys(&:to_s))
    end

    def ended_at_end?
      digest.ended_at_end?(recorded.transform_keys(&:to_s), completed_at.transform_keys(&:to_s), method(:stored_runs))
    end

    def stopped_on_loop
      digest.stopped_on_loop(recorded.transform_keys(&:to_s), completed_at.transform_keys(&:to_s), method(:stored_runs))
    end

    def output
      digest.output(recorded.transform_keys(&:to_s), completed_at.transform_keys(&:to_s), method(:stored_runs))
    end

    def end_mark
      digest.end_mark(recorded.transform_keys(&:to_s), completed_at.transform_keys(&:to_s), method(:stored_runs))
    end

    def held_until
      stopped_at = next_step(recorded) or return
      node = digest.step(stopped_at.id)
      EasyFlow.registry.fetch(stopped_at.type).held_until(node, recorded.transform_keys(&:to_s), CompletedAt.latest(completed_at))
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
      update!(recorded: visits.except(last.to_s)) if last
    end

    def pinned_steps
      Array(definition_version.definition.to_h["nodes"]).index_by { |node| node["id"] }
    end

    private

    def stored_runs(step_id)
      of_step = visits.select { |visit_id, _visit| visit_id.split("@").first == step_id.to_s }.values
      of_step.sum { |visit| visit["run_count"] || 1 } if of_step.any? { |visit| visit["run_count"] }
    end

    def runs_of(visit)
      return 0 unless visit

      visit["run_count"] || (finished?(visit["value"]) ? 1 : 0)
    end

    def finished?(value)
      value.is_a?(Hash) && %w[passed failed].include?(value["result"])
    end

    def visits
      read_attribute(:recorded).to_h
    end

    def started_on_a_published_version
      errors.add(:definition_version, "must be a published version of the flow") unless definition_version&.flow_id == flow_id && (definition_version.live? || definition_version.superseded?)
    end
  end
end
