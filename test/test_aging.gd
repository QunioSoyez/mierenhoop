extends GutTest
## Aging and bodies (plan Phase 2 round 4, design §5.3, §5.6): workers live
## 16 hours +-20%, drones 4 hours, start workers have mixed ages, a death
## leaves a body that workers carry to the waste corner, the last 5 workers
## and the queen never die, Clean removes bodies and scraps and keeps the
## mounds.

const FarmChecks := preload("res://test/farm_checks.gd")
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


## Workers that are below ground (so their bodies need carrying up).
func _underground(f: Farm) -> Array[Ant]:
	var out: Array[Ant] = []
	for a in _workers(f):
		if a.pos.y > 0.0:
			out.append(a)
	return out


func _soil_balance(f: Farm) -> String:
	var carried := 0
	for a in f.ants:
		carried += a.carrying
	var open := f.soil.open_count()
	if f.soil.pellet_count() * 4 + f.loose_cells + carried == open:
		return ""
	return "soil %d x 4 + %d + %d != %d" % [f.soil.pellet_count(), f.loose_cells, carried, open]


func _crumb_balance(f: Farm) -> String:
	var piles := 0
	for p in f.colony.piles:
		piles += p.crumbs
	var stored := 0
	for id in f.colony.stores:
		stored += f.colony.stores[id].crumbs
	var carried := 0
	for a in f.ants:
		if a.load == &"crumb":
			carried += 1
	if piles + carried + stored + f.colony.eaten == f.colony.fed:
		return ""
	return "piles %d + carried %d + stored %d + eaten %d != fed %d" % [
			piles, carried, stored, f.colony.eaten, f.colony.fed]


func _in_waste(f: Farm, it: Colony.Item) -> bool:
	return f.colony.waste.has(it) and it.pos.x >= f.waste_from() \
			and it.pos.x < f.soil.width - 1 and it.pos.y < 0.0


func test_aging_defaults_match_design() -> void:
	var t := TuningValues.new()
	assert_eq(t.worker_hours, 16.0)
	assert_eq(t.drone_hours, 4.0)
	assert_eq(t.life_jitter, 0.2)
	assert_eq(t.start_age_max, 0.6)
	assert_eq(t.keep_workers, 5)
	assert_eq(t.clean_at, 10)


func test_lifespans_are_16_hours_give_or_take_20_percent() -> void:
	var f := _farm(2, 5)
	var seen := {}
	for i in 60:
		var a := f.add_worker()
		assert_between(a.lifespan, 16.0 * 3600 * 0.8, 16.0 * 3600 * 1.2)
		assert_eq(a.age, 0.0, "a new worker starts at age 0")
		seen[roundi(a.lifespan / 600.0)] = true
	assert_gt(seen.size(), 20, "lifespans vary")


func test_drones_live_about_4_hours() -> void:
	var f := _farm(3, 5)
	for i in 20:
		var d := f.add_drone()
		assert_eq(d.kind, &"drone")
		assert_between(d.lifespan, 4.0 * 3600 * 0.8, 4.0 * 3600 * 1.2)


func test_start_ages_are_mixed() -> void:
	for s in [1, 2, 3, 4]:
		var t := TuningValues.new()
		t.start_workers = 5
		var f := Farm.new(s, t)
		var ages: Array[float] = []
		for a in _workers(f):
			assert_between(a.age, 0.0, 0.6 * a.lifespan, "seed %d" % s)
			ages.append(a.age)
		ages.sort()
		assert_gt(ages[-1] - ages[0], 2.0 * 3600, "seed %d: start ages spread over hours" % s)
		var differ := true
		for i in range(1, ages.size()):
			if ages[i] == ages[i - 1]:
				differ = false
		assert_true(differ, "seed %d: no two start workers the same age" % s)


func test_ants_age_with_farm_time() -> void:
	var f := _farm(4, 8)
	var a: Ant = _workers(f)[0]
	var before := a.age
	_run(f, 10 * MINUTE)
	assert_almost_eq(a.age, before + 600.0, 0.01)


func test_a_worker_dies_at_its_lifespan_and_leaves_a_body() -> void:
	var f := _farm(5, 8)
	_run(f, 20 * MINUTE)
	var a: Ant = _workers(f)[0]
	a.age = a.lifespan - 0.05
	var size := f.colony_size()
	f.step()
	assert_false(f.ants.has(a), "it's gone")
	assert_eq(_workers(f).size(), 7)
	assert_eq(f.colony.died, 1)
	assert_eq(f.colony.bodies.size(), 1, "the body lies where it died")
	assert_eq(f.body_count(), 1)
	var b: Colony.Item = f.colony.bodies[0] if not f.colony.bodies.is_empty() else null
	if b != null:
		assert_eq(b.kind, &"body")
		assert_eq(b.of, &"worker")
	assert_eq(f.colony_size(), size - 1, "a body doesn't count against the limit")


