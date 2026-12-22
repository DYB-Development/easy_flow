# Changelog

## [Unreleased]

## [0.64.0] - 2026-12-22

### Added

- `run.value_at(key)` returns the value recorded at one visit key, `run.latest_visit(step_id)` returns the key and value of a step's latest visit, `run.last_visit` returns the key and value of the last recorded visit, and `run.visit_keys` returns every visit key in recorded order without loading any visit's outputs. Each makes the same number of database reads however many visits the run has.

### Fixed

- `run.record` on a run that keeps its steps saves the visit's row, the run's step summary and its next step in one transaction, after locking the run's row. A failure partway saves none of them, and two visits of one run recorded at the same moment each get their own position and are both counted in the summary.

## [0.63.4] - 2026-12-22

### Changed

- Recording a step visit on a stored run and asking for its next step make the same number of database reads whether the run holds 5 visits or 100, including when the last recorded step has no connection leaving it.
- Looking up a flow's step by its id or by a visit key such as `id@2` no longer rebuilds the flow's steps on each lookup.

## [0.63.3] - 2026-12-21

### Fixed

- A run of a flow with a For each box records the box's output once its last item's held steps are recorded, so a step after the box that reads the box's items is given every item's values again, as it was before 0.63.2. Finding the step after the box still does not replay the run.

## [0.63.2] - 2026-12-21

### Added

- `run.completed_at(*step_ids)` returns the completion times of the named steps alone, loading only those steps' visits. `run.completed_at` with no argument returns every time as before.

### Changed

- Recording a step visit costs the same however many visits the run has. A step that names no inputs looks up no earlier visits, and a step that names inputs reads only the visits of the steps it names.
- A run of a flow with a For each box finds its next step without replaying the run from its first step.
- The develop expert teaches `run.completed_at` with named steps.

## [0.63.1] - 2026-12-18

### Changed

- The README and the develop, info and install experts teach `run.next_step` with no argument and `EasyFlow::Inputs.values_of(step, run.state, run: run)` for a stored run, in place of calls that read every step of the run.
- The experts describe step records, the kept next step and ready steps, `recorded_key?`, input pointers with `input_values`, `store_visits`, and the two migrations a host copies in.

## [0.63.0] - 2026-12-18

### Added

- Each saved step record holds a pointer to each earlier step visit and output it read, not a copy of the value. `input_values` reads a step's inputs back through those pointers.
- A migration moves every run saved before 0.62.0 into step records. A host copies it in with `bin/rails easy_flow:install:migrations` and runs it.

### Changed

- A step is given and reads from storage only the outputs of the earlier steps it names as inputs.

## [0.62.0] - 2026-12-17

### Added

- Each step visit of a run is stored as its own step record, so saving a step writes only that step and loads no other step's outputs.
- A run keeps its next step, ready steps and ending, worked out when a step is saved. Calling `next_step` or `ready_steps` with no argument reads the kept value.
- `recorded_key?(step)` says whether a run holds a step without reading the whole run.
- A migration adds the step records table and the run's kept answer columns. A host copies it in with `bin/rails easy_flow:install:migrations` and runs it.

### Changed

- Runs started after the migration use step records. Runs saved before it keep the old layout and work as before.
- A whole-run read such as `recorded` reads every step record of the run in one query.

## [0.61.1] - 2026-12-16

### Fixed

- A run with a later step recorded before an earlier one, such as a form whose later answers were filled in up front, waits at the earlier step again, as it did before 0.61.0. Such a run finds its next step, ready steps, ending, output and end mark by replaying the run.
- A run moved onto a newer version that adds a step before the last one it answered waits at the added step.
- A migration marks runs saved before this version that already hold a step recorded ahead, so a host copies it in with `bin/rails easy_flow:install:migrations` and runs it.

## [0.61.0] - 2026-12-16

### Changed

- A run finds its next step, its ready steps, whether it ended and its output from its last recorded step and a count of how many times each step has run, instead of replaying every recorded step from the first, so a step report on a 100-step looped run takes about 2 ms instead of 750 ms. Flows with For each boxes still replay.
- Each recorded visit keeps a `run_count`, and a migration fills it in on runs saved before this version, so a host copies the migration in with `bin/rails easy_flow:install:migrations` and runs it.

