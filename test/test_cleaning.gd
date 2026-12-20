extends GutTest
## Self-cleaning (plan Phase 3 step 5b, design §5.4): an idle ant starting a
## rest sometimes cleans its antennae and legs (Ant.act &"cleaning") for
## clean_min_seconds to clean_max_seconds, never longer than the rest.
## Workers, drones and the queen clean. It's look only: the farm runs exactly
## the same with cleaning on or off.

const MINUTE := 600  # steps


func _tuning(chance: float) -> TuningValues:
	var t := TuningValues.new()
	t.clean_chance = chance
	return t


## Runs `f` for `steps` steps and calls `check` with each ant every step.
func _watch(f: Farm, steps: int, check: Callable) -> void:
	for i in steps:
		f.step()
		for a in f.ants:
			check.call(a)


func test_resting_idle_ants_clean() -> void:
	var f := Farm.new(3, _tuning(1.0))
	var seen := []
	_watch(f, 5 * MINUTE, func(a: Ant) -> void:
		if a.act == &"cleaning" and not seen.has(a):
			seen.append(a))
	assert_gte(seen.size(), 3, "several ants clean")


func test_cleaning_only_while_resting_idle() -> void:
	var t := _tuning(1.0)
	t.clean_min_seconds = 20.0
	t.clean_max_seconds = 60.0  # longer than most rests: cut to fit
	var f := Farm.new(3, t)
	var problems: Array[String] = []
	var cleaning := [0]  # an array: a lambda can't change an outer int
	_watch(f, 10 * MINUTE, func(a: Ant) -> void:
		if a.act != &"cleaning":
			return
		cleaning[0] += 1
		if a.job != &"idle":
			problems.append("step %d: cleaning on job %s" % [f.steps, a.job])
		if a.is_walking():
			problems.append("step %d: cleaning while walking" % f.steps)
		if a.wait <= 0.0:
			problems.append("step %d: cleaning past the end of the rest" % f.steps))
	assert_gt(cleaning[0], 0, "they clean")
	assert_eq(problems.slice(0, 5), [] as Array[String], "problems: %d" % problems.size())


func test_a_clean_lasts_between_min_and_max_seconds() -> void:
	var t := _tuning(1.0)
	t.rest_min_seconds = 20.0  # rests longer than a clean, so none are cut
	t.rest_max_seconds = 30.0
	var f := Farm.new(3, t)
	var runs := {}  # ant -> steps cleaning in a row
	var lengths: Array[int] = []
	_watch(f, 10 * MINUTE, func(a: Ant) -> void:
		if a.act == &"cleaning":
			runs[a] = runs.get(a, 0) + 1
		elif runs.has(a):
			lengths.append(runs[a])
			runs.erase(a))
	assert_gt(lengths.size(), 5, "they clean")
	var lo := roundi(t.clean_min_seconds / Farm.STEP_SECONDS)
	var hi := roundi(t.clean_max_seconds / Farm.STEP_SECONDS)
	for n in lengths:
		assert_between(n, lo, hi, "a clean lasts %d steps" % n)


func test_no_cleaning_with_chance_zero() -> void:
	var f := Farm.new(3, _tuning(0.0))
	var cleaning := [0]  # an array: a lambda can't change an outer int
	_watch(f, 5 * MINUTE, func(a: Ant) -> void:
		if a.act == &"cleaning":
			cleaning[0] += 1)
	assert_eq(cleaning[0], 0)


func test_the_queen_and_drones_clean_too() -> void:
	var f := Farm.new(3, _tuning(1.0))
	f.add_drone()
	var kinds := {}
	_watch(f, 10 * MINUTE, func(a: Ant) -> void:
		if a.act == &"cleaning":
			kinds[a.kind] = true)
	assert_true(kinds.has(&"worker"), "workers clean")
	assert_true(kinds.has(&"drone"), "drones clean")
	assert_true(kinds.has(&"queen"), "the queen cleans")


## What the farm looks like to everything but the view.
func _fingerprint(f: Farm) -> Array:
	var out := [f.steps, f.colony.eaten, f.colony.young.size(), f.loose_cells]
	for a in f.ants:
		out.append([a.kind, a.pos, a.job, a.stage, a.wait, a.load, a.carrying])
	return out


func test_cleaning_changes_nothing_else() -> void:
	var off := Farm.new(7, _tuning(0.0))
	var on := Farm.new(7, _tuning(1.0))
	for i in 20:
		for j in MINUTE:
			off.step()
			on.step()
		if _fingerprint(off) != _fingerprint(on):
			fail_test("the farms differ after %d min" % (i + 1))
			return
	pass_test("the same farm with cleaning on or off")
