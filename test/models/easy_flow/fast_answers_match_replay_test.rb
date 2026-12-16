require "test_helper"

module EasyFlow
  class FastAnswersMatchReplayTest < ActiveSupport::TestCase
    include ActiveJob::TestHelper

    setup do
      EasyFlow.step(:replay_check) { process { |_node, _state| { "result" => "failed" } }; route { |node, state| state[node.id]["result"] } }
      EasyFlow.step(:replay_pass) { process { |_node, _state| { "result" => "passed" } } }
      EasyFlow.step(:replay_return) { awaits_input; comes_back_while { |node, state| state.keys.count { |key| key.split("@").first == node.id } < 3 } }
    end

    test "at every step of runs through each kind of step, a run's own answers match a replay of the run from its first step" do
      runs = {
        "questions routed by a compare step back to an earlier question" => questions_routed_back,
        "steps that act on their own around a loop until a loop with nothing new stops the run" => acting_steps_circling,
        "a failing step retried after a question by a count until a compare gives up at an End step" => failing_step_retried,
        "a question that comes back until it has been answered three times, then another question" => question_coming_back,
        "a question, a Wait step held until half an hour after it, then another question" => question_wait_question,
        "a Flow step that starts an inner flow of a question and moves on along its output" => flow_step_with_inner_flow,
        "questions answered out of order, a later one first" => questions_answered_ahead,
        "waiting steps the app records itself, a later one first" => waiting_steps_recorded_ahead,
        "a run moved onto a newer version that adds a question before the last one it answered" => run_moved_onto_newer_version
      }
      answers = runs.transform_values { |run| answers_at_each_step(run).transpose }

      assert_equal answers.transform_values(&:last), answers.transform_values(&:first)
    end

    private

    def questions_routed_back
      flow = published("replay-questions",
        nodes: [ { "id" => "start", "type" => "start" }, question("score"),
                 { "id" => "enough", "type" => "compare", "step" => "score", "comparison" => "at least", "amount" => 3 },
                 question("why"), { "id" => "done", "type" => "terminal", "output" => "scored", "mark" => "success" } ],
        edges: [ edge("start", "score"), edge("score", "enough"), edge("enough", "why", "true"), edge("enough", "score", "false"), edge("why", "done") ])
      drive(Run.start(flow), "score" => %w[1 2 5], "why" => %w[because])
    end

    def acting_steps_circling
      flow = published("replay-circling",
        nodes: [ { "id" => "start", "type" => "start" }, *%w[a b c].map { |id| { "id" => id, "type" => "replay_pass" } } ],
        edges: [ edge("start", "a"), edge("a", "b"), edge("b", "c"), edge("c", "b") ])
      drive(Run.start(flow), {})
    end

    def failing_step_retried
      flow = published("replay-retry",
        nodes: [ { "id" => "start", "type" => "start" }, { "id" => "try", "type" => "replay_check" },
                 { "id" => "tries", "type" => "count", "step" => "try" },
                 { "id" => "enough", "type" => "compare", "step" => "tries", "comparison" => "at least", "amount" => 3 },
                 question("fix"), { "id" => "gave_up", "type" => "terminal", "output" => "gave up" }, { "id" => "done", "type" => "terminal", "output" => "done" } ],
        edges: [ edge("start", "try"), edge("try", "done", "passed"), edge("try", "tries", "failed"), edge("tries", "enough"),
                 edge("enough", "gave_up", "true"), edge("enough", "fix", "false"), edge("fix", "try") ])
      drive(Run.start(flow), "fix" => %w[yes yes yes])
    end

    def question_coming_back
      flow = published("replay-returning",
        nodes: [ { "id" => "start", "type" => "start" }, { "id" => "again", "type" => "replay_return" }, question("after"), { "id" => "done", "type" => "terminal" } ],
        edges: [ edge("start", "again"), edge("again", "after"), edge("after", "done") ])
      drive(Run.start(flow), "again" => %w[1 2 5], "after" => %w[yes])
    end

    def question_wait_question
      flow = published("replay-wait",
        nodes: [ { "id" => "start", "type" => "start" }, question("a"), { "id" => "hold", "type" => "wait", "step" => "a", "minutes" => 30 }, question("b"), { "id" => "done", "type" => "terminal" } ],
        edges: [ edge("start", "a"), edge("a", "hold"), edge("hold", "b"), edge("b", "done") ])
      run = Run.start(flow)
      travel_to(Time.zone.local(2026, 10, 12, 9, 0)) { run.record("a", "yes") }
      travel_to(Time.zone.local(2026, 10, 12, 9, 31)) { run.advance }
      drive(run, "b" => %w[yes])
    end

    def flow_step_with_inner_flow
      inner = published("replay-inner",
        nodes: [ { "id" => "start", "type" => "start" }, question("ask"), { "id" => "done", "type" => "terminal", "output" => "bought" } ],
        edges: [ edge("start", "ask"), edge("ask", "done") ])
      flow = published("replay-outer",
        nodes: [ { "id" => "start", "type" => "start" }, { "id" => "inner", "type" => "flow_step", "flow" => inner.id.to_s, "version" => 1 }, question("after"), { "id" => "done", "type" => "terminal" } ],
        edges: [ edge("start", "inner"), edge("inner", "after", "bought"), edge("after", "done") ])
      drive(Run.start(flow), "ask" => %w[yes], "after" => %w[yes])
    end

    def questions_answered_ahead
      flow = published("replay-ahead",
        nodes: [ { "id" => "start", "type" => "start" }, *%w[a b c].map { |id| question(id) }, { "id" => "done", "type" => "terminal", "output" => "answered" } ],
        edges: [ edge("start", "a"), edge("a", "b"), edge("b", "c"), edge("c", "done") ])
      run = Run.start(flow)
      %w[c a b].each { |id| run.record(id, "yes") }
      run
    end

    def waiting_steps_recorded_ahead
      flow = published("replay-waiting-ahead",
        nodes: [ { "id" => "start", "type" => "start" }, *%w[set_up pipeline clean_up].map { |id| { "id" => id, "type" => "await_signal" } }, { "id" => "done", "type" => "terminal" } ],
        edges: [ edge("start", "set_up"), edge("set_up", "pipeline"), edge("pipeline", "clean_up"), edge("clean_up", "done") ])
      run = Run.start(flow)
      %w[pipeline set_up clean_up].each { |id| run.record(id, "passed") }
      run
    end

    def run_moved_onto_newer_version
      flow = published("replay-moved",
        nodes: [ { "id" => "start", "type" => "start" }, question("a"), question("c"), { "id" => "done", "type" => "terminal", "output" => "answered" } ],
        edges: [ edge("start", "a"), edge("a", "c"), edge("c", "done") ])
      run = Run.start(flow)
      %w[a c].each { |id| run.record(id, "yes") }
      newer = published("replay-moved", number: 2,
        nodes: [ { "id" => "start", "type" => "start" }, question("a"), question("b"), question("c"), { "id" => "done", "type" => "terminal", "output" => "answered" } ],
        edges: [ edge("start", "a"), edge("a", "b"), edge("b", "c"), edge("c", "done") ])
      run.move_to(newer.live_version)
      run
    end


    def answers_at_each_step(run)
      stored = run.reload.read_attribute(:recorded).to_a
      runs = [ run, *run.inner_runs ]
      answers = (0..stored.size).map do |taken|
        run.update_columns(recorded: stored.first(taken).to_h)
        both_answers(Run.find(run.id))
      end
      run.update_columns(recorded: stored.to_h)
      answers + runs.drop(1).flat_map { |inner| answers_at_each_step(inner) }
    end

    def both_answers(run)
      state = run.recorded.transform_keys(&:to_s)
      times = run.completed_at.transform_keys(&:to_s)
      digest = Digest.new(Document.new(run.pinned_definition))
      [ [ run.next_step(run.recorded)&.id, run.ready_steps.map(&:id), run.ended_at_end?, run.stopped_on_loop, run.output ],
        [ digest.next_step(state, times)&.id, digest.ready_steps(state, times).map(&:id), digest.ended_at_end?(state, times), digest.stopped_on_loop(state, times), digest.output(state, times) ] ]
    end

    def drive(run, answers)
      20.times do
        perform_enqueued_jobs
        run.reload
        step = run.next_step(run.recorded) or break
        type = EasyFlow.registry.fetch(step.type)
        run.record(step.id, answers.fetch(step.id.split("@").first).shift) if type.awaits_input?
        run.advance
        run.inner_runs.each { |inner| drive(inner, answers) }
      end
      run.reload
    end

    def question(id)
      { "id" => id, "type" => "question", "text" => id, "options" => %w[yes 1 2 5 because] }
    end

    def edge(from, to, on = nil)
      { "from" => from, "to" => to, "on" => on }.compact
    end

    def published(slug, nodes:, edges:, number: 1)
      Definition.find_or_create_by!(host: "dummy", slug: slug).tap do |flow|
        flow.publish_version(flow.definition_versions.create!(number: number, definition: { "slug" => slug, "entry" => "start", "nodes" => nodes, "edges" => edges }))
      end
    end
  end
end
