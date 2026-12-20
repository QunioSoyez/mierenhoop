extends GutTest
## Greeting (plan Phase 3 step 5a, design §5.4): two ants meeting head-on
## sometimes stop for about a second and touch antennae. Not the same pair
## again within greet_repeat_seconds, one ant not again within
## greet_ant_seconds, and a greeting never blocks a job for more than 2 s.
## Workers and drones greet; the queen and flying drones never do.

const MINUTE := 600  # steps


func _tuning(chance: float = 1.0) -> TuningValues:
	var t := TuningValues.new()
	t.start_workers = 0
	t.start_piles = 0
	t.greet_chance = chance
	return t


## An ant of `kind` at surface column x, walking to surface column to_x.
func _walker(f: Farm, x: float, to_x: float, kind: StringName = &"worker") -> Ant:
	var a := f.add_drone() if kind == &"drone" else f.add_worker()
	a.next_meal = 1 << 30  # no meals during the test
	_go(f, a, x, to_x)
	return a


func _go(f: Farm, a: Ant, x: float, to_x: float) -> void:
	a.pos = Vector2(x, -0.5)
	a.prev_pos = a.pos
	a.wait = 0.0
	a.walk(f.tunnels.route(a.pos, Vector2(to_x, -0.5)))


## Steps until both ants have stopped walking (or `limit` steps). Returns the
## greetings seen as [step, ant, ant].
func _run(f: Farm, limit: int) -> Array:
	var seen := []
	for i in limit:
		f.step()
		for pair in f.greeted_now:
			seen.append([f.steps, pair[0], pair[1]])
	return seen


func test_ants_meeting_head_on_greet() -> void:
	var f := Farm.new(3, _tuning())
	var a := _walker(f, 60.5, 90.5)
	var b := _walker(f, 80.5, 50.5)
	var greeted := false
	for i in 100:
		f.step()
		if a.act == &"greeting":
			greeted = true
			break
	assert_true(greeted, "they greet")
	assert_eq(b.act, &"greeting", "both of them")
	assert_lte(a.pos.distance_to(b.pos), f.tuning.greet_distance + 0.01, "close together")
	assert_true(a.pos.x < b.pos.x, "before they pass")


func test_greeting_pauses_then_the_walk_goes_on() -> void:
	var f := Farm.new(3, _tuning())
	var a := _walker(f, 60.5, 90.5)
	var b := _walker(f, 80.5, 50.5)
	while a.act != &"greeting":
		f.step()
	var at := a.pos
	var steps := 0
	while a.act == &"greeting":
		assert_eq(a.pos, at, "it stands still while greeting")
		f.step()
		steps += 1
	assert_eq(steps, roundi(f.tuning.greet_seconds / Farm.STEP_SECONDS), "it greets for greet_seconds")
	assert_eq(a.job, &"idle")
	while a.is_walking() or b.is_walking():
		f.step()
	assert_eq(a.pos, Vector2(90.5, -0.5), "then it walks on to where it was going")
	assert_eq(b.pos, Vector2(50.5, -0.5))


func test_ants_going_the_same_way_dont_greet() -> void:
	var f := Farm.new(3, _tuning())
	_walker(f, 60.5, 90.5)
	_walker(f, 62.5, 95.5)
	assert_eq(_run(f, 100), [], "no greeting")


func test_no_greeting_with_chance_zero() -> void:
	var f := Farm.new(3, _tuning(0.0))
	_walker(f, 60.5, 90.5)
	_walker(f, 80.5, 50.5)
	assert_eq(_run(f, 100), [], "no greeting")


func test_drones_greet_too() -> void:
	var f := Farm.new(3, _tuning())
	var d := _walker(f, 60.5, 90.5, &"drone")
	_walker(f, 80.5, 50.5)
	var seen := _run(f, 100)
	assert_eq(seen.size(), 1, "one greeting")
	assert_true(seen.size() == 1 and d in [seen[0][1], seen[0][2]], "with the drone")


