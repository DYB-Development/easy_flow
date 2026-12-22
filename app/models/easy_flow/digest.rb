module EasyFlow
  class Digest
    Path = Struct.new(:recorded, :latest, :latest_times)
    ItemWalk = Struct.new(:held, :failed_at, :started)
    ItemsWalk = Struct.new(:ready, :stopped_at, :problem)

    def initialize(document, registry: EasyFlow.registry)
      @document = document
      @registry = registry
    end

    def entry
      @document.node(@document.entry)
    end

    def step(id)
      @document.node(id.to_s.split("@").first)
    end

    def steps
      @document.nodes
    end

    def preceding(id)
      return [] unless @document.reachable.include?(id)

      @document.nodes.map(&:id).uniq
        .reject { |other| other == id || @document.reachable(without: other).include?(id) }
    end

    def routing_values(id)
      named = step(id)
      return [] unless named && step_type(named)&.routes?

      step_type(named).outputs.flat_map { |output| values_taken(output, named) }.map { |value| value["value"].to_s }
    end

    def values_taken(output, node)
      return output.values_for(node) unless output.from

      values_out_of(node.config[output.from.to_s])
    end

    def values_of(id, output_name)
      named = step(id)
      return [] unless named && output_name.present?

      step_type(named)&.values_of(output_name, named).to_a
    end

    def outputs_of(id)
      named = step(id)
      return [] unless named

      declared = step_type(named)&.outputs_for(named).to_a.map { |output| { "value" => output.name.to_s, "label" => output.label } }
      records_a_value?(named) ? declared + CompletedAt.outputs : declared
    end

    def plain_value_is?(id, output_name)
      named = step(id)
      type = step_type(named)
      return true if type.nil? || type.outputs_for(named).empty?

      type.outputs.one? && type.outputs.first.name.to_s == output_name.to_s
    end

    def values_out_of(id)
      named = step(id)
      return [] unless named

      step_type(named)&.outputs.to_a.flat_map { |output| output.values_for(named) }
    end

    def requirements(id)
      node = step(id)
      step_type(node)&.settings&.requirements_for(node.config).to_a
    end

    def item_value(key, state)
      visit = VisitKey.parse(key)
      box = holder_of(visit.step)
      items_of(box, latest_values(state))[visit.item - 1] if box && visit.item
    end

    def list_of_items(key)
      box = holder_of(key)
      step_type(box).list_named_by(box).split(".", 2) if box
    end

    def items_ended(id, state)
      box = step(id)
      problem = list_problem(box, latest_values(state))
      return { "result" => "failed", "reason" => problem, "items" => [], "passed" => 0, "failed" => 0 } if problem

      pass = VisitKey.parse(id).visit
      ended = items_of(box, latest_values(state)).each_index.map { |index| item_values(box, index + 1, pass, state) }.reject(&:empty?)
      failed = ended.count { |values| values.any? { |held, value| failed?(step(held), state.merge(held => value), {}) } }

      { "result" => failed.zero? ? "passed" : "failed", "items" => ended, "passed" => ended.size - failed, "failed" => failed }
    end

    def repeats?(node)
      step_type(node)&.repeats_held_steps? || false
    end

    def repeats_held_steps?
      steps.any? { |node| repeats?(node) }
    end

    def holder_of(key)
      steps.find { |node| repeats?(node) && Array(node.config["holds"]).include?(VisitKey.parse(key).step) }
    end

    def next_step(state, times = {})
      walk(state, times)[1]
    end

    def step_after_last(visits)
      state = visits.state
      return if state.empty? || steps.any? { |node| repeats?(node) }

      last = step(visits.last_key)
      following = last && successor(last, visits.routing_state, visits.latest_completed_at, visits.stored_runs(last.id))
      following = past_routing_steps(following, visits) if loop_cannot_stop_after?(last)
      return unless following

      count = visits.run_count(following.id)
      return if count.positive? && !((visits.stored_runs(following.id) || state.key?(visit_key(following.id, count))) && loop_cannot_stop_after?(last))

      key = visit_key(following.id, count + 1)
      following.with(id: key) if pending?(following, key, state)
    end

    def held_step_after_last(visits)
      last = visits.last_key && VisitKey.parse(visits.last_key)
      box = last&.item && holder_of(last.step)
      return unless box && concurrency_of(box) == 1
      return held_step_in_same_item(box, last) unless leaves_box_after?(box, last.step)
      return if stops_on_failure?(box) && failed?(step(last.step), visits.routing_state, {})

      listed = listed_in(box, visits)
      return unless listed.is_a?(Array) && last.item <= listed.size && listed.size <= item_limit_of(box)
      return @document.node(@document.edges_from(last.step).first.to) if last.item == listed.size

      first = first_held(box)
      first.with(id: VisitKey.new(step: first.id, item: last.item + 1).to_s)
    end

    def box_ended_after_last(visits)
      last = visits.last_key && VisitKey.parse(visits.last_key)
      box = last&.item && holder_of(last.step)
      return unless box && concurrency_of(box) == 1 && leaves_box_after?(box, last.step)

      listed = listed_in(box, visits)
      return unless listed.is_a?(Array) && last.item == listed.size && listed.size <= item_limit_of(box)

      box.with(id: VisitKey.new(step: box.id, visit: last.pass).to_s)
    end

    def held_step_in_same_item(box, last)
      leaving = @document.edges_from(last.step)
      return unless leaving.size == 1 && leaving.first.on.blank? && Array(box.config["holds"]).include?(leaving.first.to)

      following = @document.node(leaving.first.to)
      following.with(id: VisitKey.new(step: following.id, item: last.item).to_s)
    end

    def loops_after_last?(visits)
      counted_loop_after_last(visits, ->(id) { visits.run_count(id).positive? }).present?
    end

    def ends_after_last?(visits)
      ended = end_after_last(visits)
      (ended.present? && @document.edges_from(ended.id).none?) || dead_end_after_last?(visits)
    end

    def reaches_its_end_after_last?(visits)
      return false unless ends_after_last?(visits)

      loop_cannot_stop_after?(step(visits.last_key)) || false
    end

    def ready_steps(state, times = {})
      walk(state, times)[3].to_a
    end

    def output(state, times = {}, visits = nil)
      ended_setting(state, times, "output", visits)
    end

    def end_mark(state, times = {}, visits = nil)
      ended_setting(state, times, "mark", visits)
    end

    def ended_at_end?(state, times = {}, visits = nil)
      return false if visits && loop_stopped_after_last(visits)
      return true if visits && end_after_last(visits)

      ended = nil
      _recorded, waiting, = walk(state, times) { |cursor| ended = cursor }

      waiting.nil? && step_type(ended)&.ends_here? || false
    end

    def stopped_on_loop(state, times = {}, visits = nil)
      (visits && loop_stopped_after_last(visits)) || walk(state, times)[2]
    end

    def state_on_path(state, times = {})
      state.slice(*walk(state, times).first)
    end

    def questions_left(state)
      cursor = next_step(state) && step(next_step(state).id)
      left = 0
      visits = Hash.new(0)
      while cursor && decided?(cursor, state) && visits[cursor.id].zero?
        visits[cursor.id] += 1
        left += 1 if step_type(cursor)&.awaits_input?
        cursor = successor(cursor, state)
      end
      left
    end

    private

    def leaves_box_after?(box, id)
      held = Array(box.config["holds"])
      leaving = @document.edges_from(id)
      leaving.any? && leaving.none? { |edge| held.include?(edge.to) }
    end

    def listed_in(box, visits)
      step_id, output = step_type(box).list_named_by(box).split(".", 2)
      key = visits.latest_key(step_id)
      listed = key && visits.value_at(key)
      listed.is_a?(Hash) && output ? listed[output] : listed
    end

    def end_after_last(visits)
      following = step_following_last(visits)
      following if following && step_type(following)&.ends_here?
    end

    def dead_end_after_last?(visits)
      last = visits.state.empty? ? nil : step(visits.last_key)
      !last.nil? && steps.none? { |node| repeats?(node) } && step_following_last(visits).nil?
    end

    def step_following_last(visits)
      return if visits.state.empty? || steps.any? { |node| repeats?(node) }

      last = step(visits.last_key)
      following = last && successor(last, visits.routing_state, visits.latest_completed_at, visits.stored_runs(last.id))
      past_routing_steps(following, visits)
    end

    def loop_cannot_stop_after?(last)
      step_type(last)&.awaits_input? || every_loop_waits_for_an_answer?
    end

    def every_loop_waits_for_an_answer?
      @every_loop_waits_for_an_answer = !loop_without_an_answer? if @every_loop_waits_for_an_answer.nil?
      @every_loop_waits_for_an_answer
    end

    def loop_without_an_answer?
      unanswered = steps.reject { |node| step_type(node)&.awaits_input? }
      return true if unanswered.any? { |node| step_type(node)&.may_come_back? }

      ids = unanswered.map(&:id)
      loop_among?(@document.edges.select { |edge| ids.include?(edge.from) && ids.include?(edge.to) })
    end

    def loop_among?(edges)
      loop do
        entered = edges.map(&:to)
        kept = edges.select { |edge| entered.include?(edge.from) }
        return kept.any? if kept.size == edges.size

        edges = kept
      end
    end

    def past_routing_steps(following, visits)
      state = visits.state
      steps.size.times do
        break unless following && !state.key?(following.id) && step_type(following)&.routes? && !pending?(following, following.id, state)

        following = successor(following, visits.routing_state, visits.latest_completed_at)
      end
      following
    end

    def counted_loop_after_last(visits, ran_before, through_routing: false)
      state = visits.state
      return if state.empty? || steps.any? { |node| repeats?(node) || step_type(node)&.awaits_input? }

      last = step(visits.last_key)
      following = last && successor(last, visits.routing_state, visits.latest_completed_at, visits.stored_runs(last.id))
      following = past_routing_steps(following, visits) if through_routing
      following.id if following && following.id != last.id && ran_before.call(following.id)
    end

    def loop_stopped_after_last(visits, through_routing: false)
      counted_loop_after_last(visits, ->(id) { visits.state.key?(id) || visits.stored_runs(id).to_i > 1 }, through_routing: through_routing)
    end

    def ended_setting(state, times, name, visits)
      return if visits && loop_stopped_after_last(visits, through_routing: true)

      ended = visits && end_after_last(visits)
      walk(state, times) { |cursor| ended = cursor } unless ended

      ended.config[name].presence if step_type(ended)&.ends_here?
    end

    def walk(state, times = {})
      recorded = []
      latest = {}
      latest_times = {}
      visits = Hash.new(0)
      answers_at_visit = {}
      answered = 0
      cursor = entry
      reaching = Reaching.new(self, state, recorded)

      while cursor
        return [ recorded, nil, cursor.id ] if visits[cursor.id].positive? && answers_at_visit[cursor.id] == answered

        yield cursor if block_given?
        visits[cursor.id] += 1
        answers_at_visit[cursor.id] = answered
        key = visit_key(cursor.id, visits[cursor.id])
        items = repeats?(cursor) ? walk_items(cursor, visits[cursor.id], state, times, Path.new(recorded, latest, latest_times)) : ItemsWalk.new([], nil, nil)
        return [ recorded, items.ready.first, nil, items.ready ] if items.ready.any? && !state.key?(key)
        if pending?(cursor, key, state)
          return [ recorded, cursor.with(id: key), nil, [ cursor.with(id: key) ] ] unless repeats?(cursor) && items.problem.nil? && items.stopped_at.nil?

          beyond = walk(state.merge(key => true), times)
          return [ recorded, beyond[1], beyond[2], [ cursor.with(id: key) ] ]
        end

        if state.key?(key)
          recorded << key
          latest[cursor.id] = state[key]
          latest_times[cursor.id] = times[key] if times.key?(key)
          answered += 1 if step_type(cursor)&.awaits_input?
        end
        cursor = repeats?(cursor) ? box_exit(cursor, items) : successor(cursor, reaching.with(latest), latest_times)
      end

      [ recorded, nil ]
    end

    def walk_items(box, pass, state, times, path)
      walked = items_of(box, path.latest).each_index.map { |index| walk_item(box, VisitKey.new(step: box.id, item: index + 1, pass: pass), state, times, path) }
      stopped_at = walked.find(&:failed_at)&.failed_at if stops_on_failure?(box)
      ready = walked.select(&:held).select { |item| item.started || !stopped_at }.first(concurrency_of(box)).map(&:held)

      ItemsWalk.new(ready, stopped_at, list_problem(box, path.latest))
    end

    def stops_on_failure?(box)
      box.config["on_item_failure"].to_s == "stop"
    end

    def concurrency_of(box)
      [ box.config["concurrency"].to_i, 1 ].max
    end

    def walk_item(box, item, state, times, path)
      visits = Hash.new(0)
      recorded_at_visit = {}
      cursor = first_held(box)

      started = false

      while cursor && held_by?(box, cursor)
        return ItemWalk.new(nil, nil, started) if visits[cursor.id].positive? && recorded_at_visit[cursor.id] == path.recorded.size

        visits[cursor.id] += 1
        recorded_at_visit[cursor.id] = path.recorded.size
        key = item.with(step: cursor.id, visit: visits[cursor.id]).to_s
        return ItemWalk.new(cursor.with(id: key), nil, started) if pending?(cursor, key, state)

        if state.key?(key)
          started = true
          path.recorded << key
          path.latest[cursor.id] = state[key]
          path.latest_times[cursor.id] = times[key] if times.key?(key)
        end
        routed = reached(state, path.recorded).merge(path.latest)
        return ItemWalk.new(nil, cursor, started) if failed?(cursor, routed, path.latest_times)

        cursor = successor(cursor, routed, path.latest_times)
      end
      ItemWalk.new(nil, nil, started)
    end

    def failed?(node, state, times)
      step_type(node)&.route(node, state, times).to_s == "failed"
    end

    def items_of(box, latest)
      list_problem(box, latest) ? [] : listed_value(box, latest)
    end

    def listed_value(box, latest)
      step_id, output = step_type(box).list_named_by(box).split(".", 2)
      listed = latest[step_id]
      listed.is_a?(Hash) && output ? listed[output] : listed
    end

    def list_problem(box, latest)
      named = step_type(box).list_named_by(box)
      step_id, output = named.split(".", 2)
      listed = listed_value(box, latest)
      return "The step #{step_id} recorded no value#{" under #{output}" if output}." if listed.nil?

      return "The list #{named} is #{kind_of_value(listed)}, not a list." unless listed.is_a?(Array)

      "The list #{named} holds #{listed.size} items, more than the limit of #{item_limit_of(box)}." if listed.size > item_limit_of(box)
    end

    def item_limit_of(box)
      box.config["item_limit"].presence&.to_i || ForEach::ITEM_LIMIT
    end

    def kind_of_value(value)
      case value
      when String then "text"
      when Numeric then "a number"
      when Hash then "a hash"
      else "true or false"
      end
    end

    def latest_values(state)
      VisitKey.latest_values(state)
    end

    def item_values(box, item, pass, state)
      visits = state.keys.map { |key| VisitKey.parse(key) }.select { |visit| visit.item == item && visit.pass == pass }
      Array(box.config["holds"]).filter_map do |held|
        latest = visits.select { |visit| visit.step == held }.max_by(&:visit)
        [ held, state[latest.to_s] ] if latest
      end.to_h
    end

    def held_by?(box, node)
      Array(box.config["holds"]).include?(node.id)
    end

    def first_held(box)
      entering = @document.edges_from(box.id).first
      entering && @document.node(entering.to)
    end

    def box_exit(box, items)
      held = Array(box.config["holds"])
      leaving = @document.edges.select { |edge| held.include?(edge.from) && !held.include?(edge.to) }.find do |edge|
        next edge.from == items.stopped_at.id && edge.on.to_s == "failed" if items.stopped_at

        items.problem ? edge.on.to_s == "failed" : edge.on.to_s != "failed"
      end
      leaving && @document.node(leaving.to)
    end

    class Reaching
      def initialize(digest, state, recorded)
        @all = state.to_h
        @recorded = recorded
        @synced = 0
        @reached = @all.reject { |key, _value| digest.step(key) }
      end

      def with(latest)
        @recorded[@synced..].each { |key| @reached[key] = @all[key] if @all.key?(key) }
        @synced = @recorded.size
        @reached.update(latest)
      end
    end

    def reached(state, recorded)
      state.reject { |key, _value| step(key) && !recorded.include?(key) }
    end

    def records_a_value?(node)
      type = step_type(node)
      type.present? && (type.awaits_input? || type.acts? || type.waits?)
    end

    def decided?(node, state)
      return true unless step_type(node)&.routes?

      step_type(node).settings.naming_steps.all? { |setting| state.key?(node.config[setting.to_s].to_s) }
    end

    def visit_key(id, visit)
      visit == 1 ? id : "#{id}@#{visit}"
    end

    def pending?(node, key, state)
      return false if state.key?(key)

      step_type(node)&.awaits_input? || acts?(node) || step_type(node)&.waits? || repeats?(node)
    end

    def acts?(node)
      step_type(node)&.acts? || false
    end

    def successor(node, state, times = {}, runs = nil)
      return node if step_type(node)&.comes_back?(node, state, runs)

      leaving = @document.edges_from(node.id)
      port = step_type(node)&.route(node, state, times)
      taken = port.nil? ? leaving.first : leaving.find { |edge| edge.on.to_s == port.to_s }

      taken && @document.node(taken.to)
    end

    def step_type(node)
      @registry.fetch(node.type) if node && @registry.registered?(node.type)
    end
  end
end
