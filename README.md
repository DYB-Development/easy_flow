# easy_flow
Guided, versioned, branching flows for Rails apps

## For each

A For each step (`:for_each`) is drawn on the canvas as a dashed box. It runs the steps inside the box once for each item of a list an earlier step recorded, starting items in list order. It runs only in a flow that saves its runs, and a flow that keeps nothing tells the visitor so.

Its settings:

- `list` names the list as `<step>.<output>`, such as `outline.variants`, or as the step id alone when that step recorded the array as its whole value.
- `concurrency` is how many items may be unfinished at the same time. With none set, items run one at a time.
- `on_item_failure` is `continue` or `stop`. Under `continue`, a failed item ends only that item. Under `stop`, no item starts after an item has failed, and the items already running are allowed to end.
- `item_limit` is the most items the list may hold. With none set, the limit is 100.

Each visit of a held step is recorded under its item number, counting from 1, such as `write@item2`, and a further visit inside the same item adds the visit number, such as `write@item2@2`. A held step's input can tick `The current item` to receive that item's value from the list. An input naming another held step receives that step's output for the same item. An item ends when its steps leave the box, or when a held step routes to `failed`. An item counts as running once one of its held steps has a recorded visit.

### Steps ready now

`run.next_step` names one step, as it always has. `run.ready_steps` names every step that may run now. Outside a For each step it holds the next step alone. Inside one it holds the next held step of each unfinished item, never more than `concurrency` of them, in list order.

```ruby
run.ready_steps.map(&:id)
# => ["write@item1", "write@item2", "write@item3"]
step = run.next_step
step.id
# => "write@item1"
inputs = EasyFlow::Inputs.values_of(step, run.state, run: run)
run.record("write@item2", { "result" => "passed" })
run.advance
run.ready_steps.map(&:id)
# => ["write@item1", "write@item3", "write@item4"]
```

`run.advance` runs every acting step among the ready steps, not only the first.

### What it records

Once every item has ended, the For each step records these outputs under its own id:

- `result` is `passed` when no item failed, and `failed` otherwise.
- `items` holds one entry per item that ran, mapping each held step the item reached to its latest value.
- `passed` and `failed` count the items.
- `reason` says why the step failed when its list could not be run.

A step after the box reads them through an input that names the For each step and one of those outputs. An empty list runs no items, records `items` as an empty list, and the run goes on to the step after the box.

The run leaves the box on the connection that leaves it from a held step. Under `stop`, once an item has failed and the running items have ended, the run leaves on the `failed` connection of the held step that failed.

### A list that cannot be run

The step starts no item and records `result` as `failed` with a `reason` when:

- the earlier step recorded no value under the named output, such as `The step outline recorded no value under variants.`
- the value is not a list, such as `The list outline.variants is text, not a list.`, naming text, a number or a hash.
- the list holds more items than `item_limit`, such as `The list outline.variants holds 120 items, more than the limit of 100.`

The run then leaves on a `failed` connection that leaves the box from a held step. With none, the run stops there, as it does after any failed step with no `failed` connection.

### Reaching it again

A run that comes back to a For each step, through a later step that loops back to it or to a step before it, runs the held steps again for each item of the list as it stands then. The second pass records its visits with a pass number after the item, such as `write@item2@pass2` and `write@item2@pass2@2`, and the third pass with `pass3`. The first pass's keys carry no pass number. The For each step records each pass's outputs under its own visit, `variants` for the first and `variants@2` for the second, so both stay readable, and a step after the box reads the latest pass. A held step's input naming another held step reads that step's output for the same item in the same pass.

## Reading a stored run

Each step visit of a run is stored as its own step record, `EasyFlow::StepRecord`, holding the visit's outputs, its run counts and the time it was completed. Saving a step writes only that step's record.

A step record's `inputs` hold a pointer to each earlier visit and output the step read, not a copy of the value. `step_record.input_values` reads those values back through the pointers.

A run keeps its next step, its ready steps and its ending, worked out each time a step is saved. These calls read what the run kept and load no step's outputs:

- `run.next_step` names the step the run is stopped at.
- `run.ready_steps` names every step that may run now.
- `run.ended_at_end?`, `run.stopped_on_loop`, `run.output` and `run.end_mark` say how the run ended.
- `run.recorded_key?(step_id)` says whether the run holds one visit key.

`run.next_step(run.recorded)` and `run.ready_steps(run.recorded)` give the same answer, but first read every step record of the run. Code that runs once per step, or once per run in a list, calls them with no argument.

To read a step's named inputs from a stored run, pass `run.state`, which reads only the visits the step names:

```ruby
step = run.next_step
EasyFlow::Inputs.values_of(step, run.state, run: run)
```

A step is given and reads only the outputs of the earlier steps it names as inputs.

`run.value_at(key)` reads the value of one visit by its visit key and loads no other visit. It returns nothing when the run holds no such visit:

```ruby
run.value_at("write@item1")
# => {"text" => "Hello"}
```

`run.latest_visit(step_id)` reads a step's latest visit and loads no other visit. It returns the visit key and its value, or nothing when the step has no visit:

```ruby
run.latest_visit("write")
# => ["write@item2", {"text" => "Hello again"}]
```

`run.last_visit` reads the last recorded visit and loads no other visit. It returns the visit key and its value, or nothing when the run holds no visit:

```ruby
run.last_visit
# => ["write@item2", {"text" => "Hello again"}]
```

`run.visit_keys` lists the run's visit keys without their values and loads no visit's outputs:

```ruby
run.visit_keys
# => ["write", "write@item2"]
```

`run.recorded`, `run.completed_at`, `run.stored_visits` and `run.walked(...)` read every step record of the run. Use them where the whole run is needed, such as a completion page or a summary of every answer.

The kept answers are worked out when a step is saved. A step type of the app's own whose `route` reads data outside the run keeps the answer worked out at that save, and a change to that data is not seen until the run's next save.

Code that wrote a run's `recorded` column directly calls `run.store_visits(hash)` instead, which replaces the run's step records with the visits given and works out its kept answers again.

### Upgrading to step records

Two migrations come with this change. A host copies them in with `bin/rails easy_flow:install:migrations` and runs them:

- The first adds the step records table and the run's kept-answer columns. Its column changes are marked checked for a host that uses strong_migrations.
- The second moves every run saved before 0.62.0 into step records. It cannot be run back.

A run saved before 0.62.0 and not yet moved keeps working, and works out its answers from its whole run on every call.