## [0.60.0] - 2026-12-11

### Added

- A host can set `refuses_publish` to a callable that takes the flow, the version being replaced and the version being published, such as `->(flow, replaced, publishing) { "A run has already passed that step." if conflicts?(flow, replaced, publishing) }`. It returns `nil` to let the publish go ahead, or a message to refuse it, and a refused publish raises `EasyFlow::PublishRefused` with that message, leaves the previous version live, and shows the message to an admin who pressed Publish on the canvas. A host that sets none publishes as before.
- `run.move_to(version)` moves a run under way onto another version of its flow, such as a newer published one, keeping every answer it has recorded, and the run then continues from the step those answers lead to in that version.

## [0.59.0] - 2026-12-09

### Added

- A step type can declare `setting :name, steps_of: :type`, which the canvas shows as a pick list of every step of that type in the flow by name, including steps after it, and saves as the chosen step's id.
- Saving or publishing a flow is refused when a `steps_of:` setting names a step that is no longer in the flow.

## [0.58.0] - 2026-12-08

### Changed

- A migration drops the `easy_flow_versions` table once every flow version in it is in lineage's versions table, and stops with an error, keeping the table, if any is not.

## [0.57.1] - 2026-12-08

### Fixed

- A flow version's number is checked for uniqueness within its own flow only, so a host whose lineage versions table also holds another record type's versions no longer has a flow version refused when that other record shares the flow's id and number.

## [0.57.0] - 2026-12-08

### Changed

- A flow's versions are kept in the shared lineage gem's versions table instead of easy_flow's own, and a migration moves every existing version there with its number, status, recorded changes and public code, and points each run at its moved version.
- easy_flow now depends on lineage, so a host app copies lineage's migrations with `bin/rails lineage_engine:install:migrations` before running easy_flow's new migration.

## [0.56.0] - 2026-12-02

### Added

- A step type can declare the time it holds a run until with `holds_until`, and `run.held_until` reads that time from whatever step type the run is stopped at, with the Wait step declaring it as before.
- `EasyFlow.on_held` is called with the run and the time whenever an advance leaves a saved run held until a time.

## [0.55.0] - 2026-11-19

### Added

- A For each step keeps up to its concurrency of items unfinished at once, and `run.ready_steps` names every step that may run now while `run.next_step` still names one, can stop starting items after one fails under its `stop` rule, fails with a reason when its list is missing, is not a list, or holds more than its item limit of 100 unless set, and runs its items again as a new pass keyed `@pass<n>` when a run reaches it a second time.

## [0.54.0] - 2026-11-19

### Added

- A For each step runs the steps its box holds once per item of a list an earlier step recorded, records each held step's visit under its item number, gives held steps the current item and the same item's earlier outputs as inputs, and records its result, items and passed and failed counts once every item has ended.

## [0.53.0] - 2026-11-18

### Added

- An End card on the canvas, in the run view and in the one-step-per-row phone list shows its mark after the word End, such as "End · published", on one line cut short when the mark is too long, and an End with no mark still reads "End".

## [0.52.0] - 2026-11-18

### Added

- The run view draws the Start and End steps with every line into them, shows Start as done once any step has left pending and an End as done when the host passes it as `ended_at:`, never links either card, and leaves both out when the host passes `start_and_end: false`.

## [0.51.0] - 2026-11-18

### Changed

- A left-to-right canvas and a run's flow view draw the flow as a graph, with steps in columns by stage, every connection drawn as a line labelled with the answer it is taken on, loops routed above the steps, group boxes holding their steps as their own small graph, sideways scrolling for a wide flow, and one step per row with its connections listed on a phone.
- The left-to-right graph keeps at most 64px between a card and the next column, stacks each column's cards just below one another, and runs a line that skips columns just under the columns it passes.

## [0.50.0] - 2026-11-17

### Added

