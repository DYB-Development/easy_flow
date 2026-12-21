module EasyFlow
  class Runner
    def initialize(document, registry: EasyFlow.registry, host: nil)
      @document = document.to_h
      @registry = registry
      @host = host
      @digest = Digest.new(Document.new(@document, registry: registry), registry: registry)
    end

    def slug
      @document["slug"]
    end

    def headline
      @document["headline"]
    end

    def steps
      @digest.steps
    end

    def step(id)
      @digest.step(id.to_s)
    end

    def next_step(state, run: nil, times: {})
      node = @digest.next_step(named(state), named(times))
      narrowed(shown(node, run), node, state)
    end

    def run(progress)
      while (node = going_on(progress))
        progress.record(node.id, result_of(node, state_of(progress), progress.run))
      end
      waiting = waiting_step(progress)
      progress.start_inner(waiting) if waiting && starts_a_flow?(waiting)
      progress.ended unless waiting
      tell_held(progress.run)
    end

    def tell_held(run)
      held = run&.held_until
      EasyFlow.on_held&.call(run, held) if held
    end

    def unsaved_refusal(state, times: {})
      refusal_of(@digest.next_step(named(state), named(times)))
    end

    def fills_in_next?(state)
      node = @digest.next_step(named(state))
      node.present? && decided?(node, state)
    end

    def drawing_at(state, times: {})
      Drawing.of(@digest.next_step(named(state), named(times)), @registry)
    end

    def state_on_path(state, times: {})
      @digest.state_on_path(named(state), named(times)).symbolize_keys
    end

    def questions_left(state)
      @digest.questions_left(named(state))
    end

    def steps_on_path(state)
      state_on_path(state).keys.map { |id| shown(@digest.step(id.to_s)) }
    end

    private

    def going_on(progress)
      state = state_of(progress)
      ready_steps(progress, state).find do |node|
        goes_on?(node, state, latest_times(progress)) && (progress.saved? || refusal_of(node).nil?)
      end
    end

    def ready_steps(progress, state)
      return progress.run.ready_steps if progress.run

      @digest.ready_steps(state, named(progress.completed_at))
    end

    def waiting_step(progress)
      return progress.run.next_step if progress.run

      @digest.next_step(named(progress.recorded), named(progress.completed_at))
    end

    def state_of(progress)
      progress.run ? progress.run.state : named(progress.recorded)
    end

    def latest_times(progress)
      return progress.run.latest_completed_at if progress.run

      CompletedAt.latest(named(progress.completed_at))
    end

    def refusal_of(node)
      own_refusal(node) || own_refusal(node && @digest.holder_of(node.id))
    end

    def own_refusal(node)
      @registry.fetch(node.type).unsaved_refusal if node && @registry.registered?(node.type)
    end

    def starts_a_flow?(node)
      @registry.registered?(node.type) && @registry.fetch(node.type).starts_a_flow?
    end

    def acts?(node)
      @registry.registered?(node.type) && @registry.fetch(node.type).acts?
    end

    def goes_on?(node, state, times = {})
      acts?(node) || @digest.repeats?(node) || ready?(node, state, times) || decided?(node, state)
    end

    def allowed(node, state)
      @host.answers_allowed(node, state.to_h.symbolize_keys) if @host&.limits_answers?
    end

    def narrowed(display, node, state)
      choices = node && allowed(node, state)
      return display unless choices && display.respond_to?(:choices)

      display.with(choices: display.choices.select { |choice| choices.include?(choice.value) })
    end

    def decided?(node, state)
      choices = allowed(node, state)
      !choices.nil? && choices.size <= 1
    end

    def ready?(node, state, times = {})
      @registry.registered?(node.type) && @registry.fetch(node.type).waits? && @registry.fetch(node.type).ready?(node, state, times)
    end

    def result_of(visited, state, run)
      node = @digest.step(visited.id)
      return allowed(node, state).first.to_s if decided?(node, state)
      return @digest.items_ended(visited.id, state) if @digest.repeats?(node)

      acts?(node) ? @registry.fetch(node.type).process(on_its_item(node, visited), given_to(node, state), run: run) : true
    end

    def on_its_item(node, visited)
      reads_current_item = Array(node.config["inputs"]).any? { |input| input["current_item"] }
      reads_current_item ? node.with(id: visited.id) : node
    end

    def given_to(node, state)
      inputs = Array(node.config["inputs"])
      return state.to_h if inputs.empty?

      named_steps = inputs.map { |input| input["current_item"] ? @digest.list_of_items(VisitKey.parse(node.id).step)&.first : input["step"] }
      named_keys = (state.respond_to?(:keys_of) ? state.keys_of(named_steps.compact) : state.keys).select { |key| named_steps.include?(VisitKey.parse(key).step) }
      latest_keys = VisitKey.latest_values(named_keys.index_by(&:itself))
      named_state = named_keys.reject { |key| superseded?(key, latest_keys) }.index_with { |key| state[key] }
      named_state.merge(latest_keys.transform_values { |key| state[key] })
    end

    def superseded?(key, latest_keys)
      visit = VisitKey.parse(key)
      visit.item.nil? && visit.pass == 1 && latest_keys[visit.step] != key
    end

    def shown(node, run = nil)
      return node unless node && @registry.registered?(node.type)

      @registry.fetch(node.type).display_of(node, run) || node
    end

    def named(state)
      state.transform_keys(&:to_s)
    end
  end
end