func test_the_queen_never_greets() -> void:
	var f := Farm.new(3, _tuning())
	var q := f.queen
	q.pos = Vector2(80.5, -0.5)
	q.prev_pos = q.pos
	q.wait = 0.0
	q.walk(f.tunnels.route(q.pos, Vector2(50.5, -0.5)))
	_walker(f, 60.5, 90.5)
	assert_eq(_run(f, 100), [], "no greeting")


func test_the_same_pair_waits_before_greeting_again() -> void:
	var t := _tuning()
	t.greet_ant_seconds = 0.0  # only the pair rule
	var f := Farm.new(3, t)
	var a := _walker(f, 60.5, 90.5)
	var b := _walker(f, 90.5, 60.5)
	var starts: Array[int] = []
	for i in 3 * MINUTE:
		f.step()
		if not f.greeted_now.is_empty():
			starts.append(f.steps)
		# Back and forth between columns 60 and 90, meeting every 6 s or so.
		for x: Ant in [a, b]:
			if not x.is_walking() and x.act == &"":
				_go(f, x, x.pos.x, 150.5 - x.pos.x)
	assert_gte(starts.size(), 3, "they keep meeting and greeting: %s" % [starts])
	var gap := roundi(t.greet_repeat_seconds / Farm.STEP_SECONDS)
	for i in range(1, starts.size()):
		assert_gte(starts[i] - starts[i - 1], gap, "not again within greet_repeat_seconds: %s" % [starts])


func test_an_ant_waits_before_greeting_anyone_else() -> void:
	var f := Farm.new(3, _tuning())
	var a := _walker(f, 60.5, 100.5)
	_walker(f, 75.5, 40.5)
	_walker(f, 80.5, 40.5)  # right behind the first one it meets
	var seen := _run(f, 150)
	assert_eq(seen.size(), 1, "only the first meeting is a greeting: %s" % [seen])
	assert_true(seen.size() == 1 and a in [seen[0][1], seen[0][2]])


func test_a_greeting_never_lasts_over_2_seconds() -> void:
	var t := _tuning()
	t.greet_seconds = 5.0
	var f := Farm.new(3, t)
	var a := _walker(f, 60.5, 90.5)
	_walker(f, 80.5, 50.5)
	while a.act != &"greeting":
		f.step()
	var steps := 0
	while a.act == &"greeting":
		f.step()
		steps += 1
	assert_eq(steps, roundi(Farm.GREET_MAX_SECONDS / Farm.STEP_SECONDS), "capped at 2 s")


## A busy colony that greets at every chance: no ant greets for over 2 s at a
## time, no pair greets twice within greet_repeat_seconds, the queen and
## drones in the air never greet.
func test_a_busy_colony_greets_within_the_rules() -> void:
	var t := TuningValues.new()
	t.start_workers = 30
	t.greet_chance = 1.0
	var f := Farm.new(7, t)
	for i in 2:
		f.add_drone()
	var max_steps := roundi(Farm.GREET_MAX_SECONDS / Farm.STEP_SECONDS)
	var gap := roundi(t.greet_repeat_seconds / Farm.STEP_SECONDS)
	var run := {}  # ant -> greeting steps in a row
	var last := {}  # [ant, ant] ids sorted -> step greeted
	var count := 0
	var problems: Array[String] = []
	for i in 20 * MINUTE:
		f.step()
		for pair in f.greeted_now:
			count += 1
			var ids := [pair[0].get_instance_id(), pair[1].get_instance_id()]
			ids.sort()
			if last.has(ids) and f.steps - last[ids] < gap:
				problems.append("step %d: same pair again after %d steps" % [f.steps, f.steps - last[ids]])
			last[ids] = f.steps
		for a in f.ants:
			if a.act != &"greeting":
				run.erase(a)
				continue
			if a == f.queen:
				problems.append("step %d: the queen greets" % f.steps)
			if a.flying:
				problems.append("step %d: a drone greets in the air" % f.steps)
			run[a] = run.get(a, 0) + 1
			if run[a] > max_steps:
				problems.append("step %d: %s greeting for %d steps" % [f.steps, a.kind, run[a]])
		if problems.size() > 10:
			break
	gut.p("greetings in 20 min: %d" % count)
	assert_eq(problems, [] as Array[String], "problems: %s" % [problems])
	assert_gte(count, 10, "they do greet")
