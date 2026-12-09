require "test_helper"

module EasyFlow
  class StepTypeTest < ActiveSupport::TestCase
    def node_testing(id)
      Node.new(id: "branch", type: "condition", config: { "answer" => id })
    end

    test "insists on a value for the earlier step it names" do
      step_type = StepType.define(:act) { setting :of, type: :previous_step }

      assert_equal [ :of ], step_type.settings.required
    end

    test "depends on the step its previous step setting names" do
      step_type = StepType.define(:act) { setting :of, type: :previous_step }

      assert_equal [ "earlier" ], step_type.settings.requirements_for({ "of" => "earlier" })
    end

    test "carries the template it declares" do
      step_type = StepType.define(:ask) { drawn_by "flows/steps/tiles" }

      assert_equal "flows/steps/tiles", step_type.drawn_by
    end

    test "carries the display it declares" do
      step_type = StepType.define(:ask) { displays_by { |node| node.config["text"] } }

      assert_equal "Budget?", step_type.display_of(Node.new(id: "a", type: "ask", config: { "text" => "Budget?" }))
    end

    test "hands its display the run when the display asks for it" do
      step_type = StepType.define(:ask) { displays_by { |node, run| "#{node.config['text']} #{run}" } }

      assert_equal "Budget? run 7", step_type.display_of(Node.new(id: "a", type: "ask", config: { "text" => "Budget?" }), "run 7")
    end

    test "carries the behaviour it declares" do
      step_type = StepType.define(:agent) { process { |node, state| { "out" => state["in"] } } }

      assert_equal({ "out" => 1 }, step_type.process(node_testing("a"), { "in" => 1 }))
    end

    test "hands the run to a behaviour that asks for it" do
      step_type = StepType.define(:agent) { process { |_node, _state, run: nil| run.owner_id } }

      assert_equal 7, step_type.process(node_testing("a"), {}, run: Run.new(owner_id: 7))
    end

    test "calls a behaviour that does not ask for the run with the node and the state alone" do
      step_type = StepType.define(:agent) { process(&->(_node, state) { state["in"] }) }

      assert_equal 1, step_type.process(node_testing("a"), { "in" => 1 }, run: Run.new)
    end

    test "contributes nothing when it declares no behaviour" do
      step_type = StepType.define(:agent) { }

      assert_nil step_type.process(node_testing("a"), {})
    end

    test "carries the routing it declares separately from its behaviour" do
      step_type = StepType.define(:branch) do
        route { |node, state| state["ok"] ? :yes : :no }
      end

      assert_equal :no, step_type.route(node_testing("a"), { "ok" => false })
    end

    test "chooses no port when it declares no routing" do
      step_type = StepType.define(:agent) { }

      assert_nil step_type.route(node_testing("a"), {})
    end

    test "depends on nothing when it names no earlier step" do
      step_type = StepType.define(:agent) { }

      assert_empty step_type.settings.requirements_for(node_testing("a").config)
    end

    test "awaits external input when it declares so" do
      step_type = StepType.define(:question) { awaits_input }

      assert_predicate step_type, :awaits_input?
    end

    test "does not await external input by default" do
      step_type = StepType.define(:agent) { }

      assert_not_predicate step_type, :awaits_input?
    end

    test "declares a setting naming a step that comes before it" do
      step_type = StepType.define(:branch) { setting :step, type: :previous_step }

      assert_equal :previous_step, step_type.settings.fields[:step]
    end

    test "declares a setting whose choices come from the step another setting names" do
      step_type = StepType.define(:branch) do
        setting :step, type: :previous_step
        setting :answer, from: :step
      end

      assert_equal :step, step_type.settings.drawn_from[:answer]
    end

    test "declares a named output a later step may read" do
      step_type = StepType.define(:ask) { output :answer, label: "Answer" }

      assert_equal [ :answer ], step_type.outputs.map(&:name)
    end

    test "declares the values an output may take for a given step" do
      step_type = StepType.define(:ask) { output :answer, values: ->(node) { node.config["answers"] } }
      node = Node.new(id: "q", type: "ask", config: { "answers" => [ { "value" => "high" } ] })

      assert_equal [ { "value" => "high" } ], step_type.values_of(:answer, node)
    end

    test "declares the type an output's value takes" do
      step_type = StepType.define(:ask) { output :weight, type: :integer }

      assert_equal :integer, step_type.outputs.first.type
    end

    test "reads a plain output value as a value labelled by itself" do
      step_type = StepType.define(:check) { output :result, type: :boolean, values: [ true, false ] }
      node = Node.new(id: "g", type: "check", config: {})

      assert_equal [ { "value" => true, "label" => "true" }, { "value" => false, "label" => "false" } ],
        step_type.values_of(:result, node)
    end

    test "declares an output drawing its values from the step a setting names" do
      step_type = StepType.define(:switch) { setting :step, type: :previous_step; output :choice, from: :step }

      assert_equal :step, step_type.outputs.first.from
    end

    test "declares a setting it cannot run without" do
      step_type = StepType.define(:branch) { setting :step, type: :string, required: true }

      assert_equal [ :step ], step_type.settings.required
    end

    test "can name an instance from a block over its whole config" do
      step_type = StepType.define(:branch) { names_by { |node| "#{node.config['step']} is #{node.config['answer']}" } }
      node = Node.new(id: "b", type: "branch", config: { "step" => "budget", "answer" => "high" })

      assert_equal "budget is high", step_type.name_of(node)
    end

    test "works out a one-line summary of a step from a block over its config" do
      step_type = StepType.define(:agent) { summarizes_by { |node| "#{node.config['agent']}@#{node.config['alias']}" } }
      node = Node.new(id: "write", type: "agent", config: { "agent" => "copy_writer", "alias" => "prod" })

      assert_equal "copy_writer@prod", step_type.summary_of(node)
    end

    test "declares a setting choosing among the outputs of the step another names" do
      step_type = StepType.define(:reads) do
        setting :step, type: :previous_step
        setting :output, outputs_of: :step
      end

      assert_equal :step, step_type.settings.outputs_of[:output]
    end

    test "declares a setting naming any step of a given type in the flow" do
      step_type = StepType.define(:sign_off) { setting :demo, steps_of: :demo }

      assert_equal :demo, step_type.settings.steps_of[:demo]
    end

    test "declares itself a step a flow ends at" do
      assert_predicate StepType.define(:stop) { ends_here }, :ends_here?
    end

    test "does not end a flow unless it says so" do
      assert_not_predicate StepType.define(:ask) { }, :ends_here?
    end

    test "declares itself a step a flow begins at" do
      assert_predicate StepType.define(:go) { begins_here }, :begins_here?
    end

    test "does not begin a flow unless it says so" do
      assert_not_predicate StepType.define(:ask) { }, :begins_here?
    end

    test "can declare which field names an instance of it" do
      step_type = StepType.define(:ask) { setting :text, type: :string; names_by :text }

      assert_equal :text, step_type.naming_field
    end

    test "names an instance by nothing unless it says so" do
      step_type = StepType.define(:branch) { setting :answer, type: :string }

      assert_nil step_type.naming_field
    end

    test "declares a setting holding a repeating group" do
      step_type = StepType.define(:ask) { setting(:options, type: :list) { setting :value, type: :string; setting :weight, type: :integer } }

      assert_equal :list, step_type.settings.fields[:options]
    end

    test "carries what each record in the list holds" do
      step_type = StepType.define(:ask) { setting(:options, type: :list) { setting :value, type: :string; setting :weight, type: :integer } }

      assert_equal({ value: :string, weight: :integer }, step_type.settings.record_fields[:options])
    end

    test "a step can declare a setting that holds a picture" do
      step_type = StepType.define(:ask) { setting :picture, type: :picture }

      assert_equal({ picture: :picture }, step_type.settings.fields)
    end

    test "refuses a list of records that does not say what a record holds" do
      assert_raises UnknownFieldType do
        StepType.define(:ask) { setting :options, type: :list }
      end
    end

    test "refuses a record holding a type outside the vocabulary" do
      assert_raises UnknownFieldType do
        StepType.define(:ask) { setting(:options, type: :list) { setting :value, type: :wormhole } }
      end
    end

    test "carries the fields it declares" do
      step_type = StepType.define(:agent) { setting :prompt, type: :string }

      assert_equal({ prompt: :string }, step_type.settings.fields)
    end

    test "refuses a field type outside the vocabulary" do
      assert_raises UnknownFieldType do
        StepType.define(:agent) { setting :prompt, type: :wormhole }
      end
    end

    test "carries the label it was given" do
      step_type = StepType.define(:agent) { step_name "Agent call" }

      assert_equal "Agent call", step_type.step_name
    end

    test "falls back to its identifier when no label is given" do
      step_type = StepType.define(:agent) { }

      assert_equal "agent", step_type.step_name
    end

    test "carries the identifier it was defined with" do
      step_type = StepType.define(:agent) { step_name "Agent call" }

      assert_equal :agent, step_type.id
    end

    test "declares a configurable value with setting" do
      step_type = StepType.define(:probe) { setting :prompt, type: :string }

      assert_equal({ prompt: :string }, step_type.settings.fields)
    end

    test "refuses a setting whose type it does not know" do
      assert_raises(UnknownFieldType) { StepType.define(:probe) { setting :prompt, type: :nonsense } }
    end

    test "refuses a repeating group that does not say what an entry holds" do
      assert_raises(UnknownFieldType) { StepType.define(:probe) { setting :answers, type: :records } }
    end

    test "refuses the text type in favour of string" do
      assert_raises(UnknownFieldType) { StepType.define(:probe) { setting :prompt, type: :text } }
    end

    test "refuses the number type in favour of integer and float" do
      assert_raises(UnknownFieldType) { StepType.define(:probe) { setting :weight, type: :number } }
    end

    test "refuses an unknown type inside a repeating group" do
      assert_raises(UnknownFieldType) do
        StepType.define(:probe) { setting(:answers, type: :list) { setting :weight, type: :number } }
      end
    end

    test "declares what each entry of a list holds" do
      step_type = StepType.define(:ask) do
        setting :answers, type: :list do
          setting :value, type: :string
          setting :weight, type: :integer
        end
      end

      assert_equal({ value: :string, weight: :integer }, step_type.settings.record_fields[:answers])
    end

    test "declares the name a step type is known by" do
      step_type = StepType.define(:ask) { step_name "Question" }

      assert_equal "Question", step_type.step_name
    end

    test "keeps a setting's explanation" do
      step_type = StepType.define(:note) { setting :tag, type: :string, explanation: "Groups the answers." }

      assert_equal "Groups the answers.", step_type.settings.explanations[:tag]
    end

    test "keeps the explanation of a setting inside a list" do
      step_type = StepType.define(:note) { setting(:answers, type: :list) { setting :weight, type: :integer, explanation: "Counts toward the score." } }

      assert_equal "Counts toward the score.", step_type.settings.record_explanations[:answers][:weight]
    end

    test "labels a setting after its key" do
      step_type = StepType.define(:ask) { setting :question, type: :string }

      assert_equal "Question", step_type.settings.labels[:question]
    end

    test "prefers a label a setting states for itself" do
      step_type = StepType.define(:ask) { setting :tag, type: :string, label: "Grouping tag" }

      assert_equal "Grouping tag", step_type.settings.labels[:tag]
    end

    test "stores an integer setting as a number" do
      step_type = StepType.define(:ask) { setting :weight, type: :integer }

      assert_equal({ "weight" => 5 }, step_type.settings.coerce("weight" => "5"))
    end

    test "stores a list entry's integer as a number" do
      step_type = StepType.define(:ask) do
        setting :options, type: :list do
          setting :value, type: :string
          setting :weight, type: :integer
        end
      end

      coerced = step_type.settings.coerce("options" => [ { "value" => "low", "weight" => "3" } ])

      assert_equal 3, coerced["options"].first["weight"]
    end

    test "a radio card setting offers each choice with the hint the host gives it" do
      step_type = StepType.define(:probe) do
        setting :alias, type: :radio_cards, options: [ { value: "prod", label: "prod → v22", hint: "p 0.84 · n 1,920" } ]
      end

      assert_equal "p 0.84 · n 1,920", step_type.settings.choices[:alias].first[:hint]
    end

    test "a radio card setting accepts the value of one of its choices" do
      step_type = StepType.define(:probe) do
        setting :alias, type: :radio_cards, options: [ { value: "prod", label: "prod → v22", hint: "p 0.84 · n 1,920" } ]
      end

      assert_empty step_type.settings.objections("alias" => "prod")
    end

    test "refuses a radio card setting that offers no options" do
      assert_raises(UnknownFieldType) { StepType.define(:probe) { setting :alias, type: :radio_cards } }
    end

    test "refuses a multi select that offers no options" do
      assert_raises(UnknownFieldType) { StepType.define(:probe) { setting :channels, type: :multi_select } }
    end

    test "objects to a value outside the options it offers" do
      step_type = StepType.define(:probe) { setting :channels, type: :multi_select, options: %w[email sms] }

      assert_equal [ "Channels does not offer post" ], step_type.settings.objections("channels" => %w[email post])
    end

    test "objects to more choices than its limit allows" do
      step_type = StepType.define(:probe) { setting :channels, type: :multi_select, options: %w[a b c], limit: 2 }

      assert_equal [ "Channels takes at most 2" ], step_type.settings.objections("channels" => %w[a b c])
    end

    test "objects to more list entries than its limit allows" do
      step_type = StepType.define(:probe) do
        setting :answers, type: :list, limit: 1 do
          setting :value, type: :string
        end
      end

      assert_equal [ "Answers takes at most 1" ], step_type.settings.objections("answers" => [ { "value" => "a" }, { "value" => "b" } ])
    end

    test "objects with the message a check returns" do
      step_type = StepType.define(:probe) do
        setting :channels, type: :multi_select, options: %w[a b],
          check: ->(chosen) { "Channels needs at least one" if chosen.empty? }
      end

      assert_equal [ "Channels needs at least one" ], step_type.settings.objections("channels" => [])
    end

    test "accepts a value its check returns nothing for" do
      step_type = StepType.define(:probe) do
        setting :channels, type: :multi_select, options: %w[a b],
          check: ->(chosen) { "Channels needs at least one" if chosen.empty? }
      end

      assert_empty step_type.settings.objections("channels" => %w[a])
    end

    test "a select offers the options its lookup returns when they are read" do
      offered = %w[small]
      step_type = StepType.define(:probe) { setting :size, type: :select, options: -> { offered } }
      offered << "large"

      assert_equal %w[small large], step_type.settings.choices[:size]
    end

    test "a step type says what is wrong with an answer its check refuses" do
      step_type = StepType.define(:probe) { answer_check { |_node, value| "Too short" if value.to_s.size < 3 } }

      assert_equal "Too short", step_type.answer_problem(Node.new(id: "a", type: "probe", config: {}), "ab")
    end

    test "a step type that waits says whether what it waits for has happened" do
      step_type = StepType.define(:probe) { waits_until { |_node, state| state["paid"] == "yes" } }

      assert step_type.ready?(Node.new(id: "a", type: "probe", config: {}), { "paid" => "yes" })
    end

    test "a setting kept on a host record reads its value from that record" do
      customer = Customer.create!(name: "Dana")
      step_type = StepType.define(:probe) do
        setting :customer, type: :string
        setting :customer_name, type: :string, kept_on: ->(config) { Customer.find_by(id: config["customer"]) }, attribute: :name
      end

      assert_equal({ "customer_name" => "Dana" }, step_type.settings.kept_values("customer" => customer.id.to_s))
    end

    test "keeping a step's settings writes a setting kept on a host record to that record" do
      customer = Customer.create!(name: "Dana")
      step_type = StepType.define(:probe) do
        setting :customer, type: :string
        setting :customer_name, type: :string, kept_on: ->(config) { Customer.find_by(id: config["customer"]) }, attribute: :name
      end

      step_type.settings.keep("customer" => customer.id.to_s, "customer_name" => "Dana Reyes")

      assert_equal "Dana Reyes", customer.reload.name
    end

    test "keeping a step's settings says what the host record refuses" do
      customer = Customer.create!(name: "Dana")
      step_type = StepType.define(:probe) do
        setting :customer, type: :string
        setting :customer_name, type: :string, kept_on: ->(config) { Customer.find_by(id: config["customer"]) }, attribute: :name
      end

      assert_equal [ "Customer name is too long (maximum is 40 characters)" ], step_type.settings.keep("customer" => customer.id.to_s, "customer_name" => "D" * 41)
    end

    test "a step's settings without those kept on a host record are what the flow keeps" do
      customer = Customer.create!(name: "Dana")
      step_type = StepType.define(:probe) do
        setting :customer, type: :string
        setting :customer_name, type: :string, kept_on: ->(config) { Customer.find_by(id: config["customer"]) }, attribute: :name
      end

      assert_equal({ "customer" => customer.id.to_s }, step_type.settings.unkept("customer" => customer.id.to_s, "customer_name" => "Dana Reyes"))
    end

    test "keeping a step's settings writes none of them when a host record refuses one" do
      first, second = Customer.create!(name: "Dana"), Customer.create!(name: "Sam")
      step_type = StepType.define(:probe) do
        setting :first_name, type: :string, kept_on: ->(_config) { first }, attribute: :name
        setting :second_name, type: :string, kept_on: ->(_config) { second }, attribute: :name
      end

      step_type.settings.keep("first_name" => "Dana Reyes", "second_name" => "S" * 41)

      assert_equal "Dana", first.reload.name
    end

    test "keeping a step's settings inside the host's own transaction writes none of them when a host record refuses one" do
      first, second = Customer.create!(name: "Dana"), Customer.create!(name: "Sam")
      step_type = StepType.define(:probe) do
        setting :first_name, type: :string, kept_on: ->(_config) { first }, attribute: :name
        setting :second_name, type: :string, kept_on: ->(_config) { second }, attribute: :name
      end

      ActiveRecord::Base.transaction { step_type.settings.keep("first_name" => "Dana Reyes", "second_name" => "S" * 41) }

      assert_equal "Dana", first.reload.name
    end

    test "a step type can declare that its steps start another flow" do
      assert_predicate StepType.define(:nested) { starts_a_flow }, :starts_a_flow?
    end

    test "a step type can declare that its steps hold other steps" do
      assert_predicate StepType.define(:for_each) { holds_steps }, :holds_steps?
    end

    test "a step type can declare that its steps play the flow a visitor picks at them" do
      assert_predicate StepType.define(:picked) { plays_the_picked_flow }, :plays_the_picked_flow?
    end

    test "a step type that starts a flow can work out the flow and version from a step's own settings" do
      offers = StepType.define(:offer) { starts_a_flow; setting :offer, type: :string; chooses_flow { |node| { flow: "flow-of-#{node.config["offer"]}", version: 3 } } }

      assert_equal({ flow: "flow-of-spring", version: 3 }, offers.flow_chosen_by(Node.new(id: "a", type: "offer", config: { "offer" => "spring" })))
    end

    test "a step type that works out its flow is named after that flow and version" do
      onboarding = Definition.create!(host: "dummy", slug: "onboarding", title: "Onboarding")
      offers = StepType.define(:offer) { starts_a_flow; chooses_flow { |_node| { flow: onboarding.id, version: 2 } } }

      assert_equal "Onboarding, version 2", offers.name_of(Node.new(id: "a", type: "offer", config: {}))
    end

    test "a step type that chooses its flow from the run is handed the run it is in" do
      pipelines = StepType.define(:run_pipeline) { starts_a_flow; chooses_flow_from_run { |_node, run| { flow: "flow-for-run-#{run}", version: 4 } } }

      assert_equal({ flow: "flow-for-run-7", version: 4 }, pipelines.flow_chosen_from_run(Node.new(id: "a", type: "run_pipeline", config: {}), 7))
    end

    test "offers an output for each name entered in the list setting it declares names its outputs" do
      step_type = StepType.define(:report) do
        setting(:values, type: :list) { setting :name, type: :string }
        output :result
        outputs_named_by :values
      end
      node = Node.new(id: "tests", type: "report", config: { "values" => [ { "name" => "coverage" }, { "name" => "warnings" } ] })

      assert_equal %w[result coverage warnings], step_type.outputs_for(node).map { |output| output.name.to_s }
    end

    test "hands a routing rule that asks for them the times the run's step visits completed" do
      step_type = StepType.define(:timed) { route { |_node, _state, times| times["a"] } }
      given = Time.zone.local(2026, 10, 12, 9, 30)

      assert_equal given, step_type.route(Node.new(id: "t", type: "timed", config: {}), {}, { "a" => given })
    end

    test "hands a waiting rule that asks for them the times the run's step visits completed" do
      step_type = StepType.define(:hold) { waits_until { |_node, _state, times| times.key?("a") } }

      assert step_type.ready?(Node.new(id: "h", type: "hold", config: {}), {}, { "a" => Time.current })
    end

    test "says the time a step type declares it holds a run until" do
      step_type = StepType.define(:hold) { holds_until { |_node, _state, times| times["a"] + 1.hour } }

      assert_equal Time.zone.local(2026, 10, 12, 10, 0), step_type.held_until(Node.new(id: "h", type: "hold", config: {}), {}, { "a" => Time.zone.local(2026, 10, 12, 9, 0) })
    end

    test "keeps the options a select inside a list's entries offers" do
      step_type = StepType.define(:joined) { setting(:rows, type: :list) { setting :comparison, type: :select, options: [ "more than", "less than" ] } }

      assert_equal({ rows: { comparison: [ "more than", "less than" ] } }, step_type.settings.record_choices)
    end

    test "keeps which field inside a list's entries offers the outputs of the step another entry field names" do
      step_type = StepType.define(:joined) { setting(:rows, type: :list) { setting :step, type: :previous_step; setting :output, outputs_of: :step } }

      assert_equal({ rows: { output: :step } }, step_type.settings.record_outputs_of)
    end

    test "keeps which fields inside a list's entries are required" do
      step_type = StepType.define(:joined) { setting(:rows, type: :list) { setting :step, type: :previous_step, required: true; setting :amount, type: :float } }

      assert_equal({ rows: [ :step ] }, step_type.settings.record_required)
    end

    test "declares a setting holding several flows" do
      step_type = StepType.define(:run_flows) { setting :flows, type: :flows }

      assert_equal :flows, step_type.settings.fields[:flows]
    end

    def aliased
      StepType.define(:probe) do
        setting :agent, type: :string
        setting :alias, type: :radio_cards, options: ->(config) { config["agent"] == "copy_writer" ? [ { value: "prod", label: "prod → v22" } ] : [ { value: "candidate", label: "candidate → v3" } ] }
      end
    end

    test "a radio card setting works out its options from the step's other settings" do
      assert_equal [ { value: "prod", label: "prod → v22" } ], aliased.settings.choices_for("agent" => "copy_writer")[:alias]
    end

    test "a radio card setting whose options depend on other settings offers none before a step is set" do
      assert_equal [], aliased.settings.choices[:alias]
    end

    test "a radio card setting accepts an option worked out from the step's other settings" do
      assert_empty aliased.settings.objections("agent" => "copy_writer", "alias" => "prod")
    end

    test "clears a worked-out radio card option the step's other settings no longer offer" do
      assert_equal({ "agent" => "copy_reviewer", "alias" => nil }, aliased.settings.cleared("agent" => "copy_reviewer", "alias" => "prod"))
    end
  end
end