- easy_flow's own step types show a summary line on their step cards, worked out from their settings, such as the comparison a Condition step makes or how long a Wait step waits.
- A host sets `summaries`, a hash of step type to a block given the step, to replace the summary of any step type, easy_flow's own included.
- A `:radio_cards` setting's `options:` lambda that takes one argument is given the step's settings, so its cards follow the step's other settings and change once the admin saves them.

### Changed

- Saving a step clears a radio card choice its other settings no longer offer, instead of refusing the save, and the settings panel shows a notice naming what was cleared.
- Saving a step whose radio card options raise while they are worked out writes the error to the log and is refused with a message in the settings panel naming the setting, instead of a server error.

## [0.49.1] - 2026-11-17

### Fixed

- A left-to-right canvas draws a flow of a few hundred steps in time that grows with the number of steps rather than with its cube.
- A step not yet in a left-to-right flow is drawn as the same compact card as the steps in it.
- Putting one group step inside another is refused with an error, and the flow is left as it was.
- A step whose type's `summarizes_by`, `shows_values`, `shows_code` or `links_to` block raises is drawn without the part that failed, the error is written to the log, and the flow still opens.
- A change that was saved when the canvas then cannot be fetched again says it was saved but the canvas could not be refreshed, at the top of the canvas when no panel is open.
- Drawing the canvas after an edit looks up the version the draft is based on once.
- The canvas sends a top bar button's request to the path the button names, so a new top bar button needs no change on the canvas.
- Remove picture in a step's settings is drawn with keystone's Button as a small secondary button.

### Changed

- easy_flow declares `keystone_ui` `~> 0.27` as a dependency, so a host no longer adds it by itself.
- easy_flow accepts `keystone_ui-react` releases from 0.1.2 up to 0.6.0 only, and its canvas is built with the 0.6.0 JavaScript package.

## [0.49.0] - 2026-11-17

### Added

- Each palette entry lists the outputs its step type declares under `outputs`, each with its `name`, `label` and `type`, and its `values` when they are a fixed list or none when they depend on a drawn step's settings.
- Each palette entry names under `outputs_named_by` the list setting its step type reports one output for each name in, or none when it has no such setting, and `StepType#outputs_named_by` reads it.

## [0.48.0] - 2026-11-16

### Added

- A step type can declare `shows_values(heading, columns:) { |node| ... }` to show a hash of labels and values as a read-only section of the step settings panel, labels in one column beside their values, or two to a row with each label above its value when `columns: true`.
- A step type can declare `shows_code(heading) { |node| ... }` to show a hash of summary lines and code as blocks in the step settings panel, each closed until its line is clicked, with a line wider than the panel scrolling sideways inside its block.
- A step type can declare `links_to { |node| ... }` to show `{ label:, address: }` buttons side by side at the foot of the step settings panel, above Delete step.
- A drawer under the canvas has a Validation tab, counting the flow's problems after its name, that lists an `error` row for each problem with the step's id and sentence and an `ok` row for each check that found nothing, and clicking a row selects its step.
- A host can set `drawer_tabs` to a list of `{ label:, count:, content: }` hashes, or a callable that takes the flow and returns that list, to add its own tabs after Validation, such as Fixtures `12/12`, Flow tests `3/3` and Dry-run, each showing its HTML content.
- On a phone the drawer shows only its tabs until one is tapped, an open drawer covers the canvas, and tapping the open tab again closes it.

### Changed

- The step settings panel is 320 pixels wide, writes the step's id and type in monospace above the step's name, and sets its text at 12 pixels.
- On a phone the step settings panel covers the canvas from edge to edge.
- The flow panel no longer lists the flow's problems, which the drawer's Validation tab lists, and shows the message from Create version or Publish under those buttons.

## [0.47.0] - 2026-11-16

### Added

- A step type can declare a setting with `type: :radio_cards`, whose `options:` give each choice a value, a label and a hint, either as a fixed list or as a lambda that works them out from the app's records.
- The step's settings draw a radio card setting as one keystone radio card per choice with its hint under its label, side by side with each card taking an equal share of the row, and one card per row when the panel is too narrow.
- A radio card setting accepts the value of one of its choices and refuses any other.

