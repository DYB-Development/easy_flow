module EasyFlow
  class StepType
    def self.define(id, &declaration)
      Declaration.new(id).tap { |decl| decl.instance_eval(&declaration) }.to_step_type
    end

    def self.asks_for_run?(behaviour)
      behaviour.present? && behaviour.parameters.include?([ :key, :run ])
    end

    attr_reader :id, :step_name, :settings, :naming_field, :naming, :outputs, :outputs_named_by, :drawn_by, :unsaved_refusal

    def initialize(id:, step_name:, settings:, awaits_input:, behaviour:, routing:,
      ends_here: false, begins_here: false, starts_a_flow: false, plays_the_picked_flow: false, holds_steps: false, repeats_held_steps_for: nil, flow_chooser: nil, run_chooser: nil, display: nil, drawn_by: nil,
      naming_field: nil, naming: nil, summarizing: nil, details: [], linking: nil, outputs: [], outputs_named_by: nil, answer_check: nil, answer_labelling: nil, readiness: nil, hold: nil, return_rule: nil, unsaved_refusal: nil)
      @id = id
      @step_name = step_name
      @settings = settings
      @awaits_input = awaits_input
      @ends_here = ends_here
      @begins_here = begins_here
      @starts_a_flow = starts_a_flow
      @plays_the_picked_flow = plays_the_picked_flow
      @holds_steps = holds_steps
      @repeats_held_steps_for = repeats_held_steps_for
      @flow_chooser = flow_chooser
      @run_chooser = run_chooser
      @behaviour = behaviour
      @routing = routing
      @display = display
      @drawn_by = drawn_by
      @naming_field = naming_field
      @naming = naming
      @summarizing = summarizing
      @details = details
      @linking = linking
      @outputs = outputs
      @outputs_named_by = outputs_named_by
      @answer_check = answer_check
      @answer_labelling = answer_labelling
      @readiness = readiness
      @hold = hold
      @return_rule = return_rule
      @unsaved_refusal = unsaved_refusal
    end

    def display_of(node, run = nil)
      return unless @display

      @display.arity == 1 ? @display.call(node) : @display.call(node, run)
    end

    def process(node, state, run: nil)
      return @behaviour&.call(node, state) unless StepType.asks_for_run?(@behaviour)

      @behaviour.call(node, state, run: run)
    end

    def route(node, state, times = {})
      @routing&.call(node, state, times)
    end

    def answer_problem(node, value)
      @answer_check&.call(node, value)
    end

    def answer_label(node, value)
      @answer_labelling&.call(node, value)
    end

    def waits?
      @readiness.present?
    end

    def ready?(node, state, times = {})
      @readiness.call(node, state, times)
    end

    def held_until(node, state, times = {})
      @hold&.call(node, state, times)
    end

    def comes_back?(node, state, runs = nil)
      @return_rule&.call(node, state, runs) || false
    end

    def may_come_back?
      !@return_rule.nil?
    end

    def name_of(node)
      @naming&.call(node).presence || node.config[naming_field.to_s].presence || worked_out_flow_name(node)
    end

    def summary_of(node)
      @summarizing&.call(node).presence
    end

    def details_of(node)
      @details.map { |detail| detail.drawn(node) }
    end

    def links_of(node)
      Array(@linking&.call(node)).map { |link| link.to_h.symbolize_keys.then { |given| { "label" => given[:label].to_s, "address" => given[:address].to_s } } }
    end

    def acts?
      @behaviour.present?
    end

    def routes?
      @routing.present?
    end

    def outputs_for(node)
      outputs + named_outputs(node)
    end

    def values_of(name, node)
      outputs.find { |output| output.name.to_s == name.to_s }&.values_for(node).to_a
    end

    def awaits_input?
      @awaits_input
    end

    def ends_here?
      @ends_here
    end

    def begins_here?
      @begins_here
    end

    def starts_a_flow?
      @starts_a_flow
    end

    def plays_the_picked_flow?
      @plays_the_picked_flow
    end

    def holds_steps?
      @holds_steps
    end

    def repeats_held_steps?
      @holds_steps && @repeats_held_steps_for.present?
    end

    def list_named_by(node)
      node.config[@repeats_held_steps_for.to_s].to_s if repeats_held_steps?
    end

    def chooses_flow_from_run?
      !@run_chooser.nil?
    end

    def flow_chosen_from_run(node, run)
      @run_chooser&.call(node, run)
    end

    def flow_chosen_by(node)
      @flow_chooser&.call(node)
    end

    def worked_out_flow_name(node)
      chosen = flow_chosen_by(node)
      ChosenFlow.worked_out(chosen).name if chosen
    end

    private

    def named_outputs(node)
      return [] unless @outputs_named_by

      Array(node.config[@outputs_named_by.to_s]).filter_map { |entry| entry["name"].presence }.map { |name| Output.new(name: name) }
    end
  end
end
