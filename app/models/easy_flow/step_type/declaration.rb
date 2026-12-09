module EasyFlow
  class StepType
    class Declaration
      def initialize(id)
        @id = id
        @step_name = id.to_s
        @fields = {}
        @labels = {}
        @explanations = {}
        @record_fields = {}
        @record_labels = {}
        @record_explanations = {}
        @record_choices = {}
        @record_outputs_of = {}
        @record_required = {}
        @choices = {}
        @limits = {}
        @checks = {}
        @drawn_from = {}
        @outputs_of = {}
        @steps_of = {}
        @kept = {}
        @declared_outputs = []
        @details = []
        @required = []
        @optional = []
        @awaits_input = false
        @ends_here = false
        @begins_here = false
        @starts_a_flow = false
        @plays_the_picked_flow = false
        @holds_steps = false
      end

      def output(name, type: :string, label: nil, values: nil, from: nil)
        @declared_outputs += [ Output.new(name: name, type: type, label: label, values: values, from: from) ]
      end

      def outputs_named_by(setting)
        @outputs_named_by = setting
      end

      def displays_by(&display)
        @display = display
      end

      def drawn_by(template)
        @drawn_by = template
      end

      def process(&behaviour)
        @behaviour = behaviour
      end

      def route(&routing)
        @routing = routing
      end

      def answer_check(&check)
        @answer_check = check
      end

      def labels_answer_by(&labelling)
        @answer_labelling = labelling
      end

      def needs_a_saved_run(refusal)
        @unsaved_refusal = refusal
      end

      def comes_back_while(&return_rule)
        @return_rule = return_rule
      end

      def waits_until(&readiness)
        @readiness = readiness
      end

      def holds_until(&hold)
        @hold = hold
      end

      def step_name(value)
        @step_name = value
      end

      def awaits_input
        @awaits_input = true
      end

      def ends_here
        @ends_here = true
      end

      def begins_here
        @begins_here = true
      end

      def starts_a_flow
        @starts_a_flow = true
      end

      def plays_the_picked_flow
        @plays_the_picked_flow = true
      end

      def holds_steps
        @holds_steps = true
      end

      def repeats_held_steps_for(setting)
        @repeats_held_steps_for = setting
      end

      def chooses_flow_from_run(&chooser)
        @run_chooser = chooser
      end

      def chooses_flow(&chooser)
        @flow_chooser = chooser
      end

      def names_by(field = nil, &naming)
        @naming_field = field
        @naming = naming
      end

      def summarizes_by(&summarizing)
        @summarizing = summarizing
      end

      def shows_values(heading = nil, columns: false, &values)
        @details += [ ShownValues.new(heading: heading, columns: columns, values: values) ]
      end

      def shows_code(heading = nil, &code)
        @details += [ ShownCode.new(heading: heading, code: code) ]
      end

      def links_to(&linking)
        @linking = linking
      end

      def setting(name, type: nil, from: nil, outputs_of: nil, steps_of: nil, label: nil, explanation: nil, options: nil, limit: nil, check: nil, required: false, optional: false, kept_on: nil, attribute: nil, &entries)
        type ||= :from_step if from
        type ||= :from_step if outputs_of
        type ||= :any_step if steps_of
        raise UnknownFieldType, "#{type} is not one of #{FIELD_TYPES.join(', ')}" unless FIELD_TYPES.include?(type)

        @drawn_from[name] = from if from
        @outputs_of[name] = outputs_of if outputs_of
        @steps_of[name] = steps_of if steps_of
        @kept[name] = { finder: kept_on, attribute: attribute || name } if kept_on
        @required += [ name ] if required
        @optional += [ name ] if optional

        declare_entries(name, entries) if type == :list
        declare_choices(name, type, options)
        @limits[name] = limit if limit
        @checks[name] = check if check
        @labels[name] = label.presence || name.to_s.humanize
        @explanations[name] = explanation if explanation
        @fields[name] = type
      end

      protected

      attr_reader :fields, :labels, :explanations, :choices, :outputs_of, :required

      private

      def declare_choices(name, type, options)
        return @choices[name] = options if options.present?
        raise UnknownFieldType, "a #{type} must offer options" if %i[select multi_select radio_cards].include?(type)
      end

      def declare_entries(name, entries)
        raise UnknownFieldType, "a list must say what an entry holds" if entries.nil?

        declared = Declaration.new(:entry).tap { |entry| entry.instance_eval(&entries) }
        @record_fields[name] = declared.fields
        @record_labels[name] = declared.labels
        @record_explanations[name] = declared.explanations
        @record_choices[name] = declared.choices
        @record_outputs_of[name] = declared.outputs_of
        @record_required[name] = declared.required
      end

      public

      def to_step_type
        StepType.new(id: @id, step_name: @step_name, settings: settings, awaits_input: @awaits_input,
          ends_here: @ends_here, begins_here: @begins_here, starts_a_flow: @starts_a_flow, plays_the_picked_flow: @plays_the_picked_flow, holds_steps: @holds_steps, repeats_held_steps_for: @repeats_held_steps_for, flow_chooser: @flow_chooser, run_chooser: @run_chooser, behaviour: @behaviour, routing: @routing,
          display: @display, drawn_by: @drawn_by, naming_field: @naming_field, naming: @naming, summarizing: @summarizing, details: @details, linking: @linking,
          outputs: @declared_outputs, outputs_named_by: @outputs_named_by, answer_check: @answer_check, answer_labelling: @answer_labelling, readiness: @readiness, hold: @hold, return_rule: @return_rule, unsaved_refusal: @unsaved_refusal)
      end

      def settings
        Settings.new(fields: @fields, labels: @labels, explanations: @explanations, record_fields: @record_fields,
          record_labels: @record_labels, record_explanations: @record_explanations, record_choices: @record_choices, record_outputs_of: @record_outputs_of, record_required: @record_required, choices: @choices, limits: @limits, checks: @checks,
          required: @required, optional: @optional, drawn_from: @drawn_from, outputs_of: @outputs_of, steps_of: @steps_of, kept: @kept)
      end
    end
  end
end