### Changed

- The canvas is built against keystone_ui-react 0.5.0.

## [0.46.0] - 2026-11-16

### Added

- A step type can declare `summarizes_by { |node| ... }` to work out a one-line summary from a step's settings, such as `copy_writer@prod` or `role: marketing · 48h`, and the step's card on the canvas shows it under the step's name, in the accent color while the step is selected.
- A step card can show the step's type code above its name, as cards on a left-to-right canvas do.
- A card for a step with problems keeps its red border and counts the problems in red, such as `1 error` or `2 errors`, in place of its summary.

### Changed

- A step card no longer writes each problem's sentence, which the flow panel's list of problems shows.

## [0.45.0] - 2026-11-16

### Added

- The canvas has a top bar showing a back link, the flow's name, the draft's status such as `draft from v14 · unsaved 2 changes`, and a Canvas / Text switch between the canvas and the definition text page, which shows the same bar. On the canvas the bar also holds `This flow`, `Try it`, `Save draft` and a `Publish` button naming the version it will create, such as `Publish v15`. `Save draft` creates a version as Create version does, and both open the flow panel with the result. The status and the Publish label follow each change made on the canvas. On a screen narrower than 640 pixels the bar wraps its back link, name, status and switch onto more lines, and its buttons are reached from an actions menu.
- A host can set `editor_buttons` to a list of `{ label:, address: }` hashes, or a callable that takes the flow and returns that list, to add its own buttons to the top bar, such as Run tests and Dry-run.

### Changed

- The host's back link, or `All flows`, is now a link at the start of the top bar instead of a button at its end.

## [0.44.0] - 2026-11-16

### Added

- The editing canvas shows a step list on its left, on screens 640 pixels and wider, with a search field and every step type the host offers. A host can set `step_groups`, such as `{ "Agents" => [ :question ], "Control" => [ :switch, :wait ] }`, to list its step types under those headings in that order, and the types it puts in no group are listed above the first heading. Typing in the search field keeps only the types whose name holds what was typed. Clicking a type adds the step unconnected, as the add menu does, and dragging a type onto a connection inserts the step on it. While a type is dragged, each connector shows its button to mark where it can be dropped, as it does when a step is dragged. On a left-to-right canvas, each short line shows its insert button while a type or a step is dragged. On a phone the list is hidden and the add menu is unchanged.

## [0.43.0] - 2026-11-15

### Added

- A host page can show a read-only view of where a run stands with `easy_flow_run_view(version, steps: { "outline" => { state: :done, status: "8.2s · $0.04", version: "v9", address: "/runs/1/outline" } }, selected: "outline")`, a view helper every view in the app can call. Each step is a compact card with its type code, name, the version and status line the host supplies, and an edge coloured by its state, done, paused, pending or failed. A paused step's edge is thicker, the selected step's card is ringed, and a card given an address is a link to it. The steps sit left to right as on a left-to-right canvas, a group step's box holds its steps under its header line, a phone-width screen shows one card per row, and the Start and End steps are left out. It has no editing controls. The page loads the `keystone_ui/react` and `easy_flow/canvas` scripts, as the canvas page does.

## [0.42.0] - 2026-11-15

### Added

- A host can set `canvas_direction` to `:left_to_right` to lay its canvas out left to right. Steps sit as compact cards in rows joined by short lines, and a row that reaches the edge of the canvas goes on in a new row below it. Each branch or loop that leads anywhere but the step beside it, and each branch that carries an answer, is written on its step's card as the answer, an arrow and the step it leads to. A group step's box takes a row of its own, with the steps it holds in a row under its header line. On a screen narrower than 640 pixels each step sits on a row of its own. Hosts that set nothing keep the top-to-bottom canvas.

## [0.41.0] - 2026-11-15

### Added