func _carried_bodies(f: Farm) -> int:
	var n := 0
	for a in f.ants:
		if a.load == &"body":
			n += 1
	return n


func test_a_drone_dies_and_leaves_a_drone_body() -> void:
	var f := _farm(6, 8)
	var d := f.add_drone()
	var at := d.pos
	d.age = d.lifespan - 0.05
	f.step()
	assert_false(f.ants.has(d))
	assert_eq(f.colony.bodies.size(), 1)
	if f.colony.bodies.size() == 1:
		assert_eq(f.colony.bodies[0].of, &"drone")
		assert_eq(f.colony.bodies[0].pos, at, "the body lies where it died")


func test_the_last_5_workers_never_die() -> void:
	var f := _farm(7, 5, 0)  # no food, so no young grow up meanwhile
	for a in _workers(f):
		a.age = a.lifespan + 100.0
	_run(f, HOUR)
	assert_eq(_workers(f).size(), 5, "still 5 workers")
	assert_eq(f.colony.died, 0)
	for a in _workers(f):
		assert_eq(a.age, a.lifespan, "a protected worker stops aging at its limit")
	# Three new workers: the old ones past their limit die, down to 5.
	for i in 3:
		f.add_worker()
	f.step()
	assert_eq(_workers(f).size(), 5)
	assert_eq(f.colony.died, 3)


func test_the_queen_never_dies() -> void:
	var f := _farm(8, 8)
	f.queen.age = 1.0e9
	_run(f, 10 * MINUTE)
	assert_true(f.ants.has(f.queen))
	assert_eq(f.colony.died, 0)


func test_bodies_end_in_the_waste_corner() -> void:
	for s in [9, 10, 11]:
		var f := _farm(s, 12)
		_run(f, 30 * MINUTE)
		var under := _underground(f)
		assert_gt(under.size(), 2, "seed %d: some workers below ground" % s)
		var killed := 0
		for a in under.slice(0, 3):
			f.die(a)
			killed += 1
		f.die(_workers(f)[0])  # and one wherever it is
		killed += 1
		_run(f, 90 * MINUTE)
		assert_eq(f.colony.bodies.size(), 0, "seed %d: none left lying" % s)
		assert_eq(_carried_bodies(f), 0, "seed %d: none still carried" % s)
		var in_waste := 0
		for it in f.colony.waste:
			if it.kind == &"body":
				assert_true(_in_waste(f, it), "seed %d: body at %s" % [s, it.pos])
				in_waste += 1
		assert_eq(in_waste, killed, "seed %d" % s)


func test_a_dying_ant_drops_what_it_carries() -> void:
	var f := _farm(12, 14, 2)
	f.lay(5)
	var want := {&"soil": false, &"crumb": false, &"young": false}
	for i in 3 * HOUR:
		f.step()
		var ws := _workers(f)
		if ws.size() <= 6:
			break
		for a in ws:
			var what := &""
			if a.carrying > 0:
				what = &"soil"
			elif a.load == &"crumb":
				what = &"crumb"
			elif a.load == &"egg" or a.load == &"larva":
				what = &"young"
			if what == &"" or want[what]:
				continue
			var y: Colony.Young = a.task if what == &"young" else null
			var at := a.pos
			f.die(a)
			want[what] = true
			assert_eq(_soil_balance(f), "", "after a %s carrier died" % what)
			assert_eq(_crumb_balance(f), "", "after a %s carrier died" % what)
			if y != null:
				assert_true(f.colony.young.has(y), "the young isn't lost")
				assert_false(y.carried)
				assert_false(y.taken)
				assert_eq(y.pos, at, "put down where the nurse died")
			break  # one death per step
		if not want.values().has(false):
			break
	assert_eq(want, {&"soil": true, &"crumb": true, &"young": true}, "saw each kind of carrier die")
	assert_eq(f.colony.laid, f.colony.young.size() + f.colony.grown)


