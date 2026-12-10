module EasyFlow
  class Validator
    OPTIONAL = { unrouted_value: :unrouted_values, unfollowed_path: :unfollowed_paths, dead_end: :dead_ends }.freeze

    def initialize(document, registry: EasyFlow.registry, checks: EasyFlow.checks, flow: nil)
      @document = document
      @registry = registry
      @checks = checks
      @flow = flow
    end

    def violations
      structural_violations + unmet_requirements + missing_named_steps + missing_settings + missing_values + missing_flows + unrunnable_versions + foreign_flows + circular_flows + beginnings + asked_for
    end

    def structural_violations
      malformations + unreachable
    end

    def malformations
      missing_edge_targets + missing_edge_sources + duplicate_ids + reserved_ids + no_beginning
    end

    private

    def asked_for
      @checks.flat_map { |name| send(OPTIONAL.fetch(name)) }
    end

    def missing_edge_targets
      @document.edges.reject { |edge| known?(edge.to) }
        .map { |edge| Violation.new(node: edge.from, problem: :missing_edge_target, detail: edge.to) }
    end

    def missing_edge_sources
      @document.edges.reject { |edge| known?(edge.from) }
        .map { |edge| Violation.new(node: edge.to, problem: :missing_edge_source, detail: edge.from) }
    end

    def duplicate_ids
      @document.nodes.map(&:id).tally.select { |_id, count| count > 1 }
        .map { |id, _count| Violation.new(node: id, problem: :duplicate_id) }
    end

    def reserved_ids
      @document.nodes.map(&:id).select { |id| id.to_s.include?("@") }
        .map { |id| Violation.new(node: id, problem: :reserved_id) }
    end

    def no_beginning
      return [] if known?(@document.entry)

      [ Violation.new(node: nil, problem: :no_beginning) ]
    end

    def unmet_requirements
      @document.nodes.flat_map do |node|
        requirements_for(node).reject { |required| precedes_every_path?(required, node.id) }
          .map { |required| Violation.new(node: node.id, problem: :unmet_requirement, detail: required) }
      end
    end

    def missing_named_steps
      @document.nodes.flat_map do |node|
        named_steps_of(node).reject { |id| known?(id) }
          .map { |id| Violation.new(node: node.id, problem: :unmet_requirement, detail: id) }
      end
    end

    def named_steps_of(node)
      return [] unless @registry.registered?(node.type)

      settings_of(node).steps_of.keys.map { |name| node.config[name.to_s] }.compact_blank
    end

    def dead_ends
      @document.nodes.filter_map { |node| ending_problem(node) }
    end

    def ending_problem(node)
      leaving = @document.edges_from(node.id).any?
      return Violation.new(node: node.id, problem: :past_the_end) if ends_here?(node) && leaving
      return if ends_here?(node) || leaving

      Violation.new(node: node.id, problem: :dead_end)
    end

    def ends_here?(node)
      @registry.registered?(node.type) && @registry.fetch(node.type).ends_here?
    end

    def unfollowed_paths
      @document.nodes.select { |node| leads_on?(node) }.flat_map { |node| unfollowed_paths_from(node) }
    end

    def leads_on?(node)
      @registry.registered?(node.type) && !@registry.fetch(node.type).routes?
    end

    def unfollowed_paths_from(node)
      @document.edges_from(node.id).drop(1)
        .map { |edge| Violation.new(node: node.id, problem: :unfollowed_path, detail: edge.to) }
    end

    def unrouted_values
      @document.nodes.flat_map { |node| unrouted_values_in(node) }
    end

    def unrouted_values_in(node)
      wired = @document.edges_from(node.id).map { |edge| edge.on.to_s }

      digest.routing_values(node.id).reject { |value| wired.include?(value) }
        .map { |value| Violation.new(node: node.id, problem: :unrouted_value, detail: value) }
    end

    def digest
      Digest.new(@document, registry: @registry)
    end

    def beginnings
      @document.beginnings.drop(1).map { |id| Violation.new(node: id, problem: :many_beginnings) } + led_into
    end

    def led_into
      @document.beginnings.select { |id| @document.edges.any? { |edge| edge.to == id } }
        .map { |id| Violation.new(node: id, problem: :before_the_beginning) }
    end

    def missing_values
      @document.nodes.flat_map { |node| missing_values_in(node) }
    end

    def missing_values_in(node)
      drawn_of(node).filter_map do |name, source|
        chosen = node.config[name.to_s]
        next if chosen.blank? || node.config[source.to_s].blank?
        next if offered_to(node, source).include?(chosen.to_s)

        Violation.new(node: node.id, problem: :missing_value, detail: chosen.to_s)
      end
    end

    def offered_to(node, source)
      naming = @registry.fetch(node.type).settings.outputs_of[source]

      digest.values_of(node.config[naming.to_s], node.config[source.to_s]).map { |value| value["value"].to_s }
    end

    def drawn_of(node)
      return {} unless @registry.registered?(node.type)

      @registry.fetch(node.type).settings.drawn_from
    end

    def missing_flows
      (starting_a_flow.reject { |node| ChosenFlow.of(node).flow } + listing_flows.select { |node| listed_ids(node).size > listed_flows(node).size })
        .map { |node| Violation.new(node: node.id, problem: :missing_flow) }
    end

    def unrunnable_versions
      starting_a_flow.select { |node| ChosenFlow.of(node).flow }.reject { |node| runnable?(ChosenFlow.of(node).version) }
        .map { |node| Violation.new(node: node.id, problem: :unrunnable_version) }
    end

    def runnable?(version)
      version&.live? || version&.superseded? || false
    end

    def foreign_flows
      return [] unless @flow

      (starting_a_flow.select { |node| ChosenFlow.of(node).flow }.reject { |node| @flow.reaches?(ChosenFlow.of(node).flow) } +
        listing_flows.reject { |node| listed_flows(node).all? { |listed| @flow.reaches?(listed) } })
        .map { |node| Violation.new(node: node.id, problem: :owned_by_another_owner) }
    end

    def listing_flows
      @document.nodes.select { |node| flow_lists(node).any? }
    end

    def listed_flows(node)
      Definition.where(id: listed_ids(node))
    end

    def listed_ids(node)
      flow_lists(node).flat_map { |name| Array(node.config[name.to_s]) }.uniq
    end

    def flow_lists(node)
      return [] unless @registry.registered?(node.type)

      @registry.fetch(node.type).settings.fields.select { |_name, type| type == :flows }.keys
    end

    def circular_flows
      return [] unless @flow

      starting_a_flow.select { |node| leads_back?(node, []) }
        .map { |node| Violation.new(node: node.id, problem: :circular) }
    end

    def leads_back?(node, seen)
      chosen = ChosenFlow.of(node)
      return true if chosen.flow_id.to_s == @flow.id.to_s
      return false if chosen.flow_id.nil? || seen.include?(chosen.flow_id.to_s)

      starting_a_flow(Document.new(chosen.version&.definition.to_h, registry: @registry))
        .any? { |inner| leads_back?(inner, seen + [ chosen.flow_id.to_s ]) }
    end

    def starting_a_flow(document = @document)
      document.nodes.select { |node| @registry.registered?(node.type) && @registry.fetch(node.type).starts_a_flow? && !@registry.fetch(node.type).chooses_flow_from_run? }
    end

    def missing_settings
      @document.nodes.flat_map do |node|
        required_of(node).reject { |name| node.config[name.to_s].present? }
          .map { |name| Violation.new(node: node.id, problem: :missing_setting, detail: name.to_s) } + missing_entry_settings(node) + unchosen_outputs(node)
      end
    end

    def settings_of(node)
      @registry.fetch(node.type).settings
    end

    def unchosen_outputs(node)
      return [] unless @registry.registered?(node.type)

      settings = @registry.fetch(node.type).settings
      settings.outputs_of.reject { |output, _source| settings.required.include?(output) }
        .select { |output, source| node.config[source.to_s].present? && node.config[output.to_s].blank? }
        .map { |output, _source| Violation.new(node: node.id, problem: :missing_setting, detail: output.to_s) }
    end

    def missing_entry_settings(node)
      return [] unless @registry.registered?(node.type)

      @registry.fetch(node.type).settings.record_required.flat_map do |list, required|
        outputs = settings_of(node).record_outputs_of.fetch(list, {})
        Array(node.config[list.to_s]).each_with_index.flat_map do |entry, index|
          unchosen = outputs.select { |output, source| entry.to_h[source.to_s].present? && entry.to_h[output.to_s].blank? }.keys
          (required.reject { |name| entry.to_h[name.to_s].present? } + unchosen)
            .map { |name| Violation.new(node: node.id, problem: :missing_setting, detail: "#{list} #{index + 1} #{name}") }
        end
      end
    end

    def required_of(node)
      return [] unless @registry.registered?(node.type)

      @registry.fetch(node.type).settings.required + marks_required_of(node)
    end

    def marks_required_of(node)
      node.type == "terminal" && @flow && EasyFlow.host_named(@flow.host).marks_ends? ? [ :mark ] : []
    end

    def requirements_for(node)
      return [] unless @registry.registered?(node.type)

      @registry.fetch(node.type).settings.requirements_for(node.config)
    end

    def precedes_every_path?(required, id)
      known?(required) && !@document.reachable(without: required).include?(id)
    end

    def unreachable
      return [] unless known?(@document.entry)

      (@document.nodes.map(&:id).uniq - @document.reachable).map { |id| Violation.new(node: id, problem: :unreachable) }
    end

    def known?(id)
      @document.node(id).present?
    end
  end
end