- A step type can declare `holds_steps`, such as a host's own "for each" step. The canvas draws a step of that type as a dashed box with its header line at the top and the steps it holds inside. The header line is the step type's code followed by each filled-in setting as `name: value`, or `name value` for a number setting, joined by ` · `, and it sits right above the first step the box holds with no connection drawn between them, and a host that hides step type codes sees the type's name and the settings' labels instead. Clicking the header opens the step's settings.
- An admin moves a step into a group step's box by dragging it onto the box, and out of it by dragging it onto the canvas outside the box. Moving a step in or out changes which steps the group holds and leaves its connections as they were. The group step lists the ids of the steps it holds under `holds` in the flow's document, and removing a step takes it out of the group that held it.
- A run reaching a group step passes straight on along its connection, and the steps it holds run once like any other steps. Flows with no group step load and run as before.

## [0.40.0] - 2026-11-11

### Added

- A host can set `on_publish` to a callable that takes a flow, such as `->(flow) { RecountJob.perform_later(flow.id) }`. easy_flow calls it each time a new version of one of that host's flows goes live, whether an admin pressed Publish on the canvas or the app published the flow itself. Publishing a version that is already live does not call it, and a host that sets none publishes as before.

## [0.39.0] - 2026-11-09

### Added

- A host can set `back_link` to a callable that takes the flow being shown and returns its `label` and `address`, such as `->(flow) { { label: "Funnel", address: "/funnels/#{flow.owner_id}" } }`. Each flow's canvas then shows the back link worked out for that flow. A host that sets one fixed hash keeps the same back link on every flow's canvas.

## [0.38.0] - 2026-11-07

### Added

- A host can set `marks_ends = true` to have its admins mark each End step as success or failure. The End step's settings then show a Mark with those two choices, and publishing one of that host's flows with an End left unmarked is refused with "End needs a value for Mark", shown on that End's card. Other hosts' End steps show no mark and publish as they did.
- `EasyFlow::Run#end_mark` gives the mark of the End step a run reached, as `"success"` or `"failure"`. A run that has not reached an End, or that reached one left unmarked, such as one on a version published before its host asked for marks, gives `nil`.

## [0.37.0] - 2026-11-05

### Fixed

- An input given `run:` and asking for an output the earlier step did not report now gives no value, so the host's own check for a missing value can refuse it. A plain recorded value is read only under the single output its step type declares, by an input naming no output, or from a step whose type declares no outputs or is not registered. A call to `EasyFlow::Inputs.values_of` with no `run:` and every comparison step read a plain value under any output name, as they did.

## [0.36.0] - 2026-11-05

### Added

