require "test_helper"

module EasyFlow
  class CanvasTest < ActiveSupport::TestCase
    def registry
      Registry.new.tap do |built|
        built.register(StepType.define(:ask) do
          step_name "Ask"
          output :answer, values: ->(node) { Array(node.config["options"]) }
          setting :text, type: :string, explanation: "Shown to the visitor."
          setting(:options, type: :list) { setting :value, type: :string; setting :weight, type: :integer, explanation: "Counts toward the score." }
          names_by :text
          summarizes_by { |node| "#{Array(node.config['options']).size} options" }
          shows_values("Inputs") { |node| { "text" => "#{node.id}.text" } }
          shows_code("Schemas") { |node| { "input_schema" => "{text: #{node.id}}" } }
          links_to { |node| [ { label: "Open agent", address: "/agents/#{node.id}" } ] }
        end)
        built.register(StepType.define(:switch) do
          step_name "Switch"
          setting :step, type: :previous_step
          output :choice, from: :step
          route { |node, state| state[node.config["step"]] }
        end)
        built.register(StepType.define(:stop) { step_name "End"; ends_here })
        built.register(StepType.define(:go) { step_name "Start"; begins_here })
        built.register(StepType.define(:branch) do
          step_name "Branch"
          setting :step, type: :previous_step
          setting :output, outputs_of: :step
          setting :answer, from: :output
          output :result, type: :boolean, values: [ true, false ]
          route { |_node, _state| true }
        end)
      end
    end

    def canvas(document)
      Canvas.new(Document.new(flowing(document)), registry: registry).to_h
    end

    def flow
      { "entry" => "a",
        "nodes" => [ { "id" => "a", "type" => "ask", "text" => "Budget?" }, { "id" => "b", "type" => "branch" } ],
        "edges" => [ { "from" => "a", "to" => "b" } ] }
    end

    def switching
      { "entry" => "a",
        "nodes" => [ { "id" => "a", "type" => "ask", "options" => [ { "value" => "high" }, { "value" => "low" } ] },
                     { "id" => "s", "type" => "switch", "step" => "a" } ],
        "edges" => [ { "from" => "a", "to" => "s" } ] }
    end

    def picking
      { "entry" => "a",
        "nodes" => [ { "id" => "a", "type" => "ask", "text" => "Budget?", "options" => [ { "value" => "high" } ] },
                     { "id" => "b", "type" => "branch", "step" => "a", "output" => "answer" } ],
        "edges" => [ { "from" => "a", "to" => "b" } ] }
    end

    def side_by_side
      { "entry" => "a",
        "nodes" => [ { "id" => "a", "type" => "ask" }, { "id" => "b", "type" => "ask" }, { "id" => "c", "type" => "ask" } ],
        "edges" => [ { "from" => "a", "to" => "b" }, { "from" => "a", "to" => "c" }, { "from" => "b", "to" => "c" } ] }
    end

    test "carries the address of a step's picture so the canvas can show it" do
      store = Object.new
      store.define_singleton_method(:url_of) { |reference| "/pictures/#{reference}" }
      stored_with, EasyFlow.picture_store = EasyFlow.picture_store, store

      drawn = canvas("entry" => "a", "nodes" => [ { "id" => "a", "type" => "ask", "text" => "Budget?", "picture" => "picture-1" } ], "edges" => [])

      assert_equal "/pictures/picture-1", drawn["nodes"].find { |node| node["id"] == "a" }["picture_url"]
    ensure
      EasyFlow.picture_store = stored_with
    end

    test "carries the name of a step's type" do
      drawn = canvas("entry" => "a", "nodes" => [ { "id" => "a", "type" => "ask", "text" => "Budget?" } ], "edges" => [])

      assert_equal "Ask", drawn["nodes"].find { |node| node["id"] == "a" }["type_name"]
    end

    test "carries the settings of a step type in the flow that the host does not offer" do
      host = Host.new(:alembic)
      host.offers = %i[switch]

      drawn = Canvas.new(Document.new(flowing("entry" => "a", "nodes" => [ { "id" => "a", "type" => "ask", "text" => "Budget?" } ], "edges" => [])), registry: registry, host: host).to_h

      assert_includes drawn["unoffered"].find { |entry| entry["type"] == "ask" }["fields"].keys, "text"
    end

    test "gives every node a row and a column" do
      placed = canvas(flow)["nodes"].map { |node| node.values_at("row", "column") }

      assert(placed.all? { |row, column| row.is_a?(Integer) && column.is_a?(Integer) })
    end

    test "labels a node from the field its type says names it" do
      assert_equal "Budget?", canvas(flow)["nodes"].find { |node| node["id"] == "a" }["label"]
    end

    test "gives a node the summary its type works out from its settings" do
      assert_equal "2 options", canvas(switching)["nodes"].find { |node| node["id"] == "a" }["summary"]
    end

    test "gives a node the values its type shows under a heading" do
      assert_equal({ "heading" => "Inputs", "columns" => false, "values" => [ { "label" => "text", "value" => "a.text" } ] },
        canvas(switching)["nodes"].find { |node| node["id"] == "a" }["details"].first)
    end

    test "gives a node the code its type shows, each block under the line that opens it" do
      assert_equal({ "heading" => "Schemas", "code" => [ { "summary" => "input_schema", "code" => "{text: a}" } ] },
        canvas(switching)["nodes"].find { |node| node["id"] == "a" }["details"].last)
    end

    test "gives a node the links its type offers" do
      assert_equal [ { "label" => "Open agent", "address" => "/agents/a" } ], canvas(switching)["nodes"].find { |node| node["id"] == "a" }["links"]
    end

    def faulty(type)
      broken = Registry.new.tap do |built|
        built.register(StepType.define(:broken_summary) { summarizes_by { |_node| raise "the summary broke" } })
        built.register(StepType.define(:broken_details) { shows_values("Inputs") { |_node| raise "the details broke" } })
        built.register(StepType.define(:broken_links) { links_to { |_node| raise "the links broke" } })
      end

      Canvas.new(Document.new(flowing("entry" => "a", "nodes" => [ { "id" => "a", "type" => type } ], "edges" => [])), registry: broken)
        .to_h["nodes"].find { |node| node["id"] == "a" }
    end

    test "draws a step whose type's summary raises an error without a summary" do
      assert_nil faulty("broken_summary")["summary"]
    end

    test "draws a step whose type's details raise an error without details" do
      assert_equal [], faulty("broken_details")["details"]
    end

    test "draws a step whose type's links raise an error without links" do
      assert_equal [], faulty("broken_links")["links"]
    end

    test "writes the error a step type's summary raised to the log" do
      written = StringIO.new
      logged_with, Rails.logger = Rails.logger, ActiveSupport::Logger.new(written)

      faulty("broken_summary")

      assert_includes written.string, "the summary broke"
    ensure
      Rails.logger = logged_with
    end

    test "lists an error row for each problem, naming its step and saying what is wrong" do
      assert_equal({ "level" => "error", "node" => "b", "sentence" => "Branch needs a value for Step. Set it in the step's settings." }, canvas(flow)["checks"].first)
    end

    test "falls back to the node id when its type names no field" do
      assert_equal "b", canvas(flow)["nodes"].find { |node| node["id"] == "b" }["label"]
    end

    test "carries every registered step type as a palette entry" do
      assert_equal [ "Ask", "Switch", "End", "Branch" ], canvas(flow)["palette"].map { |entry| entry["label"] }
    end

    test "carries what a palette entry's record field holds" do
      entry = canvas(flow)["palette"].first

      assert_equal({ "options" => { "value" => "string", "weight" => "integer" } }, entry["records"])
    end

    test "carries a palette entry's declared fields" do
      assert_equal("string", canvas(flow)["palette"].first["fields"]["text"])
    end

    def routed(document, from, to)
      canvas(document)["edges"].find { |edge| edge["source"] == from && edge["target"] == to }
    end

    def branching_flow
      { "entry" => "a",
        "nodes" => [ { "id" => "a", "type" => "branch" }, { "id" => "l", "type" => "ask" },
                     { "id" => "r", "type" => "ask" }, { "id" => "end", "type" => "ask" } ],
        "edges" => [ { "from" => "a", "to" => "l", "on" => true }, { "from" => "a", "to" => "r", "on" => false },
                     { "from" => "l", "to" => "end" }, { "from" => "r", "to" => "end" } ] }
    end

    test "a step leading to the one below it goes straight down" do
      edge = routed(flow, "a", "b")

      assert_equal [ "bottom", "top", "straight" ], edge.values_at("leaves", "enters", "route")
    end

    test "a branch leaves the bottom for each of its targets" do
      leaving = [ routed(branching_flow, "a", "l"), routed(branching_flow, "a", "r") ]

      assert_equal [ "bottom", "bottom" ], leaving.map { |edge| edge["leaves"] }
    end

    test "a branch lanes across into the top of its target" do
      assert_equal [ "top", "lane" ], routed(branching_flow, "a", "l").values_at("enters", "route")
    end

    test "a step merging across into a shared step takes the lane between rows" do
      assert_equal [ "bottom", "top", "lane" ], routed(branching_flow, "r", "end").values_at("leaves", "enters", "route")
    end

    test "a step rejoining one beside it goes straight across" do
      rejoining = { "entry" => "a",
                    "nodes" => [ { "id" => "a", "type" => "branch" }, { "id" => "l", "type" => "ask" }, { "id" => "r", "type" => "ask" } ],
                    "edges" => [ { "from" => "a", "to" => "l", "on" => "yes" }, { "from" => "a", "to" => "r", "on" => "no" },
                                 { "from" => "r", "to" => "l" } ] }

      assert_equal [ "left", "right", "straight" ], routed(rejoining, "r", "l").values_at("leaves", "enters", "route")
    end

    test "a step looping back up detours around" do
      looping = { "entry" => "a",
                  "nodes" => [ { "id" => "a", "type" => "ask" }, { "id" => "b", "type" => "ask" } ],
                  "edges" => [ { "from" => "a", "to" => "b" }, { "from" => "b", "to" => "a" } ] }

      assert_equal "detour", routed(looping, "b", "a")["route"]
    end

    test "carries the document's edges" do
      assert_equal [ [ "start", "a" ], [ "a", "b" ] ],
        canvas(flow)["edges"].reject { |edge| edge["placeholder"] }.map { |edge| [ edge["source"], edge["target"] ] }
    end

    test "carries a setting's explanation in the palette" do
      assert_equal({ "text" => "Shown to the visitor." }, canvas(flow)["palette"].find { |entry| entry["type"] == "ask" }["explanations"])
    end

    test "carries the explanation of a setting inside a list in the palette" do
      assert_equal({ "options" => { "weight" => "Counts toward the score." } }, canvas(flow)["palette"].find { |entry| entry["type"] == "ask" }["record_explanations"])
    end

    test "offers no mark on an End when its host asks for none" do
      palette = Canvas.new(Document.new(flowing(flow)), host: Host.new(:alembic)).to_h["palette"]

      assert_not_includes palette.find { |entry| entry["type"] == "terminal" }["fields"].keys, "mark"
    end

    test "keeps a setting's own explanation when its host explains only another setting" do
      host = Host.new(:alembic)
      host.setting_explanations = { ask: { "options.weight" => "Points for this answer." } }
      palette = Canvas.new(Document.new(flowing(flow)), registry: registry, host: host).to_h["palette"]

      assert_equal({ "text" => "Shown to the visitor." }, palette.find { |entry| entry["type"] == "ask" }["explanations"])
    end

    test "keeps a list entry's own explanation when its host explains only another setting" do
      host = Host.new(:alembic)
      host.setting_explanations = { ask: { text: "Read aloud to the player." } }
      palette = Canvas.new(Document.new(flowing(flow)), registry: registry, host: host).to_h["palette"]

      assert_equal({ "options" => { "weight" => "Counts toward the score." } }, palette.find { |entry| entry["type"] == "ask" }["record_explanations"])
    end

    test "carries the violations the document has" do
      stranded = flow.merge("nodes" => flow["nodes"] + [ { "id" => "loose", "type" => "ask" } ])

      assert_includes canvas(stranded)["violations"].map { |violation| violation["node"] }, "loose"
    end

    test "carries each violation's sentence beside its problem" do
      stranded = flow.merge("nodes" => flow["nodes"] + [ { "id" => "loose", "type" => "ask" } ])

      assert_includes canvas(stranded)["violations"].map { |violation| violation["sentence"] }, "Ask is not connected to the flow. Connect a step to it, or delete it."
    end

    test "offers a step-naming setting the steps that come before that node" do
      assert_includes canvas(flow)["nodes"].find { |node| node["id"] == "b" }["choices"]["step"], { "value" => "a", "label" => "Budget?" }
    end

    test "offers a step-of-a-type setting every step of that type in the flow, including steps after it" do
      signing = { "entry" => "a",
                  "nodes" => [ { "id" => "a", "type" => "ask", "text" => "Budget?" }, { "id" => "s", "type" => "sign_off" },
                               { "id" => "d", "type" => "ask", "text" => "Demo?" } ],
                  "edges" => [ { "from" => "a", "to" => "s" }, { "from" => "s", "to" => "d" } ] }

      signing_registry = registry.tap { |built| built.register(StepType.define(:sign_off) { setting :demo, steps_of: :ask }) }
      drawn = Canvas.new(Document.new(flowing(signing)), registry: signing_registry).to_h

      assert_equal [ { "value" => "a", "label" => "Budget?" }, { "value" => "d", "label" => "Demo?" } ],
        drawn["nodes"].find { |node| node["id"] == "s" }["choices"]["demo"]
    end

    test "offers a drawing setting the values the step it names outputs" do
      assert_equal [ { "value" => "high" } ], canvas(picking)["nodes"].find { |node| node["id"] == "b" }["choices"]["answer"]
    end

    test "gives a switching node a placeholder for each value the step it names outputs" do
      gaps = canvas(switching)["nodes"].select { |node| node["placeholder"] }

      assert_equal [ "high", "low" ], gaps.map { |node| node["label"] }
    end

    test "offers an output-naming setting the outputs of the step it reads" do
      assert_equal [ { "value" => "answer", "label" => "Answer" } ],
        canvas(picking)["nodes"].find { |node| node["id"] == "b" }["choices"]["output"]
    end

    test "says of a node that the flow ends there" do
      document = { "entry" => "a",
                   "nodes" => [ { "id" => "a", "type" => "ask" }, { "id" => "z", "type" => "stop" } ],
                   "edges" => [ { "from" => "a", "to" => "z" } ] }

      assert canvas(document)["nodes"].last["ends_here"]
    end

    test "gives an End node the mark set in its settings" do
      document = { "entry" => "a",
                   "nodes" => [ { "id" => "a", "type" => "ask" }, { "id" => "z", "type" => "stop", "mark" => "published" } ],
                   "edges" => [ { "from" => "a", "to" => "z" } ] }

      assert_equal "published", canvas(document)["nodes"].last["mark"]
    end

    test "offers no way to add a second beginning" do
      document = { "nodes" => [ { "id" => "a", "type" => "ask" }, { "id" => "z", "type" => "stop" } ],
                   "edges" => [ { "from" => "a", "to" => "z" } ] }

      assert_equal [ "Ask", "Switch", "End", "Branch" ], canvas(document)["palette"].map { |entry| entry["label"] }
    end

    test "says of a node that the flow begins there" do
      document = { "nodes" => [ { "id" => "g", "type" => "go" }, { "id" => "a", "type" => "ask" } ],
                   "edges" => [ { "from" => "g", "to" => "a" } ] }

      assert canvas(document)["nodes"].find { |node| node["id"] == "g" }["begins_here"]
    end

    test "says of a node that nothing in the flow leads to it" do
      document = { "nodes" => [ { "id" => "g", "type" => "go" }, { "id" => "a", "type" => "ask" },
                                { "id" => "adrift", "type" => "ask" } ],
                   "edges" => [ { "from" => "g", "to" => "a" } ] }
      built = Document.new(document, registry: registry)

      drawn = Canvas.new(built, registry: registry).to_h["nodes"].reject { |node| node["placeholder"] }

      assert_equal [ false, false, true ], drawn.map { |node| node["loose"] }
    end

    test "draws a placeholder where a result has nowhere to go" do
      document = { "nodes" => [ { "id" => "a", "type" => "ask" }, { "id" => "b", "type" => "branch", "step" => "a" } ],
                   "edges" => [ { "from" => "a", "to" => "b" } ] }
      built = Document.new(document, registry: registry)
      drawn = Canvas.new(built, registry: registry).to_h

      assert_equal [ "true", "false" ], drawn["nodes"].select { |node| node["placeholder"] }.map { |node| node["label"] }
    end

    test "leads to each placeholder from the step whose result it is" do
      document = { "nodes" => [ { "id" => "a", "type" => "ask" }, { "id" => "b", "type" => "branch", "step" => "a" } ],
                   "edges" => [ { "from" => "a", "to" => "b" } ] }
      built = Document.new(document, registry: registry)
      drawn = Canvas.new(built, registry: registry).to_h

      assert_equal [ "b", "b" ], drawn["edges"].select { |edge| edge["placeholder"] }.map { |edge| edge["source"] }
    end

    test "draws a placeholder where a step leads nowhere at all" do
      document = { "nodes" => [ { "id" => "a", "type" => "ask" } ], "edges" => [] }
      built = Document.new(document, registry: registry)
      drawn = Canvas.new(built, registry: registry).to_h

      assert_equal [ "a--" ], drawn["nodes"].select { |node| node["placeholder"] }.map { |node| node["id"] }
    end

    test "draws no placeholder after a step the flow ends at" do
      document = { "nodes" => [ { "id" => "z", "type" => "stop" } ], "edges" => [] }
      built = Document.new(document, registry: registry)
      drawn = Canvas.new(built, registry: registry).to_h

      assert_empty drawn["nodes"].select { |node| node["placeholder"] }
    end

    test "draws no placeholder after a step waiting outside the flow" do
      document = { "nodes" => [ { "id" => "g", "type" => "go" }, { "id" => "adrift", "type" => "ask" } ],
                   "edges" => [] }
      built = Document.new(document, registry: registry)
      gaps = Canvas.new(built, registry: registry).to_h["nodes"].select { |node| node["placeholder"] }

      assert_equal [ "g" ], gaps.map { |node| node["from"] }
    end

    test "labels a connection with the result it leaves on, as words" do
      document = { "nodes" => [ { "id" => "a", "type" => "branch" }, { "id" => "l", "type" => "ask" },
                                { "id" => "r", "type" => "ask" } ],
                   "edges" => [ { "from" => "a", "to" => "l", "on" => true },
                                { "from" => "a", "to" => "r", "on" => false } ] }
      built = Document.new(document, registry: registry)

      labelled = Canvas.new(built, registry: registry).to_h["edges"].filter_map { |edge| edge["label"] }

      assert_equal [ "true", "false" ], labelled
    end

    test "carries the options a palette entry's select looks up" do
      looking_up = Registry.new.tap { |built| built.register(StepType.define(:pick) { setting :size, type: :select, options: -> { %w[small large] } }) }
      entry = Canvas.new(Document.new(flowing(flow)), registry: looking_up).to_h["palette"].find { |held| held["type"] == "pick" }

      assert_equal %w[small large], entry["choices"]["size"]
    end

    test "leaves out of the palette a step type its host does not offer" do
      host = Host.new(:alembic)
      host.offers = %i[ask]
      palette = Canvas.new(Document.new(flowing(flow)), registry: registry, host: host).to_h["palette"]

      assert_not_includes palette.map { |entry| entry["label"] }, "Switch"
    end

    test "keeps the step that ends a flow in the palette whatever its host offers" do
      host = Host.new(:alembic)
      host.offers = %i[ask]
      palette = Canvas.new(Document.new(flowing(flow)), registry: registry, host: host).to_h["palette"]

      assert_includes palette.map { |entry| entry["label"] }, "End"
    end

    test "a step's drawn settings show the value kept on its host record" do
      customer = Customer.create!(name: "Dana")
      keeping = Registry.new.tap do |built|
        built.register(StepType.define(:name_customer) do
          setting :customer, type: :string
          setting :customer_name, type: :string, kept_on: ->(config) { Customer.find_by(id: config["customer"]) }, attribute: :name
        end)
      end

      drawn = Canvas.new(Document.new(flowing("entry" => "a", "nodes" => [ { "id" => "a", "type" => "name_customer", "customer" => customer.id.to_s } ], "edges" => [])), registry: keeping).to_h

      assert_equal "Dana", drawn["nodes"].find { |node| node["id"] == "a" }["config"]["customer_name"]
    end

    test "offers the flows it is given as the choices for a step's flow setting" do
      offering = Registry.new.tap { |built| built.register(StepType.define(:run_flow) { setting :flow, type: :flow }) }
      document = Document.new({ "nodes" => [ { "id" => "inner", "type" => "run_flow" } ], "edges" => [] }, registry: offering)
      onboarding = Definition.create!(host: "dummy", slug: "onboarding", title: "Onboarding")

      drawn = Canvas.new(document, registry: offering, flows: [ onboarding ]).to_h["nodes"].first

      assert_equal [ { "value" => onboarding.id.to_s, "label" => "Onboarding" } ], drawn["choices"]["flow"]
    end

    test "offers the flows it is given as the choices for a step's setting holding several flows" do
      offering = Registry.new.tap { |built| built.register(StepType.define(:run_flows) { setting :flows, type: :flows }) }
      document = Document.new({ "nodes" => [ { "id" => "inner", "type" => "run_flows" } ], "edges" => [] }, registry: offering)
      onboarding = Definition.create!(host: "dummy", slug: "onboarding", title: "Onboarding")

      drawn = Canvas.new(document, registry: offering, flows: [ onboarding ]).to_h["nodes"].first

      assert_equal [ { "value" => onboarding.id.to_s, "label" => "Onboarding" } ], drawn["choices"]["flows"]
    end

    test "marks a step that starts another flow" do
      nesting = Registry.new.tap { |built| built.register(StepType.define(:run_flow) { starts_a_flow }) }
      document = Document.new({ "nodes" => [ { "id" => "inner", "type" => "run_flow" } ], "edges" => [] }, registry: nesting)

      assert Canvas.new(document, registry: nesting).to_h["nodes"].first["starts_a_flow"]
    end

    test "carries the steps a step that holds steps holds" do
      grouping = Registry.new.tap { |built| built.register(StepType.define(:for_each) { holds_steps }); built.register(StepType.define(:ask) { }) }
      document = Document.new({ "nodes" => [ { "id" => "loop", "type" => "for_each", "holds" => [ "write" ] }, { "id" => "write", "type" => "ask" } ],
                                "edges" => [ { "from" => "loop", "to" => "write" } ] }, registry: grouping)

      assert_equal [ "write" ], Canvas.new(document, registry: grouping).to_h["nodes"].first["holds"]
    end

    test "carries no held steps on a step whose type holds none" do
      assert_nil canvas(flow)["nodes"].find { |node| node["id"] == "a" }["holds"]
    end

    test "gives a step that starts another flow the path to that flow's canvas" do
      nesting = Registry.new.tap { |built| built.register(StepType.define(:run_flow) { starts_a_flow; setting :flow, type: :flow }) }
      document = Document.new({ "nodes" => [ { "id" => "inner", "type" => "run_flow", "flow" => "7" } ], "edges" => [] }, registry: nesting)

      drawn = Canvas.new(document, registry: nesting, flow_path: ->(id) { "/flows/#{id}" }).to_h["nodes"].first

      assert_equal "/flows/7", drawn["opens"]
    end

    def joining_registry
      Registry.new.tap do |built|
        built.register(StepType.define(:ask) { step_name "Ask"; awaits_input; output :answer })
        built.register(StepType.define(:joined) do
          step_name "Joined"
          setting(:rows, type: :list) do
            setting :step, type: :previous_step
            setting :output, outputs_of: :step
            setting :comparison, type: :select, options: [ "more than", "less than" ]
          end
        end)
      end
    end

    def joining
      { "entry" => "a", "nodes" => [ { "id" => "a", "type" => "ask" }, { "id" => "b", "type" => "joined", "rows" => [ { "step" => "a" } ] } ],
        "edges" => [ { "from" => "a", "to" => "b" } ] }
    end

    def joined_canvas
      Canvas.new(Document.new(flowing(joining)), registry: joining_registry).to_h
    end

    test "carries the options each select inside a palette entry's records offers" do
      entry = joined_canvas["palette"].find { |palette| palette["type"] == "joined" }

      assert_equal({ "rows" => { "comparison" => [ "more than", "less than" ] } }, entry["record_choices"])
    end

    test "offers the steps before a step to each earlier-step field inside its records" do
      node = joined_canvas["nodes"].find { |drawn| drawn["id"] == "b" }

      assert_equal [ "start", "a" ], node["record_choices"]["rows"]["step"].map { |offered| offered["value"] }
    end

    test "offers each earlier step's outputs, keyed by step, to an output field inside a step's records" do
      node = joined_canvas["nodes"].find { |drawn| drawn["id"] == "b" }

      assert_equal %w[answer completed_hour completed_weekday completed_minute], node["record_choices"]["rows"]["output"]["a"].map { |offered| offered["value"] }
    end

    test "carries which entry field each output field inside a palette entry's records reads its step from" do
      entry = joined_canvas["palette"].find { |palette| palette["type"] == "joined" }

      assert_equal({ "rows" => { "output" => "step" } }, entry["record_outputs_of"])
    end

    def summarized_by(summaries)
      host = Host.new(:alembic)
      host.summaries = summaries
      Canvas.new(Document.new(flowing(switching)), registry: registry, host: host).to_h["nodes"].find { |node| node["id"] == "a" }
    end

    test "gives a node the summary its host sets for its type in place of the type's own" do
      assert_equal "asks 2 things", summarized_by(ask: ->(node) { "asks #{node.config['options'].size} things" })["summary"]
    end

    test "draws a step without a summary when the summary its host sets raises an error" do
      assert_nil summarized_by(ask: ->(_node) { raise "the host's summary broke" })["summary"]
    end

    test "gives a step of one of easy_flow's own types the summary its host sets in place of easy_flow's" do
      host = Host.new(:alembic)
      host.summaries = { wait: ->(node) { "pauses #{node.config['minutes']}m" } }
      document = Document.new(flowing("entry" => "w", "nodes" => [ { "id" => "w", "type" => "wait", "step" => "w", "minutes" => 5 } ], "edges" => []))

      assert_equal "pauses 5m", Canvas.new(document, host: host).to_h["nodes"].find { |node| node["id"] == "w" }["summary"]
    end

    test "gives no summary to a step whose host-written type gives none" do
      assert_nil canvas(flow)["nodes"].find { |node| node["id"] == "b" }["summary"]
    end

    test "gives a step the radio card options its type works out from the step's other settings" do
      aliased = registry.tap do |built|
        built.register(StepType.define(:agent) do
          setting :agent, type: :string
          setting :alias, type: :radio_cards, options: ->(config) { [ { value: "prod", label: "prod of #{config['agent']}" } ] }
        end)
      end
      document = Document.new(flowing("entry" => "g", "nodes" => [ { "id" => "g", "type" => "agent", "agent" => "copy_writer" } ], "edges" => []))

      assert_equal [ { value: "prod", label: "prod of copy_writer" } ], Canvas.new(document, registry: aliased).to_h["nodes"].find { |node| node["id"] == "g" }["choices"]["alias"]
    end

    test "draws a step without its worked-out radio card options when working them out raises an error" do
      broken = Registry.new.tap { |built| built.register(StepType.define(:agent) { setting :alias, type: :radio_cards, options: ->(_config) { raise "the options broke" } }) }
      document = Document.new(flowing("entry" => "g", "nodes" => [ { "id" => "g", "type" => "agent" } ], "edges" => []))

      assert_nil Canvas.new(document, registry: broken).to_h["nodes"].find { |node| node["id"] == "g" }["choices"]["alias"]
    end
  end
end
