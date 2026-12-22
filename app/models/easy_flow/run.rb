module EasyFlow
  class Run < ApplicationRecord
    self.table_name = "easy_flow_runs"

    WAITING = { ended_at_end: false, loop_stopped_at: nil, ending_output: nil, ending_mark: nil }.freeze

    has_public_code

    belongs_to :flow, class_name: "EasyFlow::Definition"
    belongs_to :definition_version, class_name: "EasyFlow::Version"
    belongs_to :owner, polymorphic: true, optional: true
    belongs_to :parent_run, class_name: "EasyFlow::Run", optional: true
    has_many :inner_runs, class_name: "EasyFlow::Run", foreign_key: :parent_run_id, inverse_of: :parent_run, dependent: :nullify
    has_many :step_records, class_name: "EasyFlow::StepRecord", dependent: :delete_all

    VISIT_COLUMNS = %w[key outputs completed_at visit_run_count ahead].freeze

    validate :started_on_a_published_version, on: :create
    before_create :start_keeping_answers
    after_create :keep_answers

    def self.start(flow, version: flow.live_version)
      create!(flow: flow, definition_version: version)
    end

    def record(step_id, value)
      visit = { "value" => value, "completed_at" => Time.current.utc.iso8601 }
      runs = Visits.runs_of(visit_at(step_id.to_s)) + (Visits.finished?(value) ? 1 : 0)
      visit["run_count"] = runs if runs > 1
      visit["ahead"] = true unless recorded_key?(step_id) || awaited?(step_id)
      return update!(recorded: stored_visits.merge(step_id.to_s => visit)) unless keeps_answers?

      transaction do
        lock!
        forget_visits
        write_visit(step_id.to_s, visit)
        keep_answers
      end
    end

    def stored_visits
      return read_attribute(:recorded).to_h unless keeps_answers?

      @stored_visits ||= step_records.order(:position).pluck(*VISIT_COLUMNS).to_h { |key, *columns| [ key, visit_of(*columns) ] }
    end

    def recorded_key?(step_id)
      keeps_answers? ? visit_summary.key?(step_id.to_s) : stored_visits.key?(step_id.to_s)
    end

    def value_at(key)
      visit_at(key.to_s)&.fetch("value")
    end

    def visit_keys
      return stored_visits.keys unless keeps_answers?

      step_records.order(:position).pluck(:key)
    end

    def latest_visit(step_id)
      key = visit_summary.latest_key(step_id.to_s) or return

      [ key, value_at(key) ]
    end

    def last_visit
      key = visit_summary.last_key or return

      [ key, value_at(key) ]
    end

    def store_visits(stored)
      transaction do
        update_columns(steps_kept: true, recorded: nil, step_summary: {})
        step_records.delete_all
        forget_visits
        stored.each { |key, visit| write_visit(key.to_s, visit) }
        keep_answers
      end
    end

    def reload(...)
      forget_visits
      super
    end

    def move_to(version)
      update!(definition_version: version)
      @digest = nil
      return keep_answers if walked(recorded).keys == stored_visits.keys

      store_visits(stored_visits.transform_values { |visit| visit.merge("ahead" => true) })
    end

    def recorded
      return read_attribute(:recorded).transform_values { |visit| visit["value"] } if keeps_answers? && !ended_at_end? && read_attribute(:recorded).present?
      return with_ended_box(read_attribute(:recorded).to_h { |key, visit| [ key.to_sym, visit["value"] ] }) if keeps_answers? && read_attribute(:recorded).present?

      with_ended_box(visit_summary.recorded.dup)
    end

    def state
      with_ended_box(visit_summary.state.dup, named_by: :to_s)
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

    def completed_at(*steps)
      return step_records.where(step: steps.map(&:to_s)).where.not(completed_at: nil).to_h { |record| [ record.key.to_sym, record.completed_at ] } if steps.any? && keeps_answers?

      stored_visits.select { |_step_id, visit| visit["completed_at"] }.to_h { |step_id, visit| [ step_id.to_sym, Time.zone.parse(visit["completed_at"]) ] }
    end

    def advance
      Runner.new(pinned_definition, host: EasyFlow.host_named(flow.host)).run(Progress::Kept.new(self))
    end

    def pinned_definition
      definition_version.definition.to_h
    end

    def next_step(state = nil)
      return kept_step(next_step_key) if kept_for?(state)

      worked_out_next_step(state || recorded)
    end

    def ready_steps(state = nil)
      return Array(ready_step_keys).map { |key| kept_step(key) } if kept_for?(state)

      worked_out_ready_steps(state || recorded)
    end

    def ended_at_end?
      keeps_answers? ? read_attribute(:ended_at_end) : worked_out_ended_at_end?
    end

    def stopped_on_loop
      keeps_answers? ? loop_stopped_at : worked_out_stopped_on_loop
    end

    def output
      keeps_answers? ? ending_output : worked_out_output
    end

    def end_mark
      keeps_answers? ? ending_mark : worked_out_end_mark
    end

    def held_until
      stopped_at = next_step or return
      node = digest.step(stopped_at.id)
      EasyFlow.registry.fetch(stopped_at.type).held_until(node, state, latest_completed_at)
    end

    def waiting_on
      stopped_at = next_step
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
      return unless last

      was_ended = ended_at_end?
      store_visits(stored_visits.except(last.to_s))
      update_columns(recorded: stored_visits) if was_ended
    end

    def pinned_steps
      Array(definition_version.definition.to_h["nodes"]).index_by { |node| node["id"] }
    end

    private

    def keeps_answers?
      has_attribute?(:steps_kept) && steps_kept
    end

    def start_keeping_answers
      self.steps_kept = true if has_attribute?(:steps_kept)
    end

    def kept_for?(state)
      keeps_answers? && (state.nil? || state == recorded)
    end

    def kept_step(key)
      key && digest.step(key)&.with(id: key)
    end

    def write_visit(key, visit)
      existed = recorded_key?(key)
      summary = StoredSteps.summary_after(step_summary.to_h, key, visit, existed: existed, previous: (visit_at(key) if existed))
      step_record = existed ? step_records.find_by!(key: key) : step_records.build(key: key, position: summary["position"])
      step_record.update!(step: key.split("@").first, outputs: visit["value"], completed_at: visit["completed_at"] && Visits.time_of(visit["completed_at"]),
        visit_run_count: visit["run_count"], ahead: visit["ahead"] || false, run_count: summary.dig("steps", key.split("@").first, "runs"), inputs: input_pointers(key))
      update_columns(step_summary: summary)
      forget_visits
    end

    def input_pointers(key)
      node = digest.step(key)&.with(id: key)
      return [] if Array(node&.config&.dig("inputs")).empty?

      Inputs.pointers_of(node, visit_keys_read_by(node), digest: digest)
    end

    def visit_keys_read_by(node)
      reader = VisitKey.parse(node.id)
      steps = Array(node.config["inputs"]).map do |input|
        input["current_item"] ? digest.list_of_items(reader.step)&.first : input["step"]
      end
      steps = steps.compact.uniq
      latest = steps.filter_map { |step| step_summary.to_h.dig("steps", step, "latest")&.last }
      return latest if reader.item.nil? && reader.pass == 1 && latest.none? { |key| key.include?("@pass") }

      step_records.where(step: steps).order(:position).pluck(:key, :step).map(&:first)
    end

    def visit_at(key)
      return stored_visits[key] unless keeps_answers?

      columns = step_records.where(key: key).pick(*VISIT_COLUMNS.drop(1))
      visit_of(*columns) if columns
    end

    def forget_visits
      @stored_visits = nil
      @replayed_visits = nil
      @visit_summary = nil
      remove_instance_variable(:@held_step_after_last) if defined?(@held_step_after_last)
    end

    def visit_of(outputs, completed_at, visit_run_count, ahead)
      { "value" => outputs, "completed_at" => completed_at&.utc&.iso8601, "run_count" => visit_run_count, "ahead" => (true if ahead) }
        .reject { |name, value| name != "value" && value.nil? }
    end

    def with_ended_box(visits, named_by: :to_sym)
      box = digest.box_ended_after_last(visit_summary) if keeps_answers?
      return visits if box.nil? || visits.key?(box.id.public_send(named_by))

      visits.merge(box.id.public_send(named_by) => digest.items_ended(box.id, visits.transform_keys(&:to_s)))
    end

    def keep_answers
      return unless keeps_answers?

      following = held_step_after_last || worked_out_next_step
      ready = digest.repeats_held_steps? && !held_step_after_last ? worked_out_ready_steps(replayed_state) : [ following ].compact
      update_columns(next_step_key: following&.id, ready_step_keys: ready.map(&:id), **(following ? WAITING : ended_with_record))
    end

    def ended_with_record
      finished = ending
      finished[:ended_at_end] ? finished.merge(recorded: stored_visits) : finished
    end

    def ending
      { ended_at_end: worked_out_ended_at_end?, loop_stopped_at: worked_out_stopped_on_loop, ending_output: worked_out_output, ending_mark: worked_out_end_mark }
    end

    def held_step_after_last
      return @held_step_after_last if defined?(@held_step_after_last)

      @held_step_after_last = (digest.held_step_after_last(visit_summary) if digest.repeats_held_steps?)
    end

    def worked_out_next_step(state = nil)
      return replayed_next_step(state || replayed_state) unless (state.nil? || state == visit_summary.recorded) && !recorded_ahead?
      return if digest.loops_after_last?(visit_summary)

      digest.step_after_last(visit_summary) || (replayed_next_step(state || replayed_state) unless digest.ends_after_last?(visit_summary))
    end

    def worked_out_ready_steps(state)
      return digest.ready_steps(state.transform_keys(&:to_s), replayed_times.transform_keys(&:to_s)) if digest.repeats_held_steps?

      [ worked_out_next_step(state) ].compact
    end

    def worked_out_ended_at_end?
      return false if waiting_after_last

      digest.ended_at_end?(*path_unless_ended_after_last, fast_visits)
    end

    def worked_out_stopped_on_loop
      return if waiting_after_last || (fast_visits && digest.reaches_its_end_after_last?(fast_visits))

      digest.stopped_on_loop(replayed_state.transform_keys(&:to_s), replayed_times.transform_keys(&:to_s), fast_visits)
    end

    def worked_out_output
      digest.output(*path_unless_ended_after_last, fast_visits)
    end

    def worked_out_end_mark
      digest.end_mark(*path_unless_ended_after_last, fast_visits)
    end

    def path_unless_ended_after_last
      return [ {}, {} ] if fast_visits && digest.ends_after_last?(fast_visits)

      [ replayed_state.transform_keys(&:to_s), replayed_times.transform_keys(&:to_s) ]
    end

    def visit_summary
      return @visit_summary ||= StoredSteps.new(self, step_summary) if keeps_answers?

      stored = stored_visits
      @visit_summary = Visits.new(stored) unless @visit_summary&.of?(stored)
      @visit_summary
    end

    def recorded_ahead?
      return visit_summary.ahead? if keeps_answers?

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

    def replayed_visits
      @replayed_visits ||= step_records.where(step: digest.steps.map(&:id)).order(:position).pluck(*VISIT_COLUMNS).to_h { |key, *columns| [ key, visit_of(*columns) ] }
    end

    def replayed_state
      replayed_visits.to_h { |key, visit| [ key.to_sym, visit["value"] ] }
    end

    def replayed_times
      replayed_visits.select { |_key, visit| visit["completed_at"] }.to_h { |key, visit| [ key.to_sym, Time.zone.parse(visit["completed_at"]) ] }
    end

    def replayed_next_step(state)
      digest.next_step(state.transform_keys(&:to_s), replayed_times.transform_keys(&:to_s))
    end


    def started_on_a_published_version
      errors.add(:definition_version, "must be a published version of the flow") unless definition_version&.flow_id == flow_id && (definition_version.live? || definition_version.superseded?)
    end
  end
end