- An input can take its value from the run's owner, at a Read data or Write data step and at any step type that includes `EasyFlow::Inputs`. An admin ticks `The run's owner` on the input's entry on the canvas, which is stored as `{ "name" => "item", "from_run_owner" => true }`, and the input gives the owner's id. A flow that saves no runs, or a run with no owner, gives no value and raises nothing. A run started by a Flow step has its parent's owner, so it gives the same id.
- A step type's `process` can declare `run: nil` to be given the stored run, and gets `nil` in a flow that saves no runs. `process(node, state)` keeps working as it did.
- `EasyFlow::Inputs.values_of(node, state)` takes an optional `run:`. Called with only the two arguments it keeps working, and an input marked as the run's owner then gives no value.

## [0.35.0] - 2026-11-05

### Added

- A step type can give a setting a one-sentence explanation with `explanation:` on `setting`, including a setting inside a list. It shows under that setting in the step's settings. A setting with none looks as it did. The canvas payload's palette entries carry `explanations` and `record_explanations`.
- A host can set `setting_explanations` to give its own explanation for one setting of one step type, such as `{ multiple_select: { category: "The round this question counts toward.", "answers.weight" => "Points this answer adds to the score." } }`, with a setting inside a list named by the list and the setting joined with a dot. It shows in place of the step type's own, and a setting it gives none for shows the step type's own. A host that does not set it sees no change.

### Changed

- On every host, each canvas warning on a step's card and in the flow panel is now a sentence that names the step, says what is wrong and says what to do, such as `Passed on Check the new test fails leads nowhere. Connect it to the step that should come next.` A step with no name of its own is named by its step type's name, never its id. No warning shows an underscore, so one typed into a name or an answer value shows as a space.
- The `error` text from a refused Create version or Publish keeps its `Cannot publish:` start and now lists those same sentences, joined by spaces instead of commas. A refused edit's `error` text is worded the same way. Code that matched the old text must read the problem symbols instead.
- The warning about unconnected steps now also says what to do, and names a step with no name of its own by its step type's name. Each entry under `unconnected` gains `name`, and its `id` and `label` are unchanged.
- What counts as a problem, what blocks saving and publishing, `EasyFlow::Violation` and the `node`, `problem` and `detail` values in the canvas payload are unchanged. Each violation in the payload gains `sentence`.

## [0.34.0] - 2026-11-05

### Changed

- Pressing Create version or Publish on a flow with an unconnected step no longer stops at a refusal, on every host. The flow panel names each step that will be removed and offers to remove them or cancel. Cancelling changes nothing. Accepting first saves the flow as it stood, unconnected steps included, as a version that stays a draft, then removes the steps and creates or publishes the next version, so one acceptance adds two version numbers. The history shows `Removed unconnected` with each step's name, and a builder can return to the draft version to get the steps back. Undo after accepting brings the steps back to the working document and leaves the versions as they are.
- The server decides what is unconnected each time and removes steps only when the request names exactly those steps, otherwise it warns again. A request that names none is refused with the same status and text as before and also carries the list under `unconnected`.
- A problem only on a step being removed no longer blocks Create version or Publish. A problem on a step that stays still does, and so does a step that stays whose list entry reads a step being removed. A second start step is never removed.
- `EasyFlow::Definition#publish`, `#create_version` and `EasyFlow::Validator#violations` are unchanged, so code that publishes without the canvas removes nothing, and `violations` still lists every unconnected step as `unreachable`.

## [0.33.0] - 2026-11-04

### Added

- A host can set `always_show_insert_buttons = true` to show each connection's button for inserting a step on its canvas without the pointer over the connection. A connection's label then sits to the right of the line so the button does not cover it. The setting is off by default, and a host that does not set it sees no change.
- A host can set `hide_step_type_codes = true` to hide step type code names on its canvas. The add menu then lists each step type by its name alone, and a step's box shows its step type's name in place of the code name. A step with no name of its own is headed by its step type's name. With none set, the add menu and step boxes show the code names as before. The settings panel still shows a step's id and code name.
- A step with a picture shows `Has a picture` on its box on the canvas, on every host.
- A host can set `publish_note` to a sentence shown directly under the Publish button in its flow panel. With none set, the panel shows no note.
- A host can set `back_link = { label: "Games", address: "/admin/games" }` to show a button with that label and address in its builder header in place of `All flows`. With none set, the header shows `All flows`.
- New built-in step types Read data (`:read_data`) and Write data (`:write_data`). An app sets `EasyFlow.data_source` to an object answering `reads`, `writes` and `carry_out(name, values)`, and an admin picks from those lists on the canvas. With none set, the steps offer no choices. A host that sets no `offers` now shows both on its add menu.
- A Read data or Write data step takes named inputs, each a fixed value or an output of an earlier step, and an input reads the most recent visit of a step reached more than once.
- A Read data or Write data step runs in its own nested transaction. A hash answer is recorded as named outputs and any other answer under `answer`, and the step follows its `passed` connection. A raised error rolls back what the call changed, records its message as `reason` and follows the `failed` connection.
- A step type of the app's own can `include EasyFlow::Inputs` for the same inputs setting and read the values with `EasyFlow::Inputs.values_of(node, state)`.
- A Read data or Write data step in a flow that keeps nothing or keeps the run only once it finishes tells the visitor "Data can only be read or written in a flow that saves its runs." when the run reaches it. The visitor cannot go on and the app is not called. A preview of a flow runs this way too.

### Changed

- The flow panel shows Create version and Publish above its lists of problems and changes, on every host. Definition and Edit details stay at the bottom of the panel.
- Several saves to the same step in a row show as one line in the flow panel's changes list, named by the step's latest name, on every host. The history of versions still lists every change a version captured.

