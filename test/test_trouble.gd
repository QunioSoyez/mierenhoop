extends GutTest
## Trouble (plan Phase 2 round 5, design §5.6): dirty at 15 or more bodies
## (lying, carried and in the waste corner), hungry after 2 hours with no food
## anywhere (piles, stores and carried crumbs). One shared effect, never added
## up: every ant walks at 70% speed, the queen stops laying, workers and drones
## age 1.5x. Feeding or cleaning ends its trouble at once.

const MINUTE := 600  # steps
const HOUR := 36000


func _farm(seed_value: int = 1, workers: int = 8, piles: int = 1, t: TuningValues = null) -> Farm:
	if t == null:
		t = TuningValues.new()
	t.start_workers = workers
	t.start_piles = piles
	var f := Farm.new(seed_value, t)
	f.dig_start_now()
	return f


func _run(f: Farm, steps: int) -> void:
	for i in steps:
		f.step()


func _workers(f: Farm) -> Array[Ant]:
	var out: Array[Ant] = []
	for a in f.ants:
		if a.kind == &"worker":
			out.append(a)
	return out


## Bodies lying on the surface, so the farm is dirty without losing workers.
func _add_bodies(f: Farm, n: int) -> void:
	for i in n:
		f.colony.bodies.append(Colony.Item.new(&"body", Vector2(20.5 + i, -0.5), &"worker"))


## Every crumb on piles and in stores is eaten at once (no ant is involved, so
## the crumb balance holds). Only call it before any ant has reserved one.
func _eat_everything(f: Farm) -> void:
	for p in f.colony.piles:
		f.colony.eaten += p.crumbs
	f.colony.piles.clear()
	for id in f.colony.stores:
		f.colony.eaten += f.colony.stores[id].crumbs
		f.colony.stores[id].crumbs = 0


## A farm in the given trouble: &"none", &"dirty", &"hungry" or &"both".
## Hungry comes quickly through a short hungry_hours (36 s).
func _farm_in(trouble: StringName, seed_value: int) -> Farm:
	var t := TuningValues.new()
	t.hungry_hours = 0.01
	var f := _farm(seed_value, 8, 0 if trouble in [&"hungry", &"both"] else 1, t)
	if trouble in [&"dirty", &"both"]:
		_add_bodies(f, 15)
	_run(f, MINUTE)
	return f


## How far ant `a` walks in one step on a long straight surface path.
func _one_step_walk(f: Farm, a: Ant) -> float:
	a.wait = 0.0
	a.pos = Vector2(10.5, -0.5)
	a.walk(PackedVector2Array([Vector2(200.5, -0.5)]))
	f.step()
	return a.pos.distance_to(Vector2(10.5, -0.5))


func test_trouble_defaults_match_design() -> void:
	var t := TuningValues.new()
	assert_eq(t.dirty_at, 15)
	assert_almost_eq(t.hungry_hours, 2.0, 0.0001)
	assert_almost_eq(t.trouble_speed, 0.7, 0.0001)
	assert_almost_eq(t.trouble_aging, 1.5, 0.0001)


func test_a_new_farm_has_no_trouble() -> void:
	var f := _farm(1, 8)
	_run(f, MINUTE)
	assert_false(f.dirty())
	assert_false(f.hungry())
	assert_false(f.in_trouble())


func test_dirty_starts_at_exactly_15_bodies() -> void:
	var f := _farm(2, 25)
	for i in 14:
		f.die(_workers(f)[0])
	assert_eq(f.body_count(), 14)
	assert_false(f.dirty(), "14 bodies")
	f.die(_workers(f)[0])
	assert_true(f.dirty(), "15 bodies")
	assert_true(f.in_trouble())
	_run(f, HOUR)
	assert_true(f.dirty(), "bodies carried and in the waste corner still count")


func test_clean_ends_dirty_at_once() -> void:
	var f := _farm(3, 8)
	_add_bodies(f, 20)
	assert_true(f.dirty())
	f.clean()
	assert_false(f.dirty())
	assert_false(f.in_trouble())


func test_hungry_starts_after_exactly_2_hours_without_food() -> void:
	var f := _farm(4, 8, 0)
	_run(f, 2 * HOUR - 1)
	assert_false(f.hungry(), "one step short of 2 hours")
	f.step()
	assert_true(f.hungry(), "2 hours without food")
	assert_true(f.in_trouble())


func test_feeding_ends_hungry_at_once() -> void:
	var f := _farm(5, 8, 0)
	_run(f, 2 * HOUR)
	assert_true(f.hungry())
	f.feed()
	assert_false(f.hungry(), "no step needed")
	assert_false(f.in_trouble())


func test_the_hungry_clock_starts_over_after_food() -> void:
	var f := _farm(6, 8, 0)
	_run(f, 90 * MINUTE)
	f.feed()
	_eat_everything(f)
	_run(f, 2 * HOUR - 1)
	assert_false(f.hungry(), "a fresh 2 hours from when the food ran out")
	f.step()
	assert_true(f.hungry())