func test_a_body_carrier_that_dies_puts_the_body_down() -> void:
	var f := _farm(13, 14)
	_run(f, 30 * MINUTE)
	for a in _underground(f).slice(0, 3):
		f.die(a)
	var carrier: Ant = null
	for i in 30 * MINUTE:
		f.step()
		for a in f.ants:
			if a.load == &"body":
				carrier = a
		if carrier != null:
			break
	assert_not_null(carrier, "someone picked up a body")
	if carrier == null:
		return
	var body: Colony.Item = carrier.task
	var at := carrier.pos
	f.die(carrier)
	assert_true(f.colony.bodies.has(body), "the body is lying again")
	assert_false(body.taken)
	assert_eq(body.pos, at, "where its carrier died")
	assert_eq(f.body_count(), 4)
	_run(f, 90 * MINUTE)
	assert_eq(f.colony.bodies.size(), 0, "all carried away in the end")


func test_needs_clean_at_10_bodies() -> void:
	var f := _farm(14, 20)
	for i in 9:
		f.die(_workers(f)[0])
	assert_false(f.needs_clean(), "9 bodies")
	f.die(_workers(f)[0])
	assert_true(f.needs_clean(), "10 bodies")
	_run(f, 2 * HOUR)
	assert_true(f.needs_clean(), "bodies in the waste corner still count")
	f.clean()
	assert_false(f.needs_clean())


func test_scraps_dont_count_as_bodies() -> void:
	var f := _farm(15, 8)
	for i in 12:
		f.colony.scraps.append(Colony.Item.new(&"scrap", Vector2(10.5 + i, -0.5)))
	assert_eq(f.body_count(), 0)
	assert_false(f.needs_clean())


func test_clean_keeps_the_mounds_and_the_soil_balance() -> void:
	var f := _farm(16, 14)
	_run(f, HOUR)
	for a in _underground(f).slice(0, 4):
		f.die(a)
	for i in 5:
		f.colony.scraps.append(Colony.Item.new(&"scrap", Vector2(20.5 + 3 * i, -0.5)))
	# Run until something is on its way to the waste corner and something is there.
	for i in HOUR:
		f.step()
		if _carried_bodies(f) > 0 and not f.colony.waste.is_empty():
			break
	var heights := []
	for x in f.soil.width:
		heights.append(f.soil.mound_height(x))
	var pellets := f.soil.pellet_count()
	var loose := f.loose_cells
	var open := f.soil.open_count()
	f.clean()
	assert_eq(f.colony.bodies.size(), 0)
	assert_eq(f.colony.scraps.size(), 0)
	assert_eq(f.colony.waste.size(), 0)
	assert_eq(f.body_count(), 0)
	for a in f.ants:
		assert_true(a.load != &"body" and a.load != &"scrap", "nothing still carried")
		assert_ne(a.job, &"carry_waste")
	var after := []
	for x in f.soil.width:
		after.append(f.soil.mound_height(x))
	assert_eq(after, heights, "the mounds are untouched")
	assert_eq(f.soil.pellet_count(), pellets)
	assert_eq(f.loose_cells, loose)
	assert_eq(f.soil.open_count(), open)
	var r := FarmChecks.run(f, HOUR)
	assert_eq(r.problems, [] as Array[String], "the farm runs on normally")


func test_refill_skips_tunnels_with_a_body_or_young() -> void:
	var f := _farm(17, 8)
	var c := Vector2(f.chamber_spot(f.chambers[&"food"][0]))
	var cell := Vector2i(floori(c.x), floori(c.y))
	assert_false(f.occupied().has(cell))
	f.colony.bodies.append(Colony.Item.new(&"body", c))
	assert_true(f.occupied().has(cell), "a body blocks a refill")
	f.colony.bodies.clear()
	f.colony.young.append(Colony.Young.new(f.steps, c, -1))
	assert_true(f.occupied().has(cell), "a young blocks a refill")


func test_nothing_is_lost_when_ants_die() -> void:
	var t := TuningValues.new()
	t.worker_hours = 1.0  # short lives, so plenty die
	var f := _farm(18, 16, 2, t)
	var r := FarmChecks.run(f, 4 * HOUR)
	assert_eq(r.problems, [] as Array[String])
	assert_gt(f.colony.died, 8, "plenty died")
	assert_eq(f.body_count(), f.colony.died, "every death left a body")
	assert_eq(_crumb_balance(f), "")
	assert_eq(f.colony.laid, f.colony.young.size() + f.colony.grown)
	assert_eq(f.ants.size(), 1 + 16 + f.colony.grown - f.colony.died)
	assert_true(_workers(f).size() >= 5)