### Fixed

- A step whose type its host no longer offers opens with all its settings and can be saved. It used to open with none. The type still stays out of the add menu.

## [0.32.1] - 2026-11-04

### Fixed

- On SQLite, the migration that removes a flow's stored kind no longer changes rows in other tables. It used to delete each row whose foreign key to a flow deletes the row with the flow, and clear each foreign key to a flow that is set to null with the flow.

### Upgrading

An app on SQLite that copied the 0.32.0 migration and has not run it must change its copy before running it. `bin/rails easy_flow:install:migrations` does not change it, since a migration the app already has under the same name is skipped.

Open the file in `db/migrate` ending in `remove_kind_from_easy_flow_definitions.easy_flow.rb`, and add this line as the first line inside the class:

```ruby
disable_ddl_transaction!
```

Do this before any SQLite database runs the copy, and commit the change so every environment runs the changed copy.

An app that has not copied the migration yet gets the corrected one from `bin/rails easy_flow:install:migrations`. An app on Postgres changes nothing, since Postgres keeps these rows with or without the line.

An app that already ran the 0.32.0 migration on SQLite has lost:

- Every row in another table whose foreign key to a flow deletes the row with the flow, and every row that was deleted in turn because it referenced one of those rows.
- The value of every foreign key to a flow that is set to null with the flow. Those rows remain with the field empty.

Flows, versions and runs were kept. This fix does not restore what was lost, and neither does rolling back or running the migration again. The only way to get those rows back is a backup taken before the run.

Add the line above to that app's copy too, since rolling the copy back and running it again empties those tables again.

## [0.32.0] - 2026-11-04

### Removed

- A flow no longer has a kind. The new flow page does not ask for one and the flow list has no column for it.
- `EasyFlow::Definition` no longer has a `kind` attribute, the `scored` and `guide` scopes, or the `scored?` and `guide?` methods.

### Upgrading

Code that still sets `kind` on a flow must stop before the app upgrades, and so before it runs the new migration. `EasyFlow::Definition.create!(kind: "guide")` raises `ActiveModel::UnknownAttributeError` from this version on, whether or not the migration has run. A test fixture that sets `kind` fails once the migration has run.

The stored field is gone once an app copies and runs the new migration, which deletes each flow's stored value:

```bash
bin/rails easy_flow:install:migrations
bin/rails db:migrate
```

Deploy the upgraded gem first, and copy and run the migration in a later deploy. A process still running the earlier version cannot create a flow once the column is dropped, and one that boots after the drop raises on every use of a flow. The upgraded version never reads or writes the column, so it keeps working while the column is dropped.

An app using alembic that has not yet run alembic's migration moving flows onto easy_flow must run it on the earlier easy_flow version first. That migration copies the field, and it fails on any existing flow once the field is gone.

Rolling the migration back restores an empty nullable column, and the stored values do not return.

## [0.31.0] - 2026-10-29

### Added

- A host's picture store can refuse a file by raising `EasyFlow::PictureRefused` with a message, and the author sees that message on the canvas while the step keeps its earlier picture.
- The canvas's step inspector shows why the last change was refused, since the side panel that shows refusals is hidden while a step is open.

## [0.30.0] - 2026-10-29

### Added

- A host can set `EasyFlow.picture_store` to a store that keeps a picture for a flow with `keep(file, flow:)` and gives its address with `url_of(reference)`.
- An admin can add a picture to a question, multiple select or fill-in-the-blank step on the canvas, see it, and remove it, and the step keeps only the store's reference to it as its `picture` setting.
- An admin who chooses a picture when the host has set no picture store is told pictures cannot be added yet, and the step is left unchanged.
- A visitor sees a question, multiple select or fill-in-the-blank step's picture above the question, taken from the flow version their run is playing, with alternative text naming it as the question's picture.
- The object a step's drawing receives for those three step types carries `picture_url`, so a host or another gem can draw the picture on its own pages.

## [0.29.0] - 2026-10-24

### Added

- A host can draw a single-choice, multiple-select or fill-in-the-blank step with an answer already chosen by passing `chosen` to its drawing, and the step is drawn blank as before when none is passed.

