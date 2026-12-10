module EasyFlow
  class Canvas
    def initialize(document, registry: EasyFlow.registry, host: nil, flows: [], flow_path: nil, flow: nil)
      @document = document
      @flow = flow
      @registry = registry
      @host = host
      @flows = flows
      @flow_path = flow_path
    end

    def to_h
      { "nodes" => nodes, "edges" => edges, "palette" => palette, "unoffered" => unoffered, "violations" => violations, "checks" => CheckList.new(violations).rows }
    end

    private

    def nodes
      @document.nodes.map { |node| drawn_step(node) } + waiting.map { |gap| drawn_placeholder(gap) }
    end

    def drawn_step(node)
      { "id" => node.id, "type" => node.type, "type_name" => step_type_for(node)&.step_name, "label" => label_for(node), "summary" => summary_of(node), "details" => drawn_by_type(node, :details_of).to_a, "links" => drawn_by_type(node, :links_of).to_a,
        "config" => node.config.merge(kept_values(node)), "ports" => [], "ends_here" => ends_here?(node), "mark" => mark_of(node), "begins_here" => begins_here?(node),
        "starts_a_flow" => starts_a_flow?(node), "holds" => holds(node), "opens" => opens(node), "loose" => loose?(node), "choices" => choices_for(node), "record_choices" => record_choices_for(node), "placeholder" => false, "picture_url" => picture_url(node), **placed[node.id] }
    end

    def summary_of(node)
      drawn_safely(node, :summary_of) { (@host&.summarizes?(node.type) ? @host : step_type_for(node))&.summary_of(node) }
    end

    def drawn_by_type(node, part)
      drawn_safely(node, part) { step_type_for(node)&.public_send(part, node) }
    end

    def drawn_safely(node, part)
      yield
    rescue StandardError => error
      Rails.logger.error("EasyFlow could not draw step #{node.id}'s #{part}: #{error.class}: #{error.message}")
      nil
    end

    def picture_url(node)
      EasyFlow.picture_url(node.config["picture"]) if node.config["picture"].present?
    end

    def drawn_placeholder(gap)
      { "id" => gap[:id], "type" => "placeholder", "label" => gap[:on], "config" => {}, "ports" => [],
        "ends_here" => false, "begins_here" => false, "loose" => false, "choices" => {}, "record_choices" => {},
        "placeholder" => true, "from" => gap[:from], "on" => gap[:on], **placed[gap[:id]] }
    end

    def edges
      drawn.edges.each_with_index.map do |edge, index|
        { "id" => "#{edge.from}-#{edge.to}-#{index}", "source" => edge.from, "target" => edge.to, "label" => edge.on&.to_s,
          "placeholder" => waiting.any? { |gap| gap[:id] == edge.to } }.merge(routing(edge, placed))
      end
    end

    def placed
      @placed ||= Layout.new(drawn).positions
    end

    def drawn
      @drawn ||= Document.new(@document.to_h.merge(
        "nodes" => Array(@document.to_h["nodes"]) + waiting.map { |gap| { "id" => gap[:id], "type" => "placeholder" } },
        "edges" => Array(@document.to_h["edges"]) + waiting.map { |gap| { "from" => gap[:from], "to" => gap[:id], "on" => gap[:on] } }
      ), registry: @registry)
    end

    def waiting
      @waiting ||= @document.nodes.flat_map { |node| gaps_after(node) }
    end

    def gaps_after(node)
      wired = @document.edges_from(node.id).map { |edge| edge.on.to_s }
      results = digest.routing_values(node.id)
      return [ { id: "#{node.id}--", from: node.id, on: nil } ] if results.empty? && leads_nowhere?(node)

      results.reject { |value| wired.include?(value) }
        .map { |value| { id: "#{node.id}--#{value}", from: node.id, on: value } }
    end

    def leads_nowhere?(node)
      !ends_here?(node) && !loose?(node) && @document.edges_from(node.id).none?
    end

    def routing(edge, placed)
      from = placed[edge.from]
      to = placed[edge.to]
      return { "leaves" => "bottom", "enters" => "top", "route" => "straight" } unless from && to

      return alongside_routing(from, to) unless to["row"] > from["row"]

      { "leaves" => "bottom", "enters" => "top",
        "route" => to["column"] == from["column"] ? "straight" : "lane" }
    end

    def alongside_routing(from, to)
      leftward = to["column"] < from["column"]

      { "leaves" => leftward ? "left" : "right", "enters" => leftward ? "right" : "left",
        "route" => to["row"] == from["row"] ? "straight" : "detour" }
    end

    def palette
      offered_step_types.map { |step_type| palette_entry(step_type) }
    end

    def unoffered
      (@document.nodes.filter_map { |node| step_type_for(node) }.uniq.reject(&:begins_here?) - offered_step_types).map { |step_type| palette_entry(step_type) }
    end

    def offered_step_types
      @registry.step_types.reject(&:begins_here?).select { |step_type| @host.nil? || step_type.ends_here? || @host.offers?(step_type.id) }
    end

    def palette_entry(step_type)
      hidden = hidden_settings_of(step_type)
      { "type" => step_type.id.to_s, "label" => step_type.step_name,
        "fields" => step_type.settings.fields.except(*hidden).transform_keys(&:to_s).transform_values(&:to_s),
        "labels" => step_type.settings.labels.except(*hidden).transform_keys(&:to_s),
        "explanations" => explanations_of(step_type).except(*hidden.map(&:to_s)),
        "choices" => step_type.settings.choices.except(*hidden).transform_keys(&:to_s),
        "records" => holdings_of(step_type),
        "record_choices" => step_type.settings.record_choices.to_h { |name, offered| [ name.to_s, offered.transform_keys(&:to_s) ] },
        "record_outputs_of" => step_type.settings.record_outputs_of.to_h { |name, sources| [ name.to_s, sources.to_h { |field, source| [ field.to_s, source.to_s ] } ] },
        "record_labels" => step_type.settings.record_labels.to_h { |name, held| [ name.to_s, held.transform_keys(&:to_s) ] },
        "record_explanations" => record_explanations_of(step_type),
        "awaits_input" => step_type.awaits_input?,
        "outputs" => step_type.outputs.map { |output| palette_output(output) },
        "outputs_named_by" => step_type.outputs_named_by&.to_s }
    end

    def palette_output(output)
      { "name" => output.name.to_s, "label" => output.label, "type" => output.type.to_s,
        "values" => output.values.respond_to?(:call) ? nil : output.values }
    end

    def hidden_settings_of(step_type)
      step_type.id == :terminal && !@host&.marks_ends? ? [ :mark ] : []
    end

    def explanations_of(step_type)
      settings = step_type.settings
      settings.fields.keys.to_h { |name| [ name.to_s, @host&.explanation_for(step_type.id, name) || settings.explanations[name] ] }.compact
    end

    def record_explanations_of(step_type)
      settings = step_type.settings
      settings.record_fields.to_h do |list, holds|
        [ list.to_s, holds.keys.to_h { |name| [ name.to_s, @host&.explanation_for(step_type.id, "#{list}.#{name}") || settings.record_explanations.dig(list, name) ] }.compact ]
      end
    end

    def holdings_of(step_type)
      step_type.settings.record_fields.to_h do |name, holds|
        [ name.to_s, holds.transform_keys(&:to_s).transform_values(&:to_s) ]
      end
    end

    def violations
      @violations ||= Validator.new(@document, registry: @registry, flow: @flow).violations.map do |violation|
        { "node" => violation.node, "problem" => violation.problem.to_s, "detail" => violation.detail, "sentence" => sentences.of(violation) }
      end
    end

    def sentences
      ViolationSentence.new(@document, registry: @registry)
    end

    def kept_values(node)
      step_type_for(node)&.settings&.kept_values(node.config).to_h
    end

    def label_for(node)
      Name.of(node, @registry)
    end

    def choices_for(node)
      naming_steps(node).index_with { earlier_than(node) }.merge(naming_flows(node).index_with { offered_flows })
        .merge(steps_of_type(node)).merge(drawn_by(node)).merge(named_outputs_by(node)).merge(worked_out_choices(node))
    end

    def worked_out_choices(node)
      drawn_safely(node, :options) { step_type_for(node)&.settings&.worked_out_choices(node.config) }.to_h.transform_keys(&:to_s)
    end

    def record_choices_for(node)
      settings = step_type_for(node)&.settings
      settings&.record_fields.to_h.to_h do |list, holds|
        earlier_fields = holds.select { |_name, type| type == :previous_step }.keys
        output_fields = settings.record_outputs_of.fetch(list, {}).keys
        [ list.to_s, earlier_fields.to_h { |name| [ name.to_s, earlier_than(node) ] }.merge(output_fields.to_h { |name| [ name.to_s, outputs_before(node) ] }) ]
      end
    end

    def outputs_before(node)
      digest.preceding(node.id).to_h { |id| [ id, digest.outputs_of(id) ] }
    end

    def steps_of_type(node)
      step_type_for(node)&.settings&.steps_of.to_h.to_h do |name, type|
        [ name.to_s, @document.nodes.select { |step| step.type == type.to_s }.map { |step| { "value" => step.id, "label" => label_for(step) } } ]
      end
    end

    def naming_flows(node)
      step_type_for(node)&.settings&.fields.to_h.select { |_name, type| %i[flow flows].include?(type) }.keys.map(&:to_s)
    end

    def offered_flows
      @flows.map { |flow| { "value" => flow.id.to_s, "label" => flow.title } }
    end

    def named_outputs_by(node)
      step_type_for(node)&.settings&.outputs_of.to_h.to_h do |name, source|
        [ name.to_s, digest.outputs_of(node.config[source.to_s]) ]
      end
    end

    def drawn_by(node)
      step_type_for(node)&.settings&.drawn_from.to_h.to_h do |name, source|
        [ name.to_s, digest.values_of(step_named_by(node, source), node.config[source.to_s]) ]
      end
    end

    def step_named_by(node, source)
      node.config[step_type_for(node).settings.outputs_of[source].to_s]
    end

    def digest
      Digest.new(@document, registry: @registry)
    end

    def naming_steps(node)
      step_type_for(node)&.settings&.naming_steps.to_a.map(&:to_s)
    end

    def earlier_than(node)
      digest.preceding(node.id).map do |id|
        { "value" => id, "label" => label_for(@document.node(id)) }
      end
    end

    def ends_here?(node)
      step_type_for(node)&.ends_here? || false
    end

    def mark_of(node)
      node.config["mark"].presence if ends_here?(node)
    end

    def loose?(node)
      @document.entry.present? && @document.reachable.exclude?(node.id)
    end

    def begins_here?(node)
      step_type_for(node)&.begins_here? || false
    end

    def starts_a_flow?(node)
      step_type_for(node)&.starts_a_flow? || false
    end

    def holds(node)
      Array(node.config["holds"]) if step_type_for(node)&.holds_steps?
    end

    def opens(node)
      named = ChosenFlow.of(node).flow_id
      @flow_path.call(named) if @flow_path && starts_a_flow?(node) && named
    end

    def ports_for(node)
      digest.routing_values(node.id)
    end

    def step_type_for(node)
      @registry.fetch(node.type) if @registry.registered?(node.type)
    end
  end
end
