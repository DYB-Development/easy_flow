---
name: easy_flow-develop
description: Use PROACTIVELY for adding a step type to easy_flow flows (a step that asks the visitor something, takes several answers at once, computes a value from earlier answers, records several values under names an admin enters in the step's settings, counts how many times an earlier step was answered so a loop can give up after a number of tries, picks the next branch, or holds the visitor until something outside the flow has happened), adding a step type an admin draws as a box that holds other steps on the canvas, running the steps a For each box holds once per item of a list an earlier step recorded and reading every item's values in list order and the passed and failed counts after the box, refusing to run a step type of the app's own in a flow that saves no runs, letting an admin pick several flows of the same host in a step's settings, letting an admin add a picture in a step's settings, branching on whether all or any of several comparisons of earlier answers hold, holding a run until a number of minutes after an earlier answer, the next time of day after it, or a date, branching on the hour, weekday or time an earlier step was completed or on the minutes between two completed steps, reading when each step was completed and when a waiting run will move on, declaring the time a waiting step type of the app's own holds a run until, showing a step differently depending on the visitor's stored run, branching on what a visitor ticked on a checklist, moving a paused run on once what it waits for has happened, refusing a blank or invalid answer to a step with a message, offering an admin a step setting whose options are read from the app's own records, letting an admin pick in a step's settings any step of a given type in the flow, including a step after it, letting an admin pick another flow of the same host in a step's settings, adding a step type that starts another flow and works out which flow and version to run from its own settings, adding a step type that starts another flow chosen from the visitor's run, such as its owner or its answers, offering a visitor only the answers to a step that their earlier answers allow, filling in a step that has only one possible answer without asking it, skipping a step that does not apply to a visitor, letting an admin edit a value stored on one of the app's own records from a step's settings on the canvas, serving a host's flows from the app's own controller and routes, starting a visitor's run on a published version of a flow other than the live one, acting when a visitor finishes a flow, acting on the output a visitor's flow ended with, telling whether a run ended at an End step or was stopped by a loop that came back with nothing new answered and at which step, keeping a flow from being published while a step that starts another flow names a flow or version that cannot run or leads back to the flow it sits in, finding the run of another flow that a Flow step started, the run a waiting run is waiting on, and the run that started it, sending a visitor back to the run that started a flow once that flow ends, handling a run whose starting run was removed with its flow, handling a Flow step that cannot start its flow, whose flow ended with no output, or whose flow was stopped by a loop, taking one file or several from a visitor at a step, showing a one-line summary of a step's settings on its canvas card, showing a step's recorded answer by a label the step type works out, and reading a run's recorded answers and question labels, including every answer ticked on a checklist and every visit's answer when a flow loops back to a question already asked, reading the step a stored run waits at and how it ended without loading its answers, reading one visit's step record and the input values that step read through its pointers, recording a step's value from the app's own code, and showing on the app's own page where a run stands, with each step's state, status line and link — MUST BE USED instead of hand-rolling questionnaire steps, checkbox lists, file upload steps, branching logic, answer lists filtered by earlier answers, skipped questions, number comparisons, comparisons of two earlier answers, and/or conditions over several comparisons, hard-coded setting options, copying a record's value into a flow and back, answer validation, retry counters, timers or scheduled delays, step completion timestamps, polling or "come back later" pages, flow controllers, answer lookups, per-step answer tables, copies of earlier answers kept beside a step's result, or hand-drawn run diagrams.
tools: Read, Write, Edit, Grep
scope: guided flows — versioned documents of steps and the connections between them, drawn on a canvas by an admin and run by a visitor one step at a time, with step types the host registers
---

This local follows the steps below exactly and invents none. Where a step names a decision, it asks the developer and does not pick.

## What easy_flow is

A Rails engine for flows an admin draws on a canvas and a visitor runs one step at a time. Each step is an instance of a step type. The engine ships nineteen: start (`:start`), end (`:terminal`, whose one setting is the output an admin writes for a flow that ends there), question (`:question`, a question with a list of answers of which the visitor picks one, which the admin can mark required so a blank answer is refused), checklist (`:checklist`, a question with a list of answers of which the visitor ticks any number, which the admin can mark required so a visitor who ticks nothing is refused), Multiple select (`:multiple_select`, a question with a category and a list of answers, each with a value, a label and a weight, of which the visitor ticks any number, recording the list of ticked values, which the admin can mark required so a visitor who ticks nothing is refused with `Pick at least one answer to go on.`), Fill in the blank (`:fill_in_the_blank`, a question with a category and a list of accepted answers, each with a value, which the visitor answers by typing into a text box, recording the text exactly as typed, whose accepted answers are never sent to the visitor's page, which the admin can mark required so a visitor who types nothing or only spaces is refused with `Type an answer to go on.`; easy_flow records the answer and does not mark it right or wrong), File upload (`:file_upload`, a question the visitor answers by choosing one file from a file upload control labelled with the question text, with an admin setting listing the accepted file types as comma-separated extensions such as `.pdf, .png`, which limits the visitor's file picker to those types and is shown under the control as `Accepts` followed by the list as the admin wrote it, such as `Accepts .pdf, .png`, which the admin can mark required so a visitor who chooses no file is refused, and whose recorded answer is the reference the host's file store returned for the file), five that pick a branch from earlier answers with no code — condition (`:condition`, is or is not a chosen value, where the admin must pick one of the earlier step's outputs and the answer is read from that output when the earlier step recorded several and whole otherwise, so a Condition cannot be completed on a step whose type declares no output), switch (`:switch`, follows the connection labelled with the answer), compare (`:compare`, reads the answer as a number, from the output the admin picks when the earlier step recorded several, and checks it by more than, less than, at least or at most against an amount) and Compare two values (`:compare_two_values`, reads the answers of two earlier steps the admin picks as numbers, reading each from the output the admin picks when that step recorded several, and checks the first by more than, less than, at least, at most or equal to against the second plus an amount the admin may give, a blank amount adding nothing, checking the first against the amount alone when the admin leaves the second step empty, following its `true` or `false` connection, and following `false` when either answer is missing, is an array or is not a number) and All of or Any of (`:all_or_any`, holds a list of comparisons the admin enters and a `Must hold` setting of `all of` or `any of`, where each comparison asks for the same things as a Compare two values step, a step, its output, a comparison, an amount, and an optional second step and its output, and is checked the same way, a comparison with no second step checking the first answer against the amount alone, following its `true` connection when every comparison holds for `all of` or at least one holds for `any of`, and its `false` connection otherwise, including when it holds no comparisons, a comparison whose answer is missing, is an array or is not a number counting as not holding) — Count (`:count`, which acts without the visitor and records a whole number, how many visits to an earlier step the admin picks the run has recorded, counting only visits that gave the answer the admin picks or every visit when the admin picks none, reading that answer from the output the admin picks when the earlier step recorded several, named on the canvas `Count` followed by the earlier step's id and the answer, such as `Count tests failed`, and recording a new count under its own visit key each time a loop reaches it, so a compare step after it can end a loop once the count reaches an amount), Read data and Write data (`:read_data` and `:write_data`, which ask the app to carry out one thing from what it says can be read or written, with named inputs, and follow a `passed` or `failed` connection; `easy_flow-install` sets what the app offers), Wait (`:wait`, which holds the run until a time worked out from an earlier step the admin picks as `Counting from`; see "Hold a run until a time"), and Flow (`:flow_step`, names another flow of the same host and the number of one of its versions, with one connection for each different output that version's End steps write, and named on the canvas by that flow's title and the version number, such as `Intake, version 2`), Play flows (`:play_flows`, lists several flows of the same host the admin picks for the visitor to choose from one at a time, starts the chosen one on its live version as a run inside the visitor's run, and is asked again until every listed flow that has a live version has been played), and For each (`:for_each`, a group step drawn as a dashed box that runs the steps it holds once for each item of a list an earlier step recorded; see "Run steps once per item with a for_each step"). On a compare, Compare two values or Count step, and in each comparison of an All of or Any of step, once the admin picks an earlier step, the admin must also pick which of that step's outputs to read: until then the step's card shows a warning that the step `needs a value for Output`, `needs a value for Other output` for a Compare two values step's second step, or `needs a value for Output in Comparisons entry <n>` and `needs a value for Other output in Comparisons entry <n>` for the comparison at position `n` counting from 1, and saving the flow as a new version and publishing it are refused. When a stored run stops at a Flow step, a run of the named flow is started on the named version, and the first run waits on the Flow step. When the second run ends with an output, that output is recorded in the first run at the Flow step, and the first run moves on along the connection labelled with that output. When the second run ends with no output, nothing is recorded and the first run stays waiting at the Flow step. On a question and on a checklist the admin can give each answer info, a longer explanation the visitor opens with an info button beside that answer. An admin may connect a step back to an earlier one, so a flow can ask the same question more than once, and each visit's answer is kept. The time each step visit was completed is kept together with its recorded value; see "Read when steps were completed". A File upload step takes a file only in a flow the admin set to save each step. In a flow set to save on finish or to save nothing, a visitor who chooses a file is shown `A file can only be uploaded in a flow that saves its runs.` and cannot go on with it. Before writing a step type to ask for one answer or several, to take a file, to branch on an answer or a number, to branch on how two earlier answers compare, to branch on whether all or any of several comparisons hold, to branch on when an earlier step was completed, to count the visits to an earlier step, or to hold a run until a time, ask the developer whether an admin placing one of the built-in types on the canvas is enough. None of condition, switch, compare, Compare two values or All of or Any of reads a checklist's answer, so branching on what a visitor ticked takes a step type of the app's own that defines `route`. Use this local when the app needs a step type of its own, needs a host's flows on its own pages with its own behaviour when a visitor finishes, needs a visitor's earlier answers to decide which answers a later step offers, or needs to read what a visitor answered. It assumes easy_flow is already installed and a host is declared; if not, hand off to `easy_flow-install` first.

## Interface

- `EasyFlow::Step` — a module a class includes to declare a step type with class-level words, registered with `.register`.
- `EasyFlow.step` — declares and registers a step type in one call from a block of the same words, for a type small enough not to need its own class.
- `labels_answer_by` — a word in a step type's declaration giving the label a run's recorded answer to a step of that type is shown by, on the completion page and from `EasyFlow::QuestionRunner#choice_label`.
- `outputs_named_by` — a word in a step type's declaration adding one output for each entry an admin enters in one of the type's list settings, named by that entry, so the admin decides the names of the values the step records.
- `holds_until` — a word in a step type's declaration giving the time a run stopped at a step of that type is held until, read back with `EasyFlow::Run#held_until`.
- `steps_of` — an option on a step type's `setting` naming a step type, so the admin picks, by name, any step of that type in the flow, before or after the step, and the setting stores that step's id.
- `EasyFlow::Inputs` — a module a step type's class includes, after `EasyFlow::Step`, to declare the list of named inputs an admin fills in, each a fixed value, an output of an earlier step, or the id of the run's owner. `EasyFlow::Inputs.values_of(node, state, run: run)` returns those values as a hash with string keys, reading a step reached more than once at its latest visit. From a stored run, pass `run.state`, which loads only the visits the inputs name.
- `host.allowed_answers=` — set on a host to a lambda given a step and the answers recorded so far, returning the answers that step may take in this run: several narrows the answers shown, one is recorded without showing the step, and none records a blank and skips it.
- `EasyFlow::FlowsController` — the visitor controller; the app subclasses it to serve one host's flows from its own routes and to change what happens at the start, on each step and at the finish.
- `hosted_by` — class method on a `FlowsController` subclass naming the host whose flows it serves.
- `routed_by` — class method on a `FlowsController` subclass naming the prefix of the app's own route names that the controller redirects and links to.
- `run_address` — private method a `FlowsController` subclass overrides to give the value put in a run's address in place of its id.
- `find_run` — private method a `FlowsController` subclass overrides to find a run, among the host's own runs, from the value in its address.
- `EasyFlow::Run` — the stored record of one visitor's pass through a flow, started with `EasyFlow::Run.start` on the live version or a chosen published one and pinned to that version, moved onto another version of its flow with `move_to`, moved on past a waiting step with `advance`, given a step's value with `record`, read for the step it waits at by `next_step`, for every step that may run now by `ready_steps`, for its answers by `recorded` and by `state`, which loads each answer only when it is read, for whether it holds a visit by `recorded_key?`, for how many times a step has run by `run_count`, read for one visit alone by `value_at`, `latest_visit`, `last_visit` and `visit_keys`, read for the output its flow ended with by `output`, for the mark of the End it reached by `end_mark`, for whether it ended at an End step by `ended_at_end?`, for the step a loop stopped it at by `stopped_on_loop`, for when each step visit was completed by `completed_at`, or for the visits of named steps alone by `completed_at` given their ids, and for the time the step it is stopped at holds it until by `held_until`, and linked to the runs its Flow steps started by `inner_runs`, to the one it is waiting on by `waiting_on`, and to the run that started it by `parent_run`, with one `EasyFlow::StepRecord` per visit in `step_records`, and its visits replaced as a whole with `store_visits`.
- `EasyFlow::StepRecord` — the stored record of one visit of a run, holding the visit's key, its step, its outputs, when it was completed, how many times its step had run, and a pointer to each earlier visit and output the step read as an input, read back with `input_values`.
- `easy_flow_run_view(version, steps:, selected: nil, ended_at: nil, start_and_end: true)` — a view helper every view in the app can call, drawing a read-only view of one flow version's steps with the state, status line, version and address the app supplies for each step, and the Start and End steps unless the app hides them.
- `EasyFlow::QuestionRunner` — reads a flow document: its steps, the next step for a set of answers and the times their steps were completed, the answers on the path taken, and a question's text and an answer's label.

## How to use it

### Declare a step type

1. Ask the developer what the step does, and which of these it is:
   - It asks the visitor for input — declare `awaits_input`.
   - It computes a value from earlier answers with no visitor input — define `process`.
   - It only picks which connection to follow — define `route`.
   - It holds the visitor until something outside the flow has happened, such as a payment arriving or a reviewer approving — declare `waits_until`. When what it waits for is only a time, ask the developer whether the built-in Wait step is enough first; see "Hold a run until a time".
   A type may both `process` and `route`. A type that does none of the four is passed through without stopping when a visitor reaches it.
2. Create the class in the app, for example `app/models/flow_steps/rating.rb`. The class name, underscored, is the type's id (`Rating` becomes `:rating`), and that id is stored in every flow that uses it, so it must not change after admins start using the type. It must not be one of the built-in ids `start`, `terminal`, `question`, `checklist`, `multiple_select`, `fill_in_the_blank`, `file_upload`, `condition`, `switch`, `compare`, `compare_two_values`, `all_or_any`, `count`, `read_data`, `write_data`, `wait`, `flow_step`, `for_each` or `play_flows`:

   ```ruby
   module FlowSteps
     class Rating
       include EasyFlow::Step

       step_name "Rating"

       setting :prompt, type: :string, required: true
       setting :scale, type: :select, options: %w[5 10], required: true

       output :score, type: :integer, label: "Score"

       names_by :prompt
       awaits_input
       drawn_by "flow_steps/rating"

       displays_by { |node| RatingPrompt.new(id: node.id, text: node.config["prompt"], scale: node.config["scale"].to_i) }
     end
   end
   ```

   For a small type with no methods of its own, the block form declares and registers in one call instead of a class and step 3:

   ```ruby
   EasyFlow.step(:note) do
     step_name "Note"
     setting :text, type: :string
     awaits_input
   end
   ```

3. Register each class-based type in `config/initializers/easy_flow.rb` inside `to_prepare`, so it is registered again after a code reload:

   ```ruby
   Rails.application.config.to_prepare do
     FlowSteps::Rating.register
   end
   ```

   A step whose type is not registered is neither shown nor run as that type.
4. Ask the developer which hosts' admins should be able to add the type. A registered type is in a host's palette, the step types an admin can add on that host's canvas, only when the host names no list of offered step types or its list includes the type's id. A type that declares `ends_here` is in every host's palette, and a type that declares `begins_here` is in none. When a host that names a list should offer the new type, add the type's id to that host's list through `easy_flow-install`. Leaving a type off a host's list only keeps admins from adding it there, and a step of that type already in one of the host's flows is still drawn and run, and still opens with all its settings and can be saved.
5. Use these words to declare the type. Each is called once at class level (or inside the `EasyFlow.step` block):
   - `step_name "<label>"` — the name admins see on the canvas. Defaults to the id.
   - `setting :name, type:, label:, explanation:, options:, required:, optional:, limit:, check:, from:, outputs_of:, steps_of:, kept_on:, attribute:` — a field the admin fills in on the canvas. `type` is one of `:string`, `:integer`, `:float`, `:boolean`, `:select`, `:multi_select`, `:radio_cards`, `:previous_step`, `:from_step`, `:any_step`, `:list`, `:flow`, `:flows`, `:picture`, or boot raises `EasyFlow::UnknownFieldType`. A `:select`, `:multi_select` or `:radio_cards` must pass `options:`, or boot raises the same error. A `:radio_cards` setting is drawn in the step's settings as one keystone radio card per option, side by side with each card taking an equal share of the row, and one card per row when the panel is too narrow; its `options:` are hashes `{ value:, label:, hint: }`, as a fixed array or a lambda that works them out from the app's records (`options: -> { Release.aliases.map { |release| { value: release.alias, label: "#{release.alias} → #{release.version}", hint: release.stats_line } } }`), the chosen card's `value` is stored in `node.config`, and a saved value that is not one of the options' values is refused. A `:radio_cards` lambda that takes one argument is given the step's settings as a hash and works out the cards from them, such as `options: ->(config) { Agent.find_by(name: config["agent"])&.aliases.to_a.map { |release| { value: release.alias, label: "#{release.alias} → #{release.version}", hint: release.stats_line } } }`, so an alias the chosen agent does not have gets no card. The canvas works the cards out again each time the admin saves the step, so they change as soon as the other setting is saved, without reloading the page. When a save leaves the chosen card no longer among them, the choice is cleared instead of refused, and the settings panel shows a notice such as "Cleared Alias because candidate is not offered for the step's other settings." When the lambda raises, the canvas still opens and the setting shows no cards, and the error is written to the app's log. When it raises while the admin saves the step, the error is written to the log and the save is refused, and the settings panel says the setting "could not be worked out, so the change was not saved." The palette offers no cards for such a setting, since it has no step's settings to work them out from. `options:` is either an array of strings, or a lambda taking no arguments that returns one; the lambda is called each time the canvas is opened and each time an admin saves the step's settings, so the options follow the app's data without a restart (`options: -> { Region.order(:name).pluck(:code) }`). A saved setting whose value is no longer among the options is refused the next time the admin saves that step. When the options come from the app's records, ask the developer which records, which column is stored as the value, and whether the list must differ by account or host, since the lambda is passed nothing and the same list is offered everywhere the type is used. A `:list` must take a block of `setting` calls describing one entry. `:previous_step` lets the admin pick an earlier step, and is required unless declared with `optional: true`. Ask the developer whether a step of the type may be left without that earlier step, and when it may, declare `optional: true` and handle a blank value in the type's code. `outputs_of: :<setting>` offers the outputs of the step chosen in that setting, and `from: :<setting>` offers the values of the output chosen in that setting; either one makes the type `:from_step`. `steps_of: :<step type id>` lets the admin pick any step of that type in the same flow, whether it comes before or after the step, and makes the type `:any_step`. Ask the developer whether the step must name an earlier step it reads, which is a `:previous_step`, or may name any step of one type, such as a later step it points the visitor to. Do not pick. A `steps_of:` setting:
     - offers, as a pick list, every step in the flow whose type id is the one named, shown by the name the canvas gives that step, and nothing else;
     - stores the picked step's id as a string in `node.config`, so the type's code reads `node.config["<setting>"]` and finds the step's answers under that id, or under `<id>@<n>` for a later visit in a loop;
     - is not checked on save against the steps offered, and is not required unless declared `required: true`;
     - is not counted as a step the step reads, so the picked step need not come before it on every path, and nothing checks the picked step's type after the pick;
     - names a step that is later removed from the flow, the flow's problem list warns that the step `reads a step that no longer exists`, and saving the flow as a new version and publishing it are refused until the admin picks another step or clears the setting.
     A required setting left blank shows a warning on the step's card that the step `needs a value for <label>`, and saving the flow as a new version and publishing it are refused until the admin fills it in. An `outputs_of:` setting left blank is flagged and refused the same way once the setting it reads names a step, whether or not it is declared `required:`. Inside a `:list` entry, a blank required setting, or a blank `outputs_of:` setting whose step is picked, shows `needs a value for <label> in <list label> entry <n>` for the entry at position `n` counting from 1. `optional:` has no effect inside a `:list` entry, where a `:previous_step` is required only when declared `required: true`. `:flow` lets the admin pick one of the flows the admin's list shows on the same host, offered by title, and is stored in `node.config` as that flow's id as a string. A `:flow` setting is not checked on save against the flows offered, so code that reads it looks the flow up through the host and handles a blank or unknown id. `:flows` lets the admin pick several of those same flows, and is stored in `node.config` as a list of flow ids as strings, read with `Array(node.config["<setting>"])`. While a `:flows` setting lists an id that names no existing flow, the flow's problem list warns that the step `is missing a flow`. On a host whose flows belong to owners, set through `easy_flow-install`, it warns that the step `names a flow that belongs to another owner` while a listed flow belongs to an owner other than the owner of the flow the step sits in. While either warning shows, saving the flow as a new version and publishing it are refused. `:picture` lets the admin add a picture in the step's settings, which is handed to the host's picture store, set through `easy_flow-install`, and stored in `node.config` as the reference the store returned. Without a picture store the admin is shown `Pictures cannot be added yet. Ask the app's developer to set up a picture store.` A `:picture` setting named `picture` is also shown on the step's card. A step type that shows the picture to a visitor reads the reference from `node.config` and gets its address from the app's own picture store. `limit:` is the most values a `:multi_select` takes. `check:` is a lambda given the value that returns an error message, or `nil` when the value is acceptable. `label:` defaults to the name humanized. `explanation:` is an optional sentence shown under the setting in the step's settings, inside a `:list` entry as well, and a setting with none shows nothing there. A host can replace it with its own through `setting_explanations`, set through `easy_flow-install`. `kept_on:` and `attribute:` keep the setting's value on one of the app's own records instead of in the flow; see "Keep a setting on one of the app's records".
   - `output :name, type:, label:, values:, from:` — a value the step records. `type` is one of `:string`, `:integer`, `:float`, `:boolean`, or boot raises `EasyFlow::UnknownOutputType`. `values:` is an array or a lambda taking the node, listing the values the output can take; the canvas offers these as the connections leaving the step, so a type that routes must declare them. `from: :<setting>` takes the values from the step chosen in that setting. A Condition step requires the admin to pick one of the earlier step's outputs, so a type whose answer admins should test with a Condition declares at least one `output`, with `values:` so the Condition offers answers to pick.
   - `outputs_named_by :<list setting>` — adds one output for each entry an admin enters in that `:list` setting, named by the entry's `name`, so the setting's entry block must declare `setting :name, type: :string`. Ask the developer whether the admin or the type decides the names of the values the step records. Do not pick.
     - The named outputs follow any outputs the type declares with `output`, in the order the admin entered them. An entry with a blank `name` adds none.
     - Each is a `:string` output labelled with its name humanized, so an entry named `coverage` is offered as `Coverage`.
     - They are offered wherever an admin picks one of a step's outputs: on a step of a type of the app's own through a setting declared with `outputs_of:`, on the built-in Condition, Compare, Compare two values and Count steps, and in each comparison of an All of or Any of step.
     - A named output lists no values, so a setting declared with `from:` on it offers nothing to pick. A Condition, whose answer is required, cannot be completed on a named output, and a Count on one counts every visit. Ask the developer whether a Compare, a Compare two values or an All of or Any of step, which take no answer to pick, is enough for what admins will test.
     - A named output is not a connection leaving the step, so a type that routes still declares its connections with `output ... values:`.
     - The type records the values with `process`, returning a hash keyed by each name as a string. See step 6.

     ```ruby
     setting(:checks, type: :list) { setting :name, type: :string }

     outputs_named_by :checks

     def process(node, state)
       Array(node.config["checks"]).to_h { |check| [ check["name"], CheckResult.for(check["name"]) ] }
     end
     ```

     Here `CheckResult.for` is the app's own lookup.
   - `names_by :setting` or `names_by { |node| ... }` — what the step is called on the canvas, from a setting or computed.
   - `summarizes_by { |node| ... }` — the one line the step's card shows under its name on the canvas, worked out from the step's settings, such as `summarizes_by { |node| "role: #{node.config['role']} · #{node.config['hours']}h" }`. Return a short phrase, or `nil` or `""` to show no line. Without it the card shows no summary, and a step with problems shows its error count in the summary's place. easy_flow's own step types already give a summary, such as "tests.result is not passed" on a Condition step or "waits 5 minutes" on a Wait step, and a host replaces any type's summary, its own or easy_flow's, through the host's `summaries`, set through `easy_flow-install`. The block is called every time the canvas is drawn, so it must not be slow and must not change anything, and like `names_by` its `node.config` holds no kept setting. Ask the developer what an admin should read about a step of this type without opening it.
   - `shows_values(heading = nil, columns: false) { |node| ... }` — a read-only section of the step settings panel, shown under the step's editable settings. The block returns a hash of labels to values, such as `shows_values("Inputs") { |node| { "brief" => "load_brief.out.brief" } }`, and each value is shown as text in a monospace font. Without `columns:` each label sits beside its value with the labels in one column. With `columns: true` the pairs sit two to a row, each label above its value, such as `shows_values(columns: true) { |node| { "Timeout" => "90s", "Retry" => "3" } }`. Declare it several times for several sections, which are shown in the order declared. Nothing in a section can be edited from the panel.
   - `shows_code(heading = nil) { |node| ... }` — a read-only section of the step settings panel holding code blocks. The block returns a hash of summary lines to code, such as `shows_code("Schemas") { |node| { "input_schema" => node.config["input_schema"].to_s } }`. Each block is closed until its summary line is clicked, and a line wider than the panel scrolls sideways inside its block.
   - `links_to { |node| ... }` — buttons at the foot of the step settings panel, side by side above Delete step. The block returns a list of hashes each with a `label` and an `address`, such as `links_to { |node| [ { label: "Open agent", address: "/agents/#{node.config['agent']}" } ] }`. Each address is used as written.
   - The blocks of `shows_values`, `shows_code` and `links_to` are called every time the canvas is drawn, so they must not be slow and must not change anything. When the block of `summarizes_by`, `shows_values`, `shows_code` or `links_to` raises an error, the canvas still opens, that step is drawn without the summary, sections or links that failed, and the error is written to the app's log. Ask the developer what an admin should read about a step of this type in its settings without being able to change it, and which pages it should link to.
   - `awaits_input` — the visitor is shown this step and submits an answer to it.
   - `waits_until { |node, state| ... }` or `waits_until { |node, state, times| ... }` — the run stops at this step until the block returns a truthy value. See step 8.
   - `holds_until { |node, state, times| ... }` — the time a run stopped at this step is held until, or `nil` when it is not known. See step 8.
   - `answer_check { |node, value| ... }` — checks a submitted answer before it is recorded. `value` is the submitted string, an array of strings when the input submits several values, or `nil` or `""` when the input sent nothing. An array may hold blank strings. Return a message to refuse the answer, or `nil` to accept it. Without it every answer is accepted, including a blank one. For a file input, see step 7.
   - `labels_answer_by { |node, value| ... }` — the label a recorded answer to a step of this type is shown by. `value` is one recorded answer, and for an array answer the block is called once per entry. Return the label, or `nil` or `""` to fall back to the label of the question answer with that value, and then to the value itself. The block is called on every completion page and every `choice_label` call, so it must not be slow and must not change anything. Ask the developer what a visitor or admin reading the answer should see in place of the stored value.
   - `ends_here` / `begins_here` — marks the type as an end or a start of a flow. A run that ends on a step of an `ends_here` type gives that step's `output` setting as `run.output`, so a type of the app's own that ends a flow declares `setting :output, type: :string` for the admin to fill in, or gives no output.
   - `starts_a_flow` — when a stored run stops at a step of this type, a run of another flow is started. Without `chooses_flow`, the type must declare `setting :flow, type: :flow` and `setting :version, type: :integer`, since the new run is started on that flow's version with that number. The new run is only started at a step the run stops at, so the type must also declare `waits_until` or `awaits_input`. When the new run ends, its output is recorded under this step's id, so a type that should follow a connection per output defines `route` returning `state[node.id]` and declares an `output` whose `values:` are the outputs the named flow can end with. Before writing such a type, ask the developer whether the built-in Flow step is enough. See "Follow a run into the flow a Flow step started".
     - On the canvas, a step of the type is marked `Runs a flow`.
     - Once the step's `flow` setting names a flow, clicking the step takes the admin to that flow's page, and a `Settings` button on the step opens the step's own settings. Any other `:flow` setting the type declares is not followed by the click and is not read when the run is started.
     - A flow's page reached by clicking the step shows a `Back to <title>` button, or `Back to <slug>` when the flow it came from has no title, which returns the admin to the flow the step is in. The button is shown only when that flow belongs to the same host.
     - While the step's `flow` setting is blank, clicking the step opens its settings like any other step.
     - While an admin is connecting two steps, clicking the step picks it as the connection's target, the same as any other step.
     - The flow's problem list warns that the step `is missing a flow` while its `flow` setting is blank or names no existing flow, and that it `names a version that cannot run` while the flow exists but its `version` setting is blank, names no version of that flow, or names one that is a draft, retired or withdrawn.
     - The flow's problem list warns that the step `leads back to the flow it sits in` while its `flow` setting names the flow the step sits in, or names a flow whose chosen version holds a `starts_a_flow` step that leads back to it the same way, through any number of flows. Each flow along the way is read at the version named in the `version` setting of the step that leads to it.
     - On a host whose flows belong to owners, set through `easy_flow-install`, the flow's problem list warns that the step `names a flow that belongs to another owner` while the flow it names belongs to an owner other than the flow the step sits in.
     - While any of those four warnings shows, saving the flow as a new version and publishing it are refused. These checks are always made and are not among the optional checks set through `easy_flow-install`, so the type needs no `required:` or `check:` on those two settings for them.
   - `chooses_flow { |node| { flow: ..., version: ... } }` — for a `starts_a_flow` type, works out the flow and version a step runs from the step's own settings instead of reading the settings named `flow` and `version`. Ask the developer which settings decide the flow and version, and how. Do not pick.
     - The block is given the node only. `node.config` holds the admin's settings with string keys, without any setting declared with `kept_on:`.
     - It returns a hash with the symbol keys `flow:`, the flow's id as an integer or a string, and `version:`, the version's number. A blank value under either key is treated as not chosen.
     - When the block returns `nil`, the step falls back to the settings named `flow` and `version`.
     - What it returns is used everywhere the settings named `flow` and `version` are used otherwise: the run started when a stored run stops at the step, the warnings about a missing flow, a version that cannot run and a flow that leads back, and the refusal to save or publish, and the flow's page opened by clicking the step on the canvas.
     - The flow is found by its id alone, not through the host or owner. Ask the developer which flows the block may name, and look the flow up through the host inside the block when it must be limited to one host or owner.
     - A step of a type with no `names_by`, or whose `names_by` gives a blank, is named after the flow and version the block returns, as that flow's title and the version number, such as `Onboarding, version 2`, or `version 2` alone when the flow has no title. That name is shown on the canvas and in `Waiting for <name>.` while a run waits at the step. When the block returns `nil`, the step is not named after the settings named `flow` and `version`, and falls back to its id on the canvas and its `step_name` in the waiting message. Ask the developer whether that name is what admins and visitors should read, and declare `names_by` when it is not.
     - The block is called each time the canvas draws the step, each time the step's name is shown, each time the flow is saved as a version or published, and when a run stops at the step, so it must not be slow and must not change anything.
     - A type that routes on the new run's output declares an `output` whose `values:` are the outputs the chosen flow can end with, or the canvas offers no connections to label.

     ```ruby
     module FlowSteps
       class Offer
         include EasyFlow::Step

         step_name "Offer"

         setting :plan, type: :select, options: %w[basic premium], required: true

         starts_a_flow
         waits_until { |_node, _state| false }
         chooses_flow { |node| OfferFlow.for_plan(node.config["plan"]) }

         def route(node, state)
           state[node.id]
         end
       end
     end
     ```

     Here `OfferFlow.for_plan` is the app's own lookup, returning `{ flow: <id>, version: <number> }` or `nil`.
   - `chooses_flow_from_run { |node, run| { flow: ..., version: ... } }` — for a `starts_a_flow` type, works out the flow and version from the stored run that reached the step, such as its `owner` or its `recorded` answers, instead of from the step's settings. Ask the developer what in the run decides the flow and version, and how. Do not pick.
     - The block is given the node and the stored `EasyFlow::Run`. It returns a hash with the symbol keys `flow:`, the flow's id as an integer or a string, and `version:`, the version's number.
     - It is called only when a stored run stops at the step, once per visit, before that visit's run is started. It is never called on the canvas, when the step is named, or when the flow is saved or published.
     - A type that declares it never reads `chooses_flow` or the settings named `flow` and `version`, so it needs neither setting.
     - Since the flow is not known until a run reaches the step, the step never shows the warnings about a missing flow, a version that cannot run or a flow that leads back, saving and publishing are never refused for it, and nothing checks that the chosen flow does not lead back to the flow the step is in. Clicking the step on the canvas opens its settings.
     - A step of the type with no `names_by` is named by its id on the canvas and by its `step_name` in `Waiting for <name>.`, so declare `names_by` or a `step_name` a visitor can read.
     - The flow is found by its id alone, not through the host or owner. Ask the developer which flows the block may name, and look the flow up through the run's flow's host or the run's owner inside the block when it must be limited.
     - When the block returns `nil`, a blank `flow:`, or the id of no existing flow, `EasyFlow::InnerFlowError` is raised with a message naming the step, such as `The step pick chose no flow to run`, and no run is started. A retired or withdrawn version raises `EasyFlow::InnerFlowError` as for a Flow step, and a blank version number, one naming no version of the flow, or one naming a draft raises `ActiveRecord::RecordInvalid`.
     - When the started run ends with an output, that output is recorded under the step's id as for a Flow step. When it ends with no output, `"ended"` is recorded instead, and the parent run moves on. A type that routes on what is recorded declares an `output` whose `values:` include `"ended"` beside the outputs the chosen flows can end with. Ask the developer what `"ended"` should lead to.
     - When a loop stops the started run, nothing is recorded, not even `"ended"`, no job is queued, and the parent run stays waiting at the step. See step 5 of "Follow a run into the flow a Flow step started".
   - `plays_the_picked_flow` — for an `awaits_input` type, the visitor's answer at a stored run is the id of a flow to play rather than a value to record. The engine starts a run of that flow on its live version as an inner run of the visitor's run, linked to the visit the answer was given at, and records nothing at that visit until the inner run ends. It plays a flow only when it is among the choices the step's `displays_by` block offers the run, so a pick of a flow the step no longer offers plays nothing, and it plays nothing at a visit that already has an inner run. Before writing such a type, ask the developer whether the built-in Play flows step is enough.
   - `comes_back_while { |node, state| ... }` or `comes_back_while { |node, state, runs| ... }` — after a visit to the step is recorded, the run comes back to the same step under its next visit key while the block returns a truthy value, and follows the step's connection out once it does not. The block is given the base node and the answers recorded on the path so far. A block that takes a third argument is also given how many times the step has run when the stored run kept that count, or `nil` when it did not, in which case count the step's visits from the keys of `state`, the plain step id and each `<id>@<n>`. Use it for a step a visitor repeats a set number of times; ask the developer what decides that number.
   - `needs_a_saved_run "<message>"` — a step of the type runs only in a flow the admin set to save each step. In a flow set to save on finish or to save nothing, a visitor who reaches the step, or a step held inside it, is shown the message and goes no further. The built-in Read data, Write data and For each steps declare it. Ask the developer whether the type can work without a stored run, and declare it when it cannot.
     - A flow set to save on finish or to save nothing, and an admin's preview, keep no stored run, so the block is not called and no run is started.

     ```ruby
     module FlowSteps
       class Plan
         include EasyFlow::Step

         step_name "Plan"

         starts_a_flow
         waits_until { |_node, _state| false }
         chooses_flow_from_run { |_node, run| PlanFlow.for_customer(run.owner) }
       end
     end
     ```

     Here `PlanFlow.for_customer` is the app's own lookup, returning `{ flow: <id>, version: <number> }` or `nil`.
   - `holds_steps` — a step of the type holds other steps of the same flow. Ask the developer what the step should do with the steps it holds when a run reaches it. Do not pick. To run the held steps once per item of a list, place the built-in For each step instead of declaring a type; see "Run steps once per item with a for_each step".
     - On the canvas, a step of the type is drawn as a dashed box around the steps it holds, with a header line at its top in place of a step card. The header is the type's id followed by each filled-in setting as `<name>: <value>`, or `<name> <value>` for an `integer` or `float` setting, joined by ` · `, leaving out a blank setting and a setting whose value is a list or an array. On a host that hides step type codes, set through `easy_flow-install`, the header uses the type's `step_name` and each setting's label instead.
     - Clicking the header opens the step's settings. The header shows none of the error counts a step card shows, and has none of a card's buttons for starting a connection.
     - An admin puts a step in the box by dragging it onto the box, and takes it out by dragging it onto the canvas outside the box. A step is held by one group step at a time, a group step cannot hold itself or be put inside another group step, and a step cannot be moved into a step whose type does not declare `holds_steps`. Moving a step in or out leaves every connection as it was.
     - The ids of the steps held are kept in the flow's document under `holds` on the group step, so `node.config["holds"]` is an array of step ids, in the order they were moved in, or is missing when no step was ever moved in. Read it with `Array(node.config["holds"])`. Removing a held step takes its id out of the list, and saving the group step's settings keeps the list as it was.
     - The type must not declare a setting named `holds`, since a value saved under that name is dropped.
     - A run follows connections only. A run reaching a step of a type that declares none of `awaits_input`, `process`, `route` or `waits_until` passes on along its connection, and the steps it holds run once, where their connections place them, like any other steps.
     - Never give the type the id `for_each`, which the built-in For each step takes.

     ```ruby
     module FlowSteps
       class Section
         include EasyFlow::Step

         step_name "Section"

         holds_steps

         setting :title, type: :string
       end
     end
     ```
   - `displays_by { |node| ... }` or `displays_by { |node, run| ... }` — builds the object handed to the step's partial as the local `step`. Without it the partial receives the node itself. A block that takes two arguments is also given the visitor's stored `EasyFlow::Run`, which is `nil` when the flow keeps no stored run at this point and in an admin's preview, so the block must handle `nil`. The block is also called with a `nil` run once for each step already answered every time a step page is shown, to count progress, so it must not be slow and must not change anything.
   - `drawn_by "<partial>"` — the partial that draws this type for a visitor. Without it the host's default drawing is used, which draws one answer to pick and expects `step.id`, `step.text` and `step.choices`, each choice answering `value`, `label`, `hint` and `info`, so a type with its own display shape needs its own partial.
6. For a type that computes or routes, define instance methods on the class (or `process { |node, state| ... }` / `route { |node, state| ... }` in the block form):

   ```ruby
   def process(node, state)
     state[node.config["step"]].to_i * 2
   end

   def route(node, state)
     state[node.config["step"]] == node.config["answer"]
   end
   ```

   - `node` has `id`, `type` and `config`; `config` is a hash of the admin's settings with string keys.
   - `state` is the answers recorded so far, keyed by step id as strings. An answer is a string, or an array of strings for a step that takes several values, such as a checklist.
   - `process` returns the value recorded under this step's id. It runs as soon as a visitor reaches the step, before the next step is shown.
   - A type that includes `EasyFlow::Inputs`, on a step whose `inputs` list has at least one entry, is given in `process` only the visits of the steps its inputs name, and for a For each item input, of the step that records the list. Each named step's latest visit is under its plain step id, and visits inside a For each box keep their own keys. Every other step's answer is missing from `state`. A step with no inputs is given every answer recorded so far. See "Take named inputs at a step type of the app's own".
   - A type that declares more than one `output`, or declares `outputs_named_by`, returns a hash from `process`, keyed by each output's name as a string. A later Condition, Compare, Compare two values, All of or Any of or Count step reads the output the admin picks from that hash, and reads a recorded answer that is not a hash whole.
   - `route` returns the value that picks the connection to follow; it is compared as a string with the value each leaving connection is labelled with, so `false` follows the connection labelled `false`. Returning `nil` follows the first connection. A returned value that matches no connection's label ends the flow at that step. A route that returns `true` or `false` declares `output :result, type: :boolean, values: [true, false]`.
   - A stored run works out its next step each time a step is recorded, and keeps it. A `route` that reads data outside the run, such as one of the app's own records, decides the branch from that data as it stood at that save, and a later change to the data is not seen until the run records its next step. Ask the developer whether the branch may be decided at that moment.
   - To route on when an earlier step was completed, define `route(node, state, times)` with a third argument, or `route { |node, state, times| ... }` in the block form. A `route` defined with two arguments works as before and is not given the times.
     - `times` is a hash keyed by step id as strings, holding the time each step on the path taken so far was completed, as a time in the app's time zone. For a step visited more than once, it holds the latest visit's time under the plain step id.
     - A step that only routes, a start and an end record no answer, so they have no time.
     - A step with no time is missing from the hash, so read it with `times[id]` and handle `nil`.
     - Ask the developer what about the time decides the branch, such as the hour, the weekday or how long ago it was. Do not pick. Before writing the type, ask whether a built-in Compare, Compare two values or All of or Any of step reading the hour, weekday or minutes an earlier step was completed at is enough; see "Read when steps were completed".
   - `process` is not given the times. A `process` defined with a third argument is handed an empty hash.
   - A setting declared with `outputs_of:` also offers `completed_hour`, `completed_weekday` and `completed_minute` for a step that records a value. When the admin picks one, `state` holds no value under that name, so a type that reads the picked output works it out from `times` in `route`, or handles a missing value.
   - To branch on a checklist, read its array and return one value. Ask the developer what decides the branch, such as one given answer being ticked, any of several, or how many were ticked:

     ```ruby
     setting :step, type: :previous_step
     setting :answer, type: :string, required: true

     output :result, type: :boolean, values: [true, false]

     def route(node, state)
       Array(state[node.config["step"]]).include?(node.config["answer"])
     end
     ```
   - In a flow that loops, the first visit to a step is recorded under its id and each later visit under `<id>@<n>`, where `n` counts from 2. `route` is given the latest visit's answer under the plain step id. The `times` given to `route` and `waits_until` hold the latest visit's time under the plain step id. `waits_until`, and `process` on a step with no inputs, are given the answers as recorded, so the plain id holds the first visit's answer and later visits are under `<id>@2`, `<id>@3` and on. `process` on a step with inputs is given each named step's latest visit under its plain id. A `process` step reached again records its result under its own `<id>@<n>`. When a computing or waiting type reads an earlier step that can be asked again, ask the developer whether it should read the first visit or the latest. To end a loop after a number of visits, ask the developer whether a built-in Count step followed by a compare step is enough before writing a type that counts.
7. For a type that awaits input, write the partial named in `drawn_by`, for example `app/views/flow_steps/_rating.html.erb`. It receives the display object as `step`. It renders only the input, since the page supplies the form, the Next button and the Back button. The input must be named `answers[<step id>]`, or the answer is not recorded:

   ```erb
   <%= label_tag "answers[#{step.id}]", step.text %>
   <%= number_field_tag "answers[#{step.id}]", nil, in: 1..step.scale %>
   ```

   Name the input from `step.id`, never from a stored or hard-coded id. On a later visit to the step in a loop, the node's id is `<id>@<n>`, and the answer is only recorded against that visit when the input is named with it. A `displays_by` block must pass `node.id` through as the display object's `id` for the same reason.

   Ask the developer whether the step takes one answer or several. An input named `answers[<step id>]` submits one value, recorded as the string the visitor submitted. Inputs named `answers[<step id>][]`, such as checkboxes, submit several, recorded as an array of strings with blank entries removed. For several, put a hidden blank field of the same name before the inputs, so that a visitor who ticks nothing records an empty array and not `""`:

   ```erb
   <%= hidden_field_tag "answers[#{step.id}][]", "", id: nil %>
   <% step.choices.each do |choice| %>
     <%= check_box_tag "answers[#{step.id}][]", choice.value, false, id: nil %>
   <% end %>
   ```

   An input that submits a hash, such as one named `answers[<step id>][key]`, is dropped and treated as blank.

   Before writing a type that takes a file, ask the developer whether the built-in File upload step is enough, since it takes one file. For a type of the app's own that takes a file, ask the developer whether the step takes one file or several:
   - For one file, name the file input `answers[<step id>]`, such as `file_field_tag "answers[#{step.id}]"`. The page's form already sends files.
   - For several, name the input `answers[<step id>][]`, such as `file_field_tag "answers[#{step.id}][]", multiple: true`, and put the hidden blank field of the same name before it, as for checkboxes, so that a visitor who chooses none records an empty array and not `""`.
   - In a flow the admin set to save each step, `answer_check` is given the uploaded file, which responds to `original_filename`, or `nil` when the visitor chose none. For an input that sends several, it is given the array as sent, which may hold the hidden blank string beside the files, so check each entry that responds to `original_filename`. Once no check refuses the answer, each file is handed to the host's file store, set through `easy_flow-install`, and the string reference the store returns is recorded in its place: one reference for one file, or an array of references in the order the files were sent, with blank entries removed. When the host has no file store, `EasyFlow::NoFileStore` is raised on the visitor's submit and nothing is recorded. This holds for any step a file is sent to in a stored run, whatever its type.
   - In a flow set to save on finish or to save nothing, no file reaches the check, and it is given a string, an array of strings, or `nil` instead. Refuse an answer that does not respond to `original_filename`, as the built-in step does with `A file can only be uploaded in a flow that saves its runs.`, or that string is recorded as the answer.
   - Declare `labels_answer_by` to show the recorded reference by a name a reader knows, such as the file's name read back from the app's store. For an array of references the block is called once per reference.

   A compare or Compare two values step reads a typed answer such as `"12"` as the number it spells, and an answer that is missing, is an array or is not a number makes it follow its `false` connection. A comparison in an All of or Any of step reads an answer the same way, and such an answer makes that comparison not hold.

   A blank single answer is recorded as `""` and the visitor moves on, unless the type's `answer_check` refuses it. For a type that takes several answers, refuse nothing ticked with `Array(value).compact_blank.empty?`, since `value.blank?` is false for an array holding only the hidden blank field. When the check returns a message, nothing is recorded and the same step is shown again with that message. This holds whether the flow keeps a stored run or carries its answers in the page, and the page supplies what it needs for both, so the partial adds nothing for it. Ask the developer whether the visitor may leave this step blank, and whether that is fixed for the type or chosen per step by the admin. For a per-step choice, declare a `:boolean` setting and read it in the check:

   ```ruby
   setting :required, type: :boolean
   answer_check { |node, value| "Fill this in to go on." if node.config["required"] && value.blank? }
   ```
8. For a type that waits, declare `waits_until` with a block that says whether what the step waits for has happened:

   ```ruby
   module FlowSteps
     class AwaitPayment
       include EasyFlow::Step

       step_name "Payment"

       setting :invoice_step, type: :previous_step

       waits_until { |node, state| Invoice.paid?(state[node.config["invoice_step"]]) }
     end
   end
   ```

   - The block is given `node` and `state`, and is not given the run or its owner. For a stored run, `state` is read like a hash with string keys, and each answer is loaded from storage when the block reads it, so read only the keys the step needs. Ask the developer what the step waits for, and how the block finds it from the step's settings and the answers recorded before it. If it cannot be found from those, stop and ask, since the block has nothing else to read.
   - A block that takes a third argument is also given `times`, a hash keyed by step id as strings holding the time each completed step was completed, as a time in the app's time zone, with the latest visit's time under the plain step id for a step visited more than once. A step with no time is missing from it. When the step waits only for a time, ask the developer whether the built-in Wait step is enough before writing the type.
   - The block is called each time the visitor loads the step page, and each time the app calls `run.advance`. Keep it to a single lookup.
   - While the block returns a falsy value, the visitor is shown `Waiting for <name>.` and no form, no Next button and no Back button. `<name>` is what `names_by` gives, or for a type that declares `chooses_flow` the chosen flow's title and version, or the `step_name` when there is neither, so give the type a name a visitor can read.
   - In a flow that keeps no stored run, the waiting page also shows a `Check again` button that loads the page again with the answers and the times their steps were completed.
   - Once the block returns a truthy value, `true` is recorded under the step's id, or the value `process` returns when the type also defines `process`, and the run goes on to the next step.
   - When what the step waits for is a time the step can work out, also declare `holds_until` with a block that returns that time, so the app can read it with `run.held_until`:

     ```ruby
     holds_until { |node, state, _times| Invoice.due_at(state[node.config["invoice_step"]]) }
     ```

     Here `Invoice.due_at` is the app's own lookup, returning a time or `nil`.

     - The block is given `node`, `state` and `times` as the `waits_until` block is. It returns a time, or `nil` when the time is not known yet.
     - It only reports the time. The run still waits until the `waits_until` block returns a truthy value, so a step that should move on once its time has passed checks that time in `waits_until` as well.
     - Each time the visitor loads a stored run's page or the app calls `run.advance`, and the run is left stopped at a step whose block returns a time, the app's hook for held runs, if `easy_flow-install` set one, is called with the run and that time.
     - Ask the developer whether the step's time can be worked out from its settings, the answers and the times. When it cannot, declare no `holds_until`, and `run.held_until` is `nil` at that step.
   - Do not declare `awaits_input` on a type that waits. The waiting message replaces the form, so the input is never shown.
   - The page does not reload itself. Ask the developer how the run should move on when what it waits for happens:
     - The visitor reloads the page, or presses `Check again` in a flow that keeps no stored run. This needs nothing more, and works whether or not the flow keeps a stored run.
     - The app calls `run.advance` where the event is handled, such as a webhook or a job. See "Read a run and its answers". This needs a stored run, so it only applies to a flow the admin set to save each step.
9. Restart the server, open a flow on the canvas of each host that should offer the type, and check the type is in the palette, its settings show, and a preview walks through it. On a host that names a list of offered step types without the type's id, check the type is not in the palette. For a type with a `steps_of:` setting, check its pick list offers every step of the named type in the flow, including one after the step, that picking one by name stores its id, and that removing the picked step makes the step warn it `reads a step that no longer exists` and refuses publishing. For a type that declares `starts_a_flow`, check the step is marked `Runs a flow`, that once a flow is picked in its settings clicking the step goes to that flow's page, that the `Back to` button on that page returns to the flow the step is in, and that its `Settings` button opens its settings. Also check that the step warns it `is missing a flow` while no flow is picked, `names a version that cannot run` while the version number names no live or replaced version, `leads back to the flow it sits in` while it names the flow it sits in, and that publishing is refused until each is fixed. For a type that declares `chooses_flow`, set the settings the block reads and check that clicking the step goes to the flow the block names, that a type with no `names_by` is named on the canvas by that flow's title and version, and that a run stopping at the step starts a run of that flow on that version. For a type that declares `chooses_flow_from_run`, start a stored run whose owner or answers the block reads, walk it to the step, and check `run.waiting_on` is a run of the flow and version the block names, and that a run for which the block names no flow raises `EasyFlow::InnerFlowError`. For a type that declares `holds_steps`, add a step of the type, check it is drawn as a dashed box with its header line, that clicking the header opens its settings, that dragging a step onto the box puts it in the box and dragging it out takes it out, and that the step's connections are unchanged after each move.

### Take named inputs at a step type of the app's own

1. Include `EasyFlow::Inputs` after `EasyFlow::Step`, and read the values in `process`:

   ```ruby
   class FlowSteps::Script
     include EasyFlow::Step
     include EasyFlow::Inputs

     step_name "Script"

     def process(node, state, run: nil)
       ScriptRunner.call(EasyFlow::Inputs.values_of(node, state, run: run))
     end
   end
   ```

2. What then holds:
   - The step's settings on the canvas hold an `inputs` list, and each entry takes a name, a fixed value, an earlier step, that step's output and a tick box, `The run's owner`.
   - An entry with `The run's owner` ticked gives the owner's id, whatever else it holds. It is stored as `"from_run_owner" => true`. It gives nothing in a flow that saves no runs or a run with no owner, and raises nothing.
   - `run: nil` in `process` is optional and must be written with its default. With it the step is given the stored run, or `nil` in a flow that saves no runs. A `process` without it keeps working as `process(node, state)`.
   - `EasyFlow::Inputs.values_of(node, state)` keeps working with those two arguments, and an entry with `The run's owner` ticked then gives nothing. Code outside `process` that reads a stored run's inputs passes `run.state` and the run itself, as `EasyFlow::Inputs.values_of(step, run.state, run: run)`. `run.state` loads only the visits the inputs name, where `run.recorded.stringify_keys` loads every visit of the run first and gives the same values.
   - An entry that names an earlier step reads that step's output, at its latest visit when a loop reached it more than once. Any other entry gives its fixed value.
   - When a stored run records the step, its step record keeps a pointer to the visit and output each entry read, and `input_values` reads the values back through them. See "Read a stored run's step records".
   - An entry with `The current item` ticked, on a step held by a For each step, gives the value of the item that step is running for. It is stored as `"current_item" => true`, and gives nothing when no run is passed or the step is not held by a For each step.
   - On a step held by a For each step, an entry naming another held step reads that step's latest visit for the same item, and an entry naming a step outside the box reads it as usual.
   - `state` in `process` holds only the visits of the steps the inputs name, with each named step's latest visit under its plain id, and a step with an empty `inputs` list is given every visit. A type that adds up every visit of a step it does not name as an input finds none, so ask the developer which steps the type reads, and have admins name each one as an input.
   - An earlier step that recorded a plain value, rather than a hash of outputs, gives that value when the entry names no output. When the entry names an output and a run is passed, it gives the value only when the earlier step's type declares no outputs, or declares exactly one and the entry names it, and gives nothing otherwise. Without a run it gives the plain value for whichever output the entry names.
   - `process` is not given completion times, so an entry naming "Hour completed", "Weekday completed" or "Minutes since 1970 when completed" gives nothing.
3. Publish a flow set to save each step with a loop back to a question before the step, answer it twice, and check the step reads the second answer. Give a stored run an owner, tick `The run's owner` on an input, and check the step reads the owner's id.

### Keep a setting on one of the app's records

Use this when an admin should edit a value that belongs to one of the app's own records, such as a customer's name, from a step's settings on the canvas, and the flow should not hold a copy of it.

1. Ask the developer which record holds the value, which of its attributes, and which of the step's other settings identifies the record. Do not pick these.
2. Ask the developer which admins may change which records. The finder below is given only the step's settings, not the admin, the host or the owner, so an admin who can type an id into a setting can reach any record the finder will find. If records must be limited to one account or host, stop and ask how the finder can tell, since it has nothing else to read.
3. Declare the setting with `kept_on:`, a lambda given the step's settings as a hash with string keys that returns the record or `nil`, and `attribute:`, the record's attribute that holds the value. `attribute:` defaults to the setting's name:

   ```ruby
   setting :customer, type: :string
   setting :customer_name, type: :string, kept_on: ->(config) { Customer.find_by(id: config["customer"]) }, attribute: :name
   ```

4. What then holds:
   - The canvas shows the value read from the record each time it draws the step, or a blank when the finder returns `nil`.
   - When the admin saves the step's settings, the value is written to the record with `update` at that moment, before the flow is published, and on every save of that step whether or not the value changed. The setting's `type`, `required:` and `check:` are applied first.
   - When the finder returns `nil`, nothing is written and the save goes on.
   - When the record refuses the value, the save is refused with the setting's label followed by the record's own error, such as `Customer name is too long (maximum is 40 characters)`. None of the step's kept settings are written and none of its other settings are saved. This holds when the app already has a transaction open.
   - The value is never stored in the flow's document or its versions, so publishing, undo and a run's pinned version never hold or change it.
   - `node.config` in `process`, `route`, `waits_until`, `answer_check`, `names_by` and `displays_by` does not hold a kept setting. A step that needs the value reads it from the record.
5. Restart the server, open a flow on the canvas, add a step of the type, save a value, and check the record holds it and that a value the record refuses shows its error.

### Serve a host's flows from the app's own controller

1. Ask the developer which host this controller serves, what path the visitor pages live under, and what should happen when a visitor finishes. Do not choose the finish behaviour for them.
2. Add the routes in `config/routes.rb`. The names must be the prefix followed by `_flow`, `_flow_step`, `_flow_runs` and `_run`, because the controller builds every link and redirect from those four:

   ```ruby
   get   "intake/:slug",      to: "intake_flows#show",  as: :intake_flow
   get   "intake/:slug/step", to: "intake_flows#step",  as: :intake_flow_step
   post  "intake/:slug/runs", to: "intake_flows#start", as: :intake_flow_runs
   get   "intake/runs/:id",   to: "intake_flows#step",  as: :intake_run
   patch "intake/runs/:id",   to: "intake_flows#update"
   ```

3. Create the controller, naming the host with `hosted_by` and the route prefix with `routed_by`:

   ```ruby
   class IntakeFlowsController < EasyFlow::FlowsController
     hosted_by :intake
     routed_by :intake

     private

     def finished(answers, run)
       redirect_to main_app.intake_summary_path(run)
     end
   end
   ```

   The controller inherits from the base controller set at install, uses the host's layout, visitor authorization and refusal methods, and only finds flows that belong to the named host. A flow is found by its slug among the flows the host's `owner_method` returns. On a host set to find flows across owners, set through `easy_flow-install`, the `:slug` part of each address holds the flow's public code instead, and flows and runs are found among every owner's flows in the host. Pages it does not override use the engine's own views.
4. Override only the private methods the developer's answers call for:
   - `finished(answers, run)` — called when the visitor reaches the end. `answers` is the answers on the path taken, keyed by step id as symbols, each a string or, for a checklist, an array of strings. `run` is the stored `EasyFlow::Run`, or `nil` when the admin set the flow to save nothing. A flow the admin set to save on finish gets its run created at this point. To act on which way the flow ended, read `run.output`; when `run` is `nil` there is no output to read. It must render or redirect. Default: the engine's completion page, which lists each answer on the path taken by its label, a checklist's answer as the labels of everything ticked joined into one sentence, and a File upload step's answer as the name the host's file store gives the file.
   - `start_run(flow)` — creates the run when a visitor starts a flow the admin set to save each step. Call `super` and change the run it returns, for example to set its `owner` or `label`. To start the run on a version other than the live one, return `EasyFlow::Run.start(flow, version: ...)` instead of calling `super`; see "Start a run on a chosen version".
   - `runner_for(definition)` — returns the runner used for each step. Return a subclass of `EasyFlow::QuestionRunner` to change what the step and completion pages read from it, built with `host: flow_host`, such as `IntakeRunner.new(definition, host: flow_host)`. A runner built without `host:` ignores the host's `allowed_answers`, so every step offers every answer and none is filled in or skipped.
   - `run_address(run)` and `find_run(runs, address)` — name a run in the controller's own addresses by something other than its id, such as a random code kept on one of the app's own records. `run_address(run)` returns the value put in the run's address, and is used for the address a visitor is sent to after starting a run or answering a step and for the step form's address. `find_run(runs, address)` returns the run that address names, found within `runs`, which holds only runs of the host's own flows, and raises `ActiveRecord::RecordNotFound` when there is none. Override both together. Default: the run's public code, and `runs.find_by_public_code!(address)`.
5. Visit `/<path>/<slug>` for a published flow and walk it to the end.

### Start a run on a chosen version

Use this when a visitor's run should follow a published version of a flow other than the live one, such as the version an earlier run of the same owner was on.

1. Ask the developer which version the run should start on and how the app knows it, such as a version number stored on the owner or read from the request. Do not pick it.
2. Find the version among the flow's own versions, for example `flow.definition_versions.find_by(number: number)`. A version answers `number`, and `live?` or `superseded?` when it is published.
3. Start the run with `EasyFlow::Run.start(flow, version: version)`. Without `version:` the run starts on the flow's live version. Either way the run is pinned to that version, and publishing another version later does not change it.
4. The version must be one the flow has published and not taken out of service, which is the live version or one it replaced. A version that is a draft, is retired or withdrawn, belongs to another flow, or is `nil` makes `start` raise `ActiveRecord::RecordInvalid` and no run is created. Ask the developer what the visitor is shown when that happens, such as starting on the live version instead or refusing.
5. To do this when a visitor starts a flow from the app's own controller, override `start_run(flow)` and return the run:

   ```ruby
   def start_run(flow)
     version = flow.definition_versions.find_by(number: current_customer.intake_version)
     EasyFlow::Run.start(flow, version: version || flow.live_version).tap { |run| run.update!(owner: current_customer) }
   end
   ```

   This only applies to a flow the admin set to save each step. A flow set to save on finish, or to save nothing, always runs on the live version.
6. Start a run on an older published version, walk it, and check the steps shown are that version's. Start one on a draft and check it is refused.

### Move a run under way onto a newer version

Use this when a run under way should follow the latest published version of its flow, such as a flow per record that staff keep editing after its run started.

1. Ask the developer when a run should move, such as from the host's `on_publish` callable or a job it starts. Do not pick it.
2. Move the run with `run.move_to(version)`, such as `run.move_to(run.flow.live_version)`. The run keeps every answer it has recorded, and its next step is worked out from those answers in the new version.
3. `move_to` does not check the version. Pass a published version of the run's own flow, which is its live version or one it replaced.
4. To stop an edit that would change steps a run has already completed, set the host's `refuses_publish` (see `easy_flow-install`). It is given the flow, the version being replaced and the version being published, and returns a message to refuse the publish. Ask the developer which edits conflict with a run's completed steps.
5. Start a run on a version, record an answer, publish a version that adds a step after it, move the run, and check `run.next_step` is the added step.

### Follow a run into the flow a Flow step started

Use this when a visitor's run reaches a Flow step and the app must take the visitor into the flow it names, or read the run it started.

1. This needs the engine's migrations installed, which `easy_flow-install` does.
2. What holds when a stored run stops at a Flow step, whether on the visitor's page load or on `run.advance`:
   - A run of the flow named in the step's settings is started on the version with the number in its settings, or of the flow and version its type's `chooses_flow` or `chooses_flow_from_run` block returns. The flow is found by its id alone and not through the host, since a `:flow` setting is not checked on save.
   - The new run's `parent_run` is the run that reached the step, and its `parent_step` is the step's id as a string, or the visit key such as `"sub@2"` on a later visit in a loop.
   - The new run is moved on at once past every step that acts without the visitor, the same as `run.advance`. When it stops at a Flow step of its own, that starts a further run the same way.
   - It is started once per visit to the step, so loading the page again or calling `advance` again starts no second one.
   - Its `owner` is the parent run's `owner` at the moment the new run is started, or blank when the parent run has none. Setting or changing the parent run's owner later does not change it. Its `label` and `status` are not copied and are left blank.
   - A visitor who loads the parent run's page is redirected to the new run's page, at the controller's own run address from `run_address`, and shown its first unanswered step. This holds whenever the parent run is stopped at the Flow step, so a visitor who opens the parent run's address while the new run is unfinished is sent to the new run. The parent run stays on the Flow step until the new run ends.
   - A flow set to save on finish or to save nothing, and an admin's preview, keep no stored run, so they start no run at a Flow step.
   - A flow cannot be published while one of its Flow steps names a missing flow, a version that cannot run, or a flow that leads back to it. A flow or version can still stop being runnable after the flow holding the step was published, such as a named flow being deleted or its version retired or withdrawn. Then, at the moment the run stops at the Flow step, one of these is raised and no run is started:
     - `ActiveRecord::RecordNotFound` when the named flow is gone.
     - `EasyFlow::InnerFlowError` when the named version is retired or withdrawn, with a message naming the Flow step's id, such as `The Flow step sub names a version that cannot run`.
     - `ActiveRecord::RecordInvalid` when the version number is blank, names no version of the flow, or names a draft.
3. What holds when the new run ends with an output, whether on its visitor's page load or on `inner.advance`:
   - The new run's `output` is recorded in the parent run under its `parent_step`, so `run.recorded[:<step id>]` holds the text the admin wrote on the End step the new run ended on.
   - It is recorded once. Loading the new run's page again or calling `advance` on it again changes nothing on the parent run.
   - A job is queued with the app's Active Job adapter, on the `default` queue, that calls `advance` on the parent run. The parent run also moves on the next time its own page is loaded, whichever comes first, so a parent run whose job never runs still moves on when its visitor reloads.
   - The parent run follows the connection leaving the Flow step labelled with that output. An output that matches no connection's label ends the parent run at the Flow step.
   - When the parent run then ends and was itself started by a Flow step, its own output is handed to its parent the same way.
   - The new run's visitor is redirected to the parent run's page, at the controller's own run address, and the new run's own `finished` is not called. The parent run's page moves the parent run on itself without waiting for the job, then shows its next step, redirects into the next inner run when it stops at another Flow step, or calls the parent run's `finished` when it has ended. The job does not call `finished` for the parent run.
   - A visitor who presses Back on the step after a Flow step removes the recorded output, and the parent run waits on the Flow step again. No second run is started. The parent run's page then redirects the visitor to the ended new run, whose page hands its output back again and redirects the visitor to the same step after the Flow step, so Back does not take a visitor past a Flow step.
4. What holds when the new run ends with no output, which happens when it ends on an End step whose output was left blank, or ends without reaching an End step for any reason other than a loop stopping it, and the step that started it is not of a type that declares `chooses_flow_from_run` (for that type, `"ended"` is recorded and the parent run moves on):
   - Nothing is recorded in the parent run, and the parent run stays at the Flow step, so loading its page redirects the visitor to the new run. Nothing in the engine moves it on.
   - A job is still queued that fails with `EasyFlow::InnerFlowError` and a message naming the Flow step's id, such as `Nothing was recorded at the Flow step sub, so its run cannot move on`. The job does not move the parent run.
   - Each later page load of the new run, and each later `advance` on it, queues another job that fails the same way.
   - What happens to a failed job, such as a retry or a report, is decided by the app's Active Job adapter and error reporting.
   - The new run's visitor is not sent back to the parent run, and the new run's own `finished` is still called on its visitor's page load.
5. What holds when a loop stops the new run, which is when `inner.stopped_on_loop` names a step (see "Read a run and its answers"), whatever type the step that started it is:
   - Nothing is recorded in the parent run, not even `"ended"` for a step of a type that declares `chooses_flow_from_run`.
   - No job is queued, on the page load that stops the new run or on any later page load or `advance` of it, so no `EasyFlow::InnerFlowError` is raised for it.
   - The parent run stays at the step, so loading its page redirects the visitor to the stopped run, and `parent.waiting_on` is still the stopped run. Nothing in the engine moves it on.
   - The new run's visitor is not sent back to the parent run, and the new run's own `finished` is still called on its visitor's page load.
6. What holds when an admin removes a flow:
   - Every run of the removed flow is deleted with it.
   - A run that one of those runs' Flow steps started is kept. Its `parent_run` becomes `nil` and its `parent_step` keeps the step id.
   - When such a kept run ends, nothing is recorded anywhere and no job is queued.
   - Removing a flow is refused while one of its runs is the run that a run of another flow is stopped at a Flow step waiting on, so a waiting run's `waiting_on` is never deleted this way.
   - A run of the removed flow that was started by a Flow step but is no longer waited on is deleted, so `run.inner_runs.find_by(parent_step: step_id)` returns `nil` for that step afterwards.
7. Find the runs:
   - `run.waiting_on` — the run started at the step `run` is stopped at, or `nil` when `run` is stopped at a step that started no run, or has reached its end.
   - `run.inner_runs.find_by(parent_step: step_id)` — the run started at a given step, or visit key such as `"sub@2"`, whether or not `run` is still stopped there.
   - `run.parent_run` — the run that started `run`.
8. Nothing takes the visitor from the parent run to the new run. Ask the developer how the visitor gets there, such as a link on the app's own page or a redirect from the app's controller, and where to show the new run, which is the `_run` route of the controller serving its host, such as `main_app.intake_run_path(run.waiting_on)`. Do not pick.
9. Nothing takes the visitor back to the parent run when the new run ends either. Ask the developer whether the visitor goes back, and if so override `finished(answers, run)` in the controller serving the new run's host to redirect when `run&.parent_run` is present, to the `_run` route of the controller serving the parent run's host. Check `run&.parent_run` and not `parent_step`, since a run whose parent flow was removed keeps its `parent_step` with no `parent_run`:

   ```ruby
   def finished(answers, run)
     return redirect_to main_app.intake_run_path(run.parent_run) if run&.parent_run

     super
   end
   ```

10. The new run already belongs to the parent run's owner, so a run that should have an owner needs it set on the parent run before the parent reaches the Flow step, such as in `start_run(flow)`. Ask the developer whether the new run should belong to a different record, and if so set it where the app sends the visitor on, for example `run.waiting_on.update!(owner: ...)`.
11. Ask the developer what the visitor is shown when the parent run cannot start its new run, since `ActiveRecord::RecordNotFound`, `EasyFlow::InnerFlowError` or `ActiveRecord::RecordInvalid` is raised on the visitor's page load.
12. Ask the developer what each output of the named flow should lead to in the parent flow. Each different output on the named version's End steps is a connection leaving the Flow step on the canvas, which an admin connects, so no code is needed unless the app acts on the output itself. Only outputs written on built-in End steps are offered as connections, so a named flow that ends on a step of the app's own `ends_here` type hands over an output that matches no connection, and the parent run ends at the Flow step.
13. Ask the developer what should happen when a named flow ends with no output and its parent run is left waiting, such as admins writing an output on every End step of a flow another flow names, or the app watching for the failed job's `EasyFlow::InnerFlowError` and acting on the parent run. Do not pick. Publishing does not refuse a named flow whose End step has a blank output.
14. Ask the developer what should happen when a loop stops a named flow's run and its parent run is left waiting. Do not pick. No job fails for it, so the app finds such a parent by its `waiting_on` run having a `stopped_on_loop`, such as `parent.waiting_on&.stopped_on_loop`.
15. Publish a flow with a Flow step set to save each step, start a run with an owner, walk it to the Flow step, and check `run.waiting_on` is one run of the named flow with that run as its `parent_run` and the same `owner`, and that reloading the page starts no second one. Walk the new run to an End step, and check the parent run records that End step's output at the Flow step and moves on along the connection labelled with it. Walk another new run to an End step with a blank output, and check the parent run stays waiting and the queued job fails with `EasyFlow::InnerFlowError`. Walk another new run of a flow with a loop of Count steps only until the loop stops it, and check the parent run records nothing, stays waiting, and no job is queued. While a parent run waits on a new run, check that removing the named flow is refused. Remove the parent run's flow, and check the new run is kept with no `parent_run` and that finishing it neither raises nor queues a job.

### Decide which answers a step offers in a run

Use this when what a visitor answered earlier decides which answers a later step may take, such as a product sold as a download only being offered `download`.

1. Ask the developer which steps of which host's flows this applies to, which earlier answers decide it, and which answers each combination allows. Do not pick.
2. Inside the block that declares the host, set through `easy_flow-install`, assign a lambda:

   ```ruby
   host.allowed_answers = ->(step, answers) do
     case step.id.split("@").first
     when "sold_as" then %w[download] if answers[:kind] == "pdf"
     end
   end
   ```

   - `step` is the step the run has stopped at, with `id`, `type` and `config`. On a later visit to a step in a flow that loops, its `id` is the visit key `<id>@<n>`, so compare the part before `@` to match every visit.
   - `answers` is the answers recorded so far, keyed by step id as symbols, with later visits under `:"<id>@<n>"`. A value is a string, an array of strings, or what a computing step recorded.
   - The lambda is called for every step the run stops at: one that awaits input, one that computes a value, one that waits, and a Flow step. It is not called for a step that only routes, a start or an end.
   - It is called several times on every page load and on every `run.advance`, so it must not be slow and must not change anything.
3. What it returns decides the step:
   - `nil` — the step offers every answer and behaves as it would with no lambda.
   - An array of two or more strings — the visitor is shown only the answers whose value is in the array, compared exactly as strings. This narrows a question, a checklist, and an app type whose display object answers `choices` and `with(choices:)`, such as one built with `Data.define`. Any other display is shown unchanged.
   - An array of one string — that string is recorded under the step's id without the step being shown, and the run moves on.
   - An empty array — `""` is recorded under the step's id without the step being shown, and the run moves on.
   - For one or none, what is recorded replaces whatever the step's type would do: a computing step's `process` is not called, a waiting step does not wait, and a Flow step starts no run.
4. What then holds:
   - It applies on the visitor's step pages of the host's flows, whether the flow keeps a stored run or carries its answers in the page, in an admin's preview, and on `run.advance`, which reads the host the run's flow belongs to.
   - A runner the app builds itself, such as `EasyFlow::QuestionRunner.new(run.pinned_definition)`, ignores it unless built with `host:`.
   - The Back button removes every answer the host filled in after the last step the visitor was shown, and the visitor's answer to that step, and shows that step again.
   - A filled-in or skipped step's answer is in `run.recorded` and on the completion page like any other answer, `""` for a skipped one.
   - The array narrows only what is shown. A submitted value outside it is still recorded unless the step type's `answer_check` refuses it, and `answer_check` is not given the earlier answers. Ask the developer whether that is acceptable.
5. Publish a flow on the host, walk it with earlier answers that allow several, one and no answers to a step, and check the step shows only the allowed answers, is filled in, and is skipped. Press Back after a filled-in step and check the visitor returns to the question before it.

### Read when steps were completed

Use this when the app or a flow's branches depend on when a visitor completed a step, such as routing differently out of hours, or reading how long a visitor took between two steps.

1. The times on a stored run need the engine's migrations installed, which `easy_flow-install` does.
2. What holds:
   - Each time a step visit records a value, the current time is kept with that value as the time the visit was completed, under the same key, including each later visit's `<id>@<n>`. This covers a visitor's answer, a value `process` computed, a waiting step moving on, and an answer the host's `allowed_answers` filled in or skipped.
   - The Back button removes the time with the value.
   - In a flow set to save each step, each value and its time are kept on the run together as the step is completed.
   - In a flow set to save on finish or to save nothing, the times travel in the page with the answers, and the engine's step page carries them, so a partial adds nothing for them. A flow set to save on finish keeps the times of the steps on the path taken on the run it creates. A flow set to save nothing keeps none.
   - In a flow set to save on finish or to save nothing, the times come from the page, so a visitor can change them. Ask the developer whether anything that depends on a time, such as a Wait step or a branch on the hour, may be decided by the visitor in those flows.
   - A value a run held before the engine kept times has no time.
3. Every step that records a value, which is a step that awaits input, computes a value or waits, offers three outputs wherever an admin picks one of its outputs:
   - `completed_hour`, labelled `Hour completed` — the hour of the day it was completed, 0 to 23, in the app's time zone.
   - `completed_weekday`, labelled `Weekday completed` — the day of the week it was completed, 1 for Monday to 7 for Sunday, in the app's time zone.
   - `completed_minute`, labelled `Minutes since 1970 when completed` — the whole minutes from the start of 1970 to when it was completed, so two of them subtract to the minutes between two completed steps.
   - For a step visited more than once, each reads the latest visit's time.
4. Compare and Compare two values read these outputs. A Compare step on `completed_hour` at least 17 branches on a step completed after 5pm. A Compare two values step comparing one step's `completed_minute` with an earlier step's `completed_minute` plus 30 branches on whether the later step was completed at least 30 minutes after the earlier one. A step with no time makes either one follow its `false` connection. Each comparison of an All of or Any of step reads them the same way as Compare two values, so one step can branch on, for example, a step completed after 5pm and on a weekday, and a step with no time makes that comparison not hold.
5. Condition and Count also offer these outputs but do not read them. A Condition cannot be completed on one, since there is no answer to pick, and a Count on one counts every visit.
6. For a type of the app's own, see the `route` bullets in step 6 of "Declare a step type" and the `waits_until` bullets in step 8.
7. Read the times from a stored run with `run.completed_at`, or only the times of the steps the app needs with `run.completed_at("ask", "approve")`; see "Read a run and its answers".
8. Publish a flow set to save each step with a Compare on a question's `completed_hour`, walk it, and check the branch taken matches the hour the question was completed and that `run.completed_at` holds a time for each recorded value.

### Hold a run until a time

Use this when a visitor's run should stop until a set time has passed, such as an hour after a form was submitted, the next 9:00 after it, or a fixed date.

1. Ask the developer whether an admin placing the built-in Wait step on the canvas is enough before writing a type. It is in every host's palette unless the host names a list of offered step types without `wait`, which is set through `easy_flow-install`.
2. The Wait step's settings, filled in by the admin:
   - `Counting from` — an earlier step, required. The time the step was completed is the time the wait counts from, or the latest visit's time when it was visited more than once.
   - `Minutes after it` — a whole number of minutes. Blank counts as 0.
   - `Next time of day after it, as HH:MM` — the run is held until the first time the clock reads that hour and minute after the counted time, in the app's time zone, which is the same day when that is still to come and the next day otherwise.
   - `Date, as YYYY-MM-DD` — the run is held until the start of that date in the app's time zone.
   - A date wins over a time of day, and a time of day wins over minutes. The time of day and the date are not checked on save, so a value in another form is not refused.
   - The step is named on the canvas and in the waiting message by what it waits for: the date as the admin wrote it, such as `2026-10-12`, or else the time of day followed by `after` and the counted step's id, such as `09:00 after ask`, or else the minutes followed by `minutes after` and the counted step's id, such as `30 minutes after ask`, or `minute after` when the minutes are 1, such as `1 minute after ask`. When the date, the time of day and the minutes are all blank, the step is named by its id on the canvas and the waiting message reads `Waiting for Wait.`, and the run moves on as soon as the counted step has a time.
3. What then holds:
   - Without a date, the run is held for as long as the counted step has no time, such as a step that only routes or a step not on the path taken.
   - While held, the visitor is shown `Waiting for <name>.`, such as `Waiting for 30 minutes after ask.`, with no form, no Next button and no Back button.
   - Once the time has passed, `true` is recorded under the step's id and the run goes on, when the visitor next loads the page or the app calls `run.advance`, the same as any waiting step. The page does not reload itself. Ask the developer how the run should move on, as in step 8 of "Declare a step type", such as a job the app schedules for `run.held_until` that calls `run.advance`.
   - `run.held_until` gives the time a stored run stopped at a Wait step is held until, or `nil` when the time is not known yet. The same holds at a step of any type that declares `holds_until`; see step 8 of "Declare a step type".
   - In a flow set to save on finish or to save nothing, the waiting page also shows a `Check again` button, which loads the page again with the answers and the times their steps were completed, so the Wait moves on once its time has passed. Reloading the page in the browser instead takes the completion time of the step just submitted again, so a Wait counting minutes or a time of day from that step does not move on by reloading. Ask the developer whether such a flow needs to be set to save each step.
4. Publish a flow set to save each step with a Wait step counting a few minutes from a question, walk it to the Wait step, check the page shows `Waiting for <minutes> minutes after <question id>.` and `run.held_until` is that many minutes after the answer, and check `run.advance` after that time moves the run on. In a flow set to save nothing, walk to the same Wait step, wait past the time, press `Check again`, and check the next step is shown.

### Show where a run stands on the app's own page

1. Put the two scripts the view needs in the page's head, the same ones the canvas uses:

   ```erb
   <% content_for :head do %>
     <%= javascript_include_tag "keystone_ui/react", defer: true %>
     <%= javascript_include_tag "easy_flow/canvas", defer: true %>
   <% end %>
   ```

2. Call the helper with the flow version the run is on and one entry per step id:

   ```erb
   <%= easy_flow_run_view(run.definition_version,
         steps: { "outline" => { state: :done, status: "8.2s · $0.04", version: "v9", address: run_step_path(run, "outline") },
                  "human_approve" => { state: :paused, status: "waiting · expires 46h", address: run_step_path(run, "human_approve") } },
         selected: "outline", ended_at: "published") %>
   ```

   - `state` — `:done`, `:paused`, `:pending` or `:failed`, shown on the card's edge. A paused step's edge is thicker than the others. A step with no state or an unknown one is drawn as pending.
   - `status` — one line of text under the step's name, written in the colour of its state. The app works it out; easy_flow does not.
   - `version` — optional text written after the step's name, such as `v9`.
   - `address` — optional. A card with one is a link to it, and a card without one is not a link.
   - `selected` — the id of one step whose card is ringed in the accent colour, such as the step whose details the page shows.
   - `ended_at` — optional, the id of the End step the run ended at. That End card is drawn as done, and every other End card as pending. Without it every End card is pending.
   - `start_and_end` — `true` by default, drawing the Start and End steps. `false` leaves them out, and the graph begins at the first step after Start.
   - Any other keyword is passed to the wrapping element, such as `class:`.
3. The view lays the steps out left to right whatever the host's `canvas_direction`, as the same graph a left-to-right canvas draws: compact cards in columns by stage, every connection drawn as a line labelled with the answer it is taken on, and a group step's box holding its steps as their own small graph. A flow wider than its box scrolls sideways inside it. On a screen narrower than 640 pixels each step sits on a row of its own with its connections listed under it. The Start and End steps are drawn as cards with their name alone, as the editor draws them, with every line into an End step and its branch label. The Start card is done once any step the app supplied has a state other than pending, and pending before that. A Start or End card is never a link, even when the app gives it an address, since neither has a page of its own. On a phone they are listed one per row with the other steps. It has no buttons and nothing on it changes the flow.
4. Ask the developer what each step's status line says and where each card links. Do not pick.

### Run steps once per item with a for_each step

1. Ask the developer which earlier step records the list, and under which of its outputs. The list must be recorded as an array, such as `{ "variants" => ["short", "long"] }`.
2. On the canvas, place a For each step and fill in its settings:
   - `List` — the earlier step and its output as text, `<step>.<output>`, such as `outline.variants`, or the step id alone when it records the array as its plain value.
   - `Concurrency` — how many items may be unfinished at the same time. With none set, items run one at a time.
   - `On item failure` — `continue` or `stop`. Under `continue` a failed item ends only that item. Under `stop` no item starts after an item has failed, the items already running are allowed to end, and the run then leaves on the `failed` connection of the held step that failed.
   - `Most items` — stored as `item_limit`, the most items the list may hold. With none set, the limit is 100.
3. Drag the steps to run per item into the box. Connect the For each step to the first held step, connect the held steps to each other, and connect the last held step to the step after the box.
4. Publish the flow set to save each step. A For each step reached in a flow set to save on finish or to save nothing shows the visitor `Steps can only be run for each item in a flow that saves its runs.` and goes no further, at the For each step or at any step it holds.
5. What then holds when a stored run reaches the For each step:
   - The run starts items in list order and keeps no more than `concurrency` of them unfinished at once. An item counts as running once one of its held steps has a recorded visit.
   - Each visit of a held step is recorded under `<step>@item<n>`, counting items from 1, such as `write@item2`. A held step visited again inside one item, such as after a `retry` connection back to itself, is recorded as `<step>@item<n>@<visit>`, such as `write@item2@2`, and other items' visits are left as they were.
   - `run.next_step` returns one held step to run next with that key as its `id`, so the app records its value with `run.record(step.id, value)` and reads its inputs with `EasyFlow::Inputs.values_of(step, run.state, run: run)`.
   - `run.ready_steps` returns every step that may run now: the next held step of each unfinished item, up to `concurrency` of them, and outside a For each step the next step alone. An app that hands out several steps at once reads this list, and an app that reads only `next_step` keeps working one item at a time. `run.advance` runs every acting step among them.
   - An item ends when its walk leaves the box, or when a held step's `route` returns `"failed"`, and the next item starts.
   - Once every item has ended, the For each step's own value is recorded under its id: `result` is `"passed"` when no item failed and `"failed"` otherwise, `items` is an array with one hash per item that ran, in list order, mapping each held step the item reached, in the order the steps were moved into the box, to that step's latest value for the item, and `passed` and `failed` count the items.
   - With `concurrency` of 1, `run.recorded` and `run.state` hold that value under the For each step's id as soon as the last item's walk leaves the box, before `run.advance` is called. Otherwise `run.advance` records it.
   - An empty list runs no items, records `items` as `[]`, and the run goes on to the step after the box.
   - A list that is missing, is not an array, or holds more items than the limit starts no item and records `{ "result" => "failed", "reason" => ..., "items" => [], "passed" => 0, "failed" => 0 }`. The reason names the step and output, the value's kind (text, a number, a hash, or true or false), or the limit. The run then leaves on a `failed` connection leaving the box from a held step, and with none it stops there, as after any failed step with no `failed` connection.
   - A run that reaches the For each step again, through a later step looping back, runs the held steps again for each item of the list as it stands then. The second pass's visits are keyed `<step>@item<n>@pass2`, or `<step>@item<n>@pass2@<visit>` for a further visit, and the first pass's keys carry no pass. Each pass's outputs are recorded under the For each step's own visit, such as `variants` and `variants@2`, and a step after the box reads the latest pass.
   - A step after the box reads `result`, `items`, `passed` or `failed` through an input naming the For each step and that output.

   ```ruby
   run.ready_steps.map(&:id)
   # => ["write@item2", "write@item3", "write@item4"]
   step = run.next_step
   step.id
   # => "write@item2"
   EasyFlow::Inputs.values_of(step, run.state, run: run)
   # => { "variant" => "long" }
   run.record(step.id, { "result" => "passed", "title" => "Long copy" })
   run.advance
   run.recorded[:variants]
   # => { "result" => "passed", "items" => [{ "write" => { ... } }, ...], "passed" => 3, "failed" => 0 }
   ```

### Read a run and its answers

1. Find runs scoped to one host so one host never sees another's: `EasyFlow::Run.joins(:flow).where(easy_flow_definitions: { host: "intake" })`.
2. Read from a run:
   - `run.recorded` — the answers so far, a hash keyed by step id as symbols. A value is a string, or an array of strings for a checklist or any step that takes several answers, empty when nothing was ticked. A File upload step's value is the reference the host's file store returned, not the file, and a step of the app's own that took several files holds an array of references, so the app reads each file back from its own store.
   - `run.completed_at` — the time each step visit was completed, a hash keyed the same as `run.recorded`, each value a time in the app's time zone, including each later visit under `:"<id>@<n>"`. A value recorded before the engine kept times has no time, so its key is missing. See "Read when steps were completed".
   - `run.completed_at(*step_ids)` — the same hash for the named steps alone, such as `run.completed_at("ask", "approve")`, loading only those steps' visits. Each step id is a plain step id, never a visit key, and every visit of a named step that has a time is in the hash under its own visit key, such as `:ask` and `:"ask@2"`. A named step with no time is missing from it. On a run saved before step records and not yet moved into them, it returns every visit's time, the same as with no argument.
   - `run.held_until` — the time the run is held until, given by the `holds_until` block of the type of the step it is stopped at, such as a Wait step. It is `nil` when the run is not stopped at a step, the step's type declares no `holds_until`, or the block returns `nil`. See "Hold a run until a time".
   - `run.flow` — the flow it belongs to.
   - `run.owner` — the optional record the run belongs to, polymorphic, set by the app. `run.label` and `run.status` are free string columns for the app's own use.
   - `run.parent_run` and `run.parent_step` — the run whose Flow step started this one and that step's id, both `nil` for a run a visitor or the app started. Once this run ends with an output, `run.parent_run.recorded` holds that `output` under that step id. When it ends with none, nothing is recorded there. When a loop stops it, nothing is recorded there and no job is queued. When an admin removed the flow the parent run belonged to, `parent_run` is `nil` and `parent_step` still holds the step id.
   - `run.inner_runs` — the runs this run's Flow steps started.
   - `run.waiting_on` — the run started at the step this run is stopped at, or `nil` when no run was started there.
   - `run.pinned_definition` — the flow document of the version the run started on.
   - `run.next_step` — the step the run is stopped at, with its visit key as its `id`, such as `"size@2"` or `"write@item2"`, or `nil` when the run has ended. It reads the step the run kept when its last step was recorded, and loads no answer.
   - `run.ready_steps` — every step that may run now, read the same way. Outside a For each step it holds the next step alone. See "Run steps once per item with a for_each step".
   - `run.next_step(answers)` and `run.ready_steps(answers)` — the same, for a set of answers against the pinned version. Passed `run.recorded` they give the same steps as with no argument, after loading every visit of the run, so code that runs once per step or once per run in a list calls them with no argument.
   - `run.walked(answers)` — the answers on the path taken for a set of answers, routed with the run's own `completed_at`.
   - `run.state` — the run's answers keyed by visit key as strings, read like a hash, loading each answer from storage only when it is read. Pass it to `EasyFlow::Inputs.values_of`. Calling `to_h` or looping over it loads every answer.
   - `run.recorded_key?(key)` — whether the run holds a visit under that key, such as `"size@2"`, without loading its answers.
   - `run.run_count(step_id)` — how many times a step has run, counting each of its visits that recorded a hash whose `result` is `"passed"` or `"failed"`, or the run count stored on that visit.
   - `run.record(key, value)` — records a value at a visit key with the current time as its completion time, and works out the run's next step, ready steps and ending again, in the same number of database reads however many visits the run holds. Use it for a step the app carries out itself, such as a held step handed out from `ready_steps`, then call `run.advance` to move the run on. A value recorded at a step the run has not reached yet is kept, and the run still stops at the earlier step until that step is recorded.
     - On a stored run, the visit and the run's kept next step, ready steps and ending are written together, so a `record` that raises leaves neither written and the run's next step as it was.
     - Two visits of one run recorded at the same time, such as two held steps finished by two jobs at once, are each given their own `position`, and both are counted in the run's next step, ready steps and ending.
   - `run.stored_visits` — every visit as recorded, a hash keyed by visit key as strings, each holding `"value"`, `"completed_at"` as an ISO 8601 time, and `"run_count"` and `"ahead"` when they were stored.
   - `run.store_visits(visits)` — replaces every visit of the run with the visits given, in the shape `stored_visits` returns, and works out the run's next step, ready steps and ending again. Code of the app's own that wrote answers onto a run directly writes them through this instead.
   - `run.recorded`, `run.completed_at` with no argument, `run.stored_visits` and `run.walked(...)` load every visit of the run. Use them where the whole run is needed, such as a completion page or a summary of every answer, and `next_step`, `ready_steps`, `state`, `recorded_key?` and `completed_at` given step ids where it is not.
   - `run.output`, `run.end_mark`, `run.ended_at_end?` and `run.stopped_on_loop` read what the run kept when its last step was recorded, and load no answer.
   - `run.output` — the text the admin wrote into the output setting of the End step the run ended on, read from the run's pinned version. It is `nil` when the run has not reached an End step, or ended on one whose output was left blank. A flow may have several End steps with a different output on each, so the output says which way the flow ended. Ask the developer what the app does with each output, and what it does when there is none.
   - `run.end_mark` — `"success"` or `"failure"`, the mark an admin gave the End step the run ended on, read from the run's pinned version, in a host that sets `marks_ends`. It is `nil` when the run has not reached an End step, or reached one left unmarked, such as one on a version published before the host asked for marks. Ask the developer what the app does with a run whose End has no mark.
   - `run.ended_at_end?` — `true` when the run is not stopped at a step that awaits input, computes a value or waits, and the last step it reached is of a type that declares `ends_here`, such as the built-in End step, whether or not that step has an output. It is `false` while the run is still going, including while it waits at a Flow step, when a loop stopped it, and when it ended at a step that is not an end, such as a step with no connection leaving it or a `route` value that matches no connection's label. Use it to tell a run that ended at an End step with a blank output from one that stopped anywhere else, since `run.output` is `nil` for both.
   - `run.stopped_on_loop` — the id of the step a loop came back to when it stopped the run, as a string, the plain step id and never a visit key such as `"tally@2"`, or `nil` when no loop stopped it. A loop stops the run when it comes back to a step already visited with no step that awaits input answered since that step's last visit, such as a loop of Count steps only. The run ends there, and `run.ended_at_end?` is `false`. When a Flow step started the run, nothing is handed to its parent run, which stays waiting at that step; see step 5 of "Follow a run into the flow a Flow step started". Ask the developer what the app does with a run a loop stopped, such as showing an admin the step named. Do not pick.
   - `run.advance` — moves the run past every waiting step whose `waits_until` block now returns a truthy value, and past every step that computes a value, and records each result on the run. It stops at the next step that asks the visitor for input, the next waiting step that is not ready, or the end. It does not call `finished`; that is called the next time the visitor loads the run's page. When it stops at a Flow step it starts that step's run, and when it reaches the end of a run a Flow step started it hands the output to the parent run, unless a loop stopped the run; see "Follow a run into the flow a Flow step started".
3. To show answers with their question text and answer labels, build a runner from the run's pinned document:

   ```ruby
   runner = EasyFlow::QuestionRunner.new(run.pinned_definition)
   runner.state_on_path(run.recorded, times: run.completed_at).each do |step_id, value|
     puts "#{runner.question_text(step_id)}: #{runner.choice_label(step_id, value)}"
   end
   ```

   - Pass `times: run.completed_at` to `state_on_path` and `next_step`. Without it, a step that routes on when an earlier step was completed finds no time, so a Compare or Compare two values reading a time follows `false`, a comparison of an All of or Any of reading a time does not hold, and the path read may differ from the one the visitor took.
   - `state_on_path(answers, times: {})` — only the answers on the path the visitor actually took, in the order they were given, dropping answers left behind by going back. In a flow that loops, it holds every visit: the first under the step id and each later one under `:"<id>@<n>"`, such as `:"job@2"`. Ask the developer whether each visit is shown as its own line or the visits to one question are grouped together; to group them, take the part of the key before `@`.
   - `question_text(id)` — the text of a question or checklist step, given either its id or a visit key such as `"job@2"`. For a step of any other type it returns that step's `question` setting, or `nil` when it has none.
   - `choice_label(id, value)` — the label the step's type gives the answer with `labels_answer_by`, or else the label of one chosen answer on a question or checklist, or else the value itself. For a File upload step it is the name the host's file store gives the recorded reference, or the reference itself when the store gives none. It takes a visit key the same way as `question_text`. Handed a checklist's array, it returns one string, the label of each ticked value joined into a sentence such as `Email, Phone, and Post`, and an empty string when nothing was ticked. Ask the developer whether a checklist's answers are shown as that one sentence or each on its own; for each on its own, call it once per ticked value with `value.map { |ticked| runner.choice_label(step_id, ticked) }`.
   - `step(id)` finds the step for either its id or a visit key.
   - `next_step(answers, run: nil, times: {})` — the next step to show, built by its type's `displays_by`. Pass `run:` when a type's display block takes the run. Its answers are narrowed by the host's `allowed_answers` only when the runner was built with `host:`.
   - `steps_on_path(answers)` — the steps on the path taken, each built by its type's `displays_by` with a `nil` run.
   - `steps`, `slug` and `headline` read the rest of the document.

### Read a stored run's step records

Use this when the app needs one visit of a stored run on its own, such as the values a step read as its inputs when it ran.

1. Step records need the engine's migrations installed, including the one that moves runs saved before step records into them, which `easy_flow-install` does. A run saved before step records and not yet moved has no step records, and works out its next step and ending from every visit on each call.
2. Read them through the run, in the order the run recorded them, or find one visit by its key:

   ```ruby
   run.step_records.order(:position).each do |step_record|
     puts "#{step_record.key}: #{step_record.outputs.inspect}"
   end

   step_record = run.step_records.find_by!(key: "write@item2")
   step_record.input_values
   # => ["long"]
   ```

3. What a step record holds:
   - `key` — the visit key, such as `size`, `size@2` or `write@item2`.
   - `step` — the step id, the part of the key before the first `@`.
   - `position` — the visit's place in the order the run recorded its visits, counting from 1. No two visits of one run share a position, including two recorded at the same time.
   - `outputs` — the value the visit recorded: a string, an array of strings, or the hash a computing step returned.
   - `completed_at` — when the visit was completed, or `nil` for a value recorded before the engine kept times.
   - `run_count` — how many times the step had run, across all its visits, once this visit was saved. `visit_run_count` is the run count stored on this visit, or `nil` when none was stored.
   - `ahead` — `true` when the visit was recorded before the run reached its step.
   - `inputs` — one pointer for each entry of the step's `inputs` list that names an earlier step or ticks `The current item`, each a hash with `"visit"`, the key of the latest visit to that step recorded when this visit was saved, `"output"`, the output the entry names, and `"item"`, the item number counting from 1, for a current item. An entry holding a fixed value, an entry with `The run's owner` ticked, and an entry naming a step the run had not recorded when this visit was saved have no pointer. A step with no `inputs` list has an empty array.
4. `step_record.input_values` reads each pointer's value from the visit it points to, as that visit's record holds it now, and returns the values as an array in the order of the pointers. For a current item it returns that item of the list, not the whole list. It holds no input names and skips the entries that have no pointer, so ask the developer whether the app needs the values by name, and when it does, read them with `EasyFlow::Inputs.values_of(step, run.state, run: run)` instead. A pointer to an output named "Hour completed", "Weekday completed" or "Minutes since 1970 when completed" reads back `nil`. A pointer whose visit is no longer stored raises `ActiveRecord::RecordNotFound`.
5. Recording a step writes that step's record alone and loads no other visit's outputs. `run.record` followed by `run.next_step` makes the same number of database reads whether the run holds 5 visits or 100, so calling them once per step of a long run keeps each call's cost the same. Going back, moving a run onto a version whose path differs, and `run.store_visits` write every step record of the run again.
6. Publish a flow set to save each step with a step type that includes `EasyFlow::Inputs`, name an earlier question as its input, walk it past the step, and check the step's record holds a pointer to the question's visit and that `input_values` returns the answer given.

### Read one visit of a run

When the app needs one answer from a run, read that visit alone. Each read costs the same whether the run holds 5 visits or 100.

1. `run.value_at(key)` reads the value of one visit by its visit key and loads no other visit. It returns nothing when the run holds no such visit.

```ruby
run.value_at("write@item1")
# => {"text" => "Hello"}
```

2. `run.latest_visit(step_id)` reads a step's latest visit. It returns the visit key and its value, or nothing when the step has no visit.

```ruby
run.latest_visit("write")
# => ["write@item2", {"text" => "Hello again"}]
```

3. `run.last_visit` reads the last recorded visit. It returns the visit key and its value, or nothing when the run holds no visit.

```ruby
run.last_visit
# => ["write@item2", {"text" => "Hello again"}]
```

4. `run.visit_keys` lists the run's visit keys without their values and loads no visit's outputs.

```ruby
run.visit_keys
# => ["write", "write@item2"]
```

Use `run.recorded`, `run.completed_at`, `run.stored_visits` or `run.walked(...)` only where the whole run is needed.

## Conventions

- A step type's id comes from its class name or the id passed to `EasyFlow.step`, and it is stored in flow documents, so renaming the class or id breaks every flow that uses it.
- Never give a step type one of the built-in ids: `start`, `terminal`, `question`, `checklist`, `multiple_select`, `fill_in_the_blank`, `file_upload`, `condition`, `switch`, `compare`, `compare_two_values`, `all_or_any`, `count`, `read_data`, `write_data`, `wait`, `flow_step`, `for_each`, `play_flows`.
- Register class-based step types inside `to_prepare`. A type registered anywhere else is lost on code reload in development.
- Registering a type does not put it in the palette of a host that names a list of offered step types without the type's id. Which step types a host offers is set through `easy_flow-install`, not here.
- A type that declares `ends_here` is in every host's palette, and a type that declares `begins_here` is in no host's palette.
- An `options:` lambda is passed nothing, and one list is offered on every host's canvas, so it cannot narrow the options by admin, account or host.
- A setting declared with `kept_on:` lives only on the app's record, written when the admin saves the step, so a step's code never finds it in `node.config`.
- A `kept_on:` lambda is given only the step's settings, so it cannot limit which records an admin reaches by admin, account or host.
- A `:flow` setting holds a flow's id as a string and is not checked against the flows offered, so code reading it looks the flow up through the host. A `:flows` setting holds a list of such ids.
- A `:picture` setting holds the reference the host's picture store returned, never the picture.
- A type that declares `needs_a_saved_run` stops a visitor at the step with its message in a flow that saves no runs.
- A `starts_a_flow` type reads the flow and version to run from its `chooses_flow_from_run` block when it declares one, and otherwise from the settings named `flow` and `version`, unless it declares `chooses_flow` and that block returns a choice.
- A `chooses_flow` block is given only the step, finds the flow by id with no host or owner scope, and is called on every canvas draw, name shown, save and publish, so it limits the flows it names itself and changes nothing.
- A step of a `chooses_flow` type with no `names_by` is named by the chosen flow's title and version number.
- A `chooses_flow_from_run` block is called only when a stored run stops at the step, finds the flow by id with no host or owner scope, and is never checked on save or publish, so the block limits the flows it names itself.
- A run started by a `chooses_flow_from_run` step that ends with no output records `"ended"` at that step, and the parent run moves on, unless a loop stopped it.
- A host's `allowed_answers` lambda is given only the step and the answers recorded so far, and is called many times per page load, so it reads only those and changes nothing.
- A step the host allows one answer is recorded without being shown, and one it allows none is recorded as `""` and skipped, whatever the step's type.
- A runner the app builds without `host:` ignores the host's `allowed_answers`.
- A flow holding a `starts_a_flow` step whose `flow` names no existing flow, or whose `version` names no live or replaced version of it, or whose `flow` leads back to the flow the step sits in directly or through other flows, cannot be saved as a version or published, and these checks cannot be turned off.
- On the canvas, clicking a step of a `starts_a_flow` type whose `flow` setting names a flow goes to that flow's page, which has a `Back to` button to the flow the step is in, and the step's settings open from its `Settings` button.
- A `:previous_step` setting is required unless declared `optional: true`, and an `outputs_of:` setting must be filled once the step it reads is picked, or the flow cannot be saved as a version or published.
- Only the canvas's Create version and Publish requests remove unconnected steps, and only when the request's `remove_unconnected` names exactly the steps unconnected at that moment. `Definition#publish`, `Definition#create_version` and `Validator#violations` never remove one, and `violations` lists each as `unreachable`, so app code that checks `violations` before publishing goes on refusing such a flow. A request that names none is answered with status 422, the refusal in `error`, and the steps in `unconnected`.
- A `steps_of:` setting holds a step id the admin picked from the steps of one type in the same flow, before or after the step, so code reading it handles a blank value and does not assume the step was reached before this one.
- A type that routes declares the values its output takes, or the canvas offers no connections to label.
- A step of a `holds_steps` type keeps the ids of the steps it holds in `node.config["holds"]`, never declares a setting named `holds`, and changes nothing about how a run moves, so what it does with the steps it holds is the type's own code, apart from the built-in For each step, which runs them once per item.
- An output named by `outputs_named_by` takes its name from an entry's `name`, lists no values, and is never a connection leaving the step.
- A run starts only on a version its own flow has published and not retired or withdrawn, and any other version raises `ActiveRecord::RecordInvalid`.
- Always read a run against `run.pinned_definition`, never the flow's live version, since a run keeps the version it started on after a new one is published.
- Read a stored run's next step, ready steps and ending with `next_step`, `ready_steps`, `output`, `end_mark`, `ended_at_end?` and `stopped_on_loop` with no argument, its inputs with `run.state`, and the times of the steps it needs with `completed_at` given their ids, so the app does not load every visit to answer them. `recorded`, `completed_at` with no argument, `stored_visits` and `walked` load every visit.
- Record a step's value from the app's own code with `run.record` and replace a run's visits with `run.store_visits`, never by writing the run's columns or its step records directly, since the run's kept next step and ending are worked out only through those two.
- A step type that names its inputs is given in `process` only the visits of the steps those inputs name.
- A step record's `inputs` point at earlier visits rather than copying their values, and `input_values` returns an array with no input names.
- Always look flows and runs up through a host.
- In a flow that loops, a later visit's answer is keyed `<id>@<n>`, and a step held by a For each step is keyed `<id>@item<n>`, `<id>@item<n>@<visit>`, or with `@pass<n>` after the item on a later pass, so code that reads answers never assumes one answer per step id, and takes the part of a key before the first `@` to find its step.
- A Count step and any code that reads every visit of a step together count a held step's visits across all items. A step id may not contain `@`, and a flow with one is refused when published.
- A loop that comes back to a step with no answer given since the last visit to it ends the flow there and `run.stopped_on_loop` names that step, so every loop needs a step that awaits input.
- `run.ended_at_end?` is `true` only for a run whose last step reached is of an `ends_here` type, so a run a loop stopped, or one that ended at a step with no connection to follow, is never counted as ended at an End step.
- A step's input field is named `answers[<step.id>]` for one value or `answers[<step.id>][]` for several. Any other name is ignored, and a hash is treated as blank.
- An answer is a string or an array of strings, so code that reads answers never assumes a string. A checklist's answer is always an array.
- Condition, switch, compare, Compare two values and All of or Any of do not branch on an array answer. Branching on one takes an app step type that defines `route`.
- A `displays_by` block that takes the run handles a `nil` run.
- A file is taken only in a flow that keeps a stored run, only from an input named `answers[<step.id>]` or, for several files, `answers[<step.id>][]`, and only when the host has a file store, and the run records the store's reference for each file, never the file.
- A `labels_answer_by` block changes only how an answer is shown, never what is recorded.
- An answer the type's `answer_check` refuses is never recorded, and the visitor is shown the same step with the check's message. An answer no check refuses is recorded, a blank single one as `""`.
- A `waits_until` block is given only the step, the answers recorded so far and, when it takes a third argument, the times their steps were completed, so what it waits for must be findable from those.
- A `route` is given the times steps were completed only when it takes a third argument, and `process` is never given them.
- Every value a step visit records is kept with the time the visit was completed, on a stored run and carried in the page otherwise, and a time carried in the page can be changed by the visitor.
- A runner the app builds reads times only when handed `times: run.completed_at`.
- A Wait step without a date holds the run for as long as the step it counts from has no time.
- A type that waits never also declares `awaits_input`.
- A `holds_until` block only reports a time and never moves a run on, which only `waits_until` does.
- `run.advance` only moves a stored run, and never finishes it; the visitor's next page load does.
- A flow's output is free text an admin writes on each End step, so code that acts on it handles `nil` and any value it does not expect.
- A flow's output is read from a stored run only, so a flow the admin set to save nothing gives none.
- A run started by a Flow step takes the owner its parent run had when it was started, and nothing sends the visitor to it or back from it.
- A run that reaches a Flow step waits there until the run it started ends with an output, then records that output and follows the connection labelled with it.
- A run started by a Flow step that ends with no output leaves its parent run waiting at the Flow step, and each job queued to move the parent on fails with `EasyFlow::InnerFlowError`.
- A run started by a Flow step or any `starts_a_flow` step that a loop stopped hands nothing to its parent run and queues no job, so the parent run waits at that step with nothing failing to report it.
- A Flow step whose named version was retired or withdrawn after publishing raises `EasyFlow::InnerFlowError` naming the step when a run stops there.
- A parent run is moved on by an Active Job job, so the app's queue adapter must run jobs for it to move on without its visitor reloading.
- Only a stored run starts a run at a Flow step.
- Removing a flow deletes its runs and keeps the runs their Flow steps started with no `parent_run`, so code that follows a run to the run that started it reads `parent_run` and handles `nil`.
- A flow cannot be removed while a run of another flow is waiting on one of its runs at a Flow step.
- A `FlowsController` subclass needs all four named routes for its prefix; a missing one raises when the visitor is linked or redirected to it.
- The engine installs, mounts and configures hosts, the step types each host offers, layouts, the default drawing and checks through `easy_flow-install`, not here.