## [0.28.0] - 2026-10-20

### Added

- A Play flows step (`play_flows`) lists several of the owner's flows, offers a visitor each one not yet played, plays the one they pick as an inner run of their run, brings them back to the step when it ends, and moves the run on once every listed flow that can run has been played.
- Publishing is refused while a Play flows step lists a flow that no longer exists, and in a host that names an owner, saving the step or publishing its flow is refused while it lists another owner's flow.
- A step type can declare `plays_the_picked_flow`, so a visitor's answer at it starts the flow it names as an inner run, and `comes_back_while`, so a run returns to the step under its next visit while a rule holds.

### Fixed

- In a host that names an owner, a Flow step may only name a flow belonging to the owner of the flow it sits in, so the canvas refuses to save one naming another owner's flow and refuses to publish a flow that holds one.
- A run in such a host refuses to start another owner's flow from a Flow step, or from a step whose flow the host chooses from the run, instead of playing it.
- Hosts that name no owner save, publish and run Flow steps as before.
- A Flow step whose inner flow ends on an End step with no output records "ended" and its parent run moves on, and the canvas offers an "ended" connection out of that Flow step.
- Counting the questions left in a run finishes on a flow that loops back to an earlier step, and counts each question ahead once.

## [0.27.0] - 2026-10-20

### Added

- A visitor whose stored run reaches a Flow step is taken to the first unanswered step of the inner run it started, and a visitor who opens the parent run's address while that inner run is unfinished is taken there too.
- A visitor who finishes an inner run is taken back to the parent run, which moves on without waiting for its background job and shows its next step.
- A controller that subclasses the visitor pages takes visitors into and out of inner runs at its own run addresses.

### Fixed

- A branching step reads only the answers recorded before it on the run's path, so a Condition that checks whether a Flow step further along has ended sees it as unplayed until the run has passed it.

## [0.26.0] - 2026-10-20

### Added

- A Multiple select step (`multiple_select`) asks a question whose answers each carry a value, a label and a weight, lets the visitor tick several, and records every value ticked.
- A Fill in the blank step (`fill_in_the_blank`) asks a question the visitor answers by typing, records the text as typed, and keeps its list of accepted answers off the visitor's page.
- An admin can set a category on either step and mark either one required, and a required one refuses an empty answer with a message saying why.

## [0.25.0] - 2026-10-20

### Added

- A host can set `finds_flows_across_owners = true` so its visitor pages find a flow by its public code and a run by its public code among every owner's flows in that host. The visitor pages then link to a flow at its public code instead of its slug.
- A host that leaves the setting off finds flows on its visitor pages by slug among the current owner's flows exactly as before, and the admin pages list, open and preview only the current owner's flows whether the setting is on or off.

## [0.24.0] - 2026-10-12

### Added

- Flows and flow versions take a random code from the public_code gem. In an app that has run the `AddPublicCodeToEasyFlowDefinitions` and `AddPublicCodeToEasyFlowVersions` migrations, every flow management address carries the flow's code, returning to an earlier version is addressed by that version's code, and a numbered flow address is not found.
- An app that has not run those migrations keeps addressing and finding flows and versions by id exactly as before.

### Upgrading

To switch an app's flows and versions to codes, copy and run the new migrations, then restart the app:

```
bin/rails easy_flow:install:migrations
bin/rails db:migrate
```

A host that finds an easy_flow flow by its address, such as alembic, has to move to a release that finds it by code at the same time.

## [0.23.0] - 2026-10-12

### Added

- Flow runs take a random code from the public_code gem. In an app that has run the `AddPublicCodeToEasyFlowRuns` migration, every run address carries the run's code, runs are found by it, and a numbered run address is not found.
- An app that has not run that migration keeps addressing and finding runs by id exactly as before.

### Upgrading

To switch an app's runs to codes, copy and run the new migration, then restart the app:

```
bin/rails easy_flow:install:migrations
bin/rails db:migrate
```

A host that overrides `run_address` and `find_run` keeps the addresses it builds.