func test_carried_crumbs_count_as_food() -> void:
	var t := TuningValues.new()
	t.hungry_hours = 0.01  # 36 s
	var f := _farm(7, 8, 0, t)
	var a: Ant = _workers(f)[0]
	# One crumb, in an ant's jaws on its way somewhere (it never arrives).
	f.colony.fed += 1
	a.load = &"crumb"
	a.wait = 1.0e6
	_run(f, MINUTE)
	assert_false(f.hungry(), "a carried crumb is food")
	a.load = &""
	f.colony.eaten += 1
	_run(f, MINUTE)
	assert_true(f.hungry())


func test_trouble_slows_every_ant_to_70_percent() -> void:
	for trouble: StringName in [&"none", &"dirty", &"hungry", &"both"]:
		var f := _farm_in(trouble, 10)
		var factor := 1.0 if trouble == &"none" else 0.7
		var w: Ant = _workers(f)[0]
		assert_almost_eq(_one_step_walk(f, w), w.speed * 0.1 * factor, 0.0001,
				"%s: a worker" % trouble)
		var d := f.add_drone()
		assert_almost_eq(_one_step_walk(f, d), d.speed * 0.1 * factor, 0.0001,
				"%s: a drone" % trouble)
		assert_almost_eq(_one_step_walk(f, f.queen), f.queen.speed * 0.1 * factor, 0.0001,
				"%s: the queen" % trouble)


func test_trouble_ages_workers_and_drones_1_5x() -> void:
	for trouble: StringName in [&"none", &"dirty", &"hungry", &"both"]:
		var f := _farm_in(trouble, 11)
		var factor := 1.0 if trouble == &"none" else 1.5
		var w: Ant = _workers(f)[0]
		var d := f.add_drone()
		var w_age := w.age
		var d_age := d.age
		_run(f, 10 * MINUTE)
		assert_almost_eq(w.age, w_age + 600.0 * factor, 0.01, "%s: a worker" % trouble)
		assert_almost_eq(d.age, d_age + 600.0 * factor, 0.01, "%s: a drone" % trouble)
		assert_eq(f.queen.age, 0.0, "%s: the queen doesn't age" % trouble)


func test_protected_workers_still_stop_at_their_limit_in_trouble() -> void:
	var f := _farm(12, 5, 0)
	_add_bodies(f, 15)
	for a in _workers(f):
		a.age = a.lifespan - 0.05
	_run(f, HOUR)
	assert_true(f.in_trouble())
	assert_eq(_workers(f).size(), 5)
	for a in _workers(f):
		assert_eq(a.age, a.lifespan, "stops at its limit, not past it")


## Only dirty needs a test: hungry means no free crumb, and she never lays
## without one (round 3).
func test_the_queen_stops_laying_when_dirty() -> void:
	var f := _farm(13, 10, 1)
	_add_bodies(f, 15)
	_run(f, HOUR)
	assert_true(f.colony.free_food() > 0, "there was food to lay on")
	assert_eq(f.colony.laid, 0, "no eggs")


func test_she_lays_as_soon_as_trouble_ends() -> void:
	var f := _farm(14, 10, 1)
	_add_bodies(f, 15)
	_run(f, HOUR)
	assert_eq(f.colony.laid, 0, "no eggs while dirty")
	assert_true(f.queen_home(), "she's moved in meanwhile")
	f.clean()
	_run(f, 10)
	assert_between(f.colony.laid, 4, 6, "a clutch right away, no extra wait")


func test_both_troubles_are_no_worse_than_one() -> void:
	var walked := {}
	var aged := {}
	for trouble: StringName in [&"dirty", &"hungry", &"both"]:
		var f := _farm_in(trouble, 15)
		var w: Ant = _workers(f)[0]
		walked[trouble] = _one_step_walk(f, w)
		var before := w.age
		_run(f, MINUTE)
		aged[trouble] = w.age - before
	assert_almost_eq(walked[&"both"], walked[&"dirty"], 0.0001, "walking")
	assert_almost_eq(walked[&"both"], walked[&"hungry"], 0.0001, "walking")
	assert_almost_eq(aged[&"both"], aged[&"dirty"], 0.0001, "aging")
	assert_almost_eq(aged[&"both"], aged[&"hungry"], 0.0001, "aging")


## Care as the long-run test gives it: the buttons' rule, checked once a farm
## minute (Feed when it lights up, Clean when it lights up).
static func care(f: Farm) -> void:
	if f.needs_feed():
		f.feed()
	if f.needs_clean():
		f.clean()


func test_a_neglected_farm_recovers_within_6_hours_of_care() -> void:
	# Neglect built quickly: queen and 5 workers, no food for 2 hours (hungry),
	# then 15 bodies (dirty too).
	var f := _farm(16, 5, 0)
	_run(f, 2 * HOUR)
	_add_bodies(f, 15)
	assert_true(f.hungry() and f.dirty(), "neglected")
	var reached := -1
	for i in 6 * HOUR:
		if i % MINUTE == 0:
			care(f)
		f.step()
		if reached < 0 and f.colony_size() >= 50 and not f.in_trouble():
			reached = i
	gut.p("seed 16: back to 50 after %.0f min" % (reached / float(MINUTE)))
	assert_gt(reached, 0, "back to 50 or more within 6 hours")
	assert_false(f.in_trouble(), "no trouble at the end")
