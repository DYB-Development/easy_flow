module EasyFlow
  class Document
    def initialize(document, registry: EasyFlow.registry)
      @document = document
      @registry = registry
    end

    def nodes
      @nodes ||= Array(@document["nodes"]).map { |node| Node.new(id: node["id"], type: node["type"], config: node.except("id", "type")) }
    end

    def edges
      Array(@document["edges"]).map { |edge| Edge.new(from: edge["from"], to: edge["to"], on: edge["on"]) }
    end

    def entry
      beginnings.first
    end

    def beginnings
      nodes.select { |node| begins_here?(node) }.map(&:id)
    end

    def begins_here?(node)
      @registry.registered?(node.type) && @registry.fetch(node.type).begins_here?
    end

    def holds_steps?(node)
      node.present? && @registry.registered?(node.type) && @registry.fetch(node.type).holds_steps?
    end

    def node(id)
      @nodes_by_id ||= nodes.reverse.to_h { |node| [ node.id, node ] }
      @nodes_by_id[id.to_s.split("@").first]
    end

    def edges_from(id)
      edges.select { |edge| edge.from == id }
    end

    def reachable(without: nil)
      found = []
      frontier = [ entry ]

      while (id = frontier.shift)
        next if found.include?(id) || id == without

        found << id
        frontier.concat(edges_from(id).map(&:to))
      end

      found
    end

    def unconnected
      return [] unless entry

      nodes.map(&:id).uniq - reachable - beginnings
    end

    def to_h
      @document
    end

    def insert(node, on:, leaving: nil)
      source, target = on
      replaced = raw_edges.find { |edge| edge["from"] == source && edge["to"] == target }
      bridged = [ { "from" => source, "to" => node["id"], "on" => replaced&.fetch("on", nil) }.compact,
                  { "from" => node["id"], "to" => target, "on" => leaving }.compact ]

      with(nodes: raw_nodes + [ node ], edges: (raw_edges - [ replaced ]) + bridged)
    end

    def add(node)
      with(nodes: raw_nodes + [ node ], edges: raw_edges)
    end

    def connect(from:, to:, on: nil)
      with(nodes: raw_nodes, edges: raw_edges + [ { "from" => from, "to" => to, "on" => on }.compact ])
    end

    def disconnect(from:, to:)
      with(nodes: raw_nodes, edges: raw_edges.reject { |edge| edge["from"] == from && edge["to"] == to })
    end

    def move(id, on:, leaving: nil)
      step = raw_nodes.find { |node| node["id"] == id }
      return self unless step

      detach(id, raw_nodes).insert(step, on: on, leaving: leaving)
    end

    def configure(id, config)
      reconfigured = raw_nodes.map do |node|
        node["id"] == id ? node.slice("id", "type", "holds").merge(config.except("holds")) : node
      end

      with(nodes: reconfigured, edges: raw_edges)
    end

    def group(id, into:)
      raise InvalidEdit, "#{into} cannot hold steps" if into && (into == id || !holds_steps?(node(into)))
      raise InvalidEdit, "#{id} is a group step and cannot go inside another group step" if into && holds_steps?(node(id))

      regrouped = released(id).map do |node|
        node["id"] == into ? node.merge("holds" => Array(node["holds"]) + [ id ]) : node
      end

      with(nodes: regrouped, edges: raw_edges)
    end

    def rewire(from:, to:, target:)
      rewritten = raw_edges.map do |edge|
        edge["from"] == from && edge["to"] == to ? edge.merge("to" => target) : edge
      end

      with(nodes: raw_nodes, edges: rewritten)
    end

    def remove(id)
      detach(id, released(id))
    end

    def without(ids)
      Document.new(@document.merge("nodes" => raw_nodes.reject { |node| ids.include?(node["id"]) },
        "edges" => raw_edges.reject { |edge| ids.include?(edge["from"]) || ids.include?(edge["to"]) }), registry: @registry)
    end

    private

    def detach(id, nodes)
      incoming = raw_edges.select { |edge| edge["to"] == id }
      outgoing = raw_edges.select { |edge| edge["from"] == id }

      with(nodes: nodes.reject { |node| node["id"] == id },
           edges: (raw_edges - incoming - outgoing) + bridges(incoming, outgoing))
    end

    def released(id)
      raw_nodes.map { |node| node.key?("holds") ? node.merge("holds" => node["holds"] - [ id ]) : node }
    end

    def bridges(incoming, outgoing)
      incoming.product(outgoing).map do |arriving, leaving|
        { "from" => arriving["from"], "to" => leaving["to"], "on" => arriving["on"] }.compact
      end
    end

    def raw_nodes
      Array(@document["nodes"])
    end

    def raw_edges
      Array(@document["edges"])
    end

    def with(nodes:, edges:)
      Document.new(@document.merge("nodes" => nodes, "edges" => edges), registry: @registry).tap do |edited|
        broken = Validator.new(edited, registry: @registry).malformations
        raise InvalidEdit, broken.map { |violation| ViolationSentence.new(edited, registry: @registry).of(violation) }.join(" ") if broken.any?
      end
    end
  end
end
