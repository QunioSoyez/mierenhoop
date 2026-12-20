extends GutTest
## Young (plan Phase 2 round 3, design §5.3): the queen lays clutches, nurses
## carry eggs to a brood chamber and feed each larva one crumb, larvae become
## workers or (rarely) drones, a second brood chamber when the first is busy.

const MINUTE := 600  # steps
const HOUR := 36000
const EGG := 10 * MINUTE
const GROWN := 30 * MINUTE  # egg + larva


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


func _in_brood(f: Farm, y: Colony.Young) -> bool:
	if y.carried or not f.chambers[&"brood"].has(y.chamber):
		return false
	return f.tunnels.cells_of(y.chamber).has(Vector2i(floori(y.pos.x), floori(y.pos.y)))


func _nurses(f: Farm) -> int:
	var n := 0
	for a in f.ants:
		if a.job == &"feed_larva" or a.job == &"move_young":
			n += 1
	return n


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


func test_young_defaults_match_design() -> void:
	var t := TuningValues.new()
	assert_eq(t.clutch_min, 4)
	assert_eq(t.clutch_max, 6)
	assert_eq(t.clutch_minutes, 20.0)
	assert_eq(t.egg_minutes, 10.0)
	assert_eq(t.larva_minutes, 20.0)
	assert_eq(t.max_colony, 60)
	assert_eq(t.drone_chance, 0.1)
	assert_eq(t.drone_from_workers, 30)
	assert_eq(t.max_drones, 3)
	assert_eq(t.second_brood_at, 12)
	assert_eq(t.max_brood_chambers, 2)
	assert_eq(t.nurse_share, 0.25)


func test_no_laying_before_the_queen_and_a_brood_chamber_are_ready() -> void:
	var t := TuningValues.new()
	t.start_workers = 5
	var f := Farm.new(1, t)  # digs its start chambers the slow way
	var first := -1
	for i in 6 * HOUR:
		f.step()
		if f.colony.laid > 0:
			first = i
			break
	assert_gt(first, 0, "she laid within 6 hours")
	if first < 0:
		return
	assert_eq(f.tunnels.remaining(f.queen_chamber), 0, "queen chamber dug")
	assert_true(f.queen_home(), "the queen is in her chamber")
	var brood_dug := false
	for id in f.chambers[&"brood"]:
		if f.tunnels.remaining(id) == 0:
			brood_dug = true
	assert_true(brood_dug, "a brood chamber is dug")


func test_no_laying_without_food() -> void:
	var f := _farm(2, 8, 0)
	_run(f, HOUR)
	assert_eq(f.colony.laid, 0, "no food, no eggs")
	f.feed()
	_run(f, 15 * MINUTE)
	assert_between(f.colony.laid, 4, 6, "one clutch once there's food")


func test_clutches_are_4_to_6_at_least_20_minutes_apart() -> void:
	var f := _farm(3, 10, 2)
	var clutches := []  # [step, size]
	var laid := 0
	for i in 3 * HOUR:
		f.step()
		if i % HOUR == 0:
			f.feed()
		if f.colony.laid != laid:
			clutches.append([i, f.colony.laid - laid])
			laid = f.colony.laid
	assert_gte(clutches.size(), 7, "a clutch about every 20 minutes")
	for k in clutches.size():
		assert_between(clutches[k][1], 4, 6, "clutch %d size" % k)
		if k > 0:
			var gap: int = clutches[k][0] - clutches[k - 1][0]
			assert_between(gap, 20 * MINUTE, 23 * MINUTE, "gap before clutch %d" % k)


func test_egg_becomes_a_larva_then_an_adult_on_time() -> void:
	var f := _farm(4, 10, 2)
	assert_eq(f.lay(1), 1)
	var y: Colony.Young = f.colony.young[0]
	assert_eq(y.stage, &"egg")
	_run(f, EGG - 1)
	assert_eq(y.stage, &"egg", "still an egg just before 10 minutes")
	f.step()
	assert_eq(y.stage, &"larva", "a larva at 10 minutes")
	_run(f, GROWN - EGG - 1)
	assert_true(f.colony.young.has(y), "still a larva just before 30 minutes")
	assert_true(y.fed, "fed in time")
	var ants := f.ants.size()
	f.step()
	assert_false(f.colony.young.has(y), "grown up at 30 minutes")
	assert_eq(f.colony.grown, 1)
	assert_eq(f.ants.size(), ants + 1)
	var a: Ant = f.ants[f.ants.size() - 1]
	assert_eq(a.kind, &"worker")
	assert_eq(a.pos, y.pos, "the new worker is where its larva was")
	assert_eq(a.next_meal, f.steps + f.meal_steps(), "its next meal is a full interval away")


func test_unfed_larva_waits_and_does_not_die() -> void:
	var f := _farm(5, 6, 0)
	f.lay(1)
	var y: Colony.Young = f.colony.young[0]
	_run(f, 3 * HOUR)
	assert_true(f.colony.young.has(y), "still there after 3 hours")
	assert_eq(y.stage, &"larva")
	assert_false(y.fed)
	assert_eq(f.colony.grown, 0)
	f.feed()
	for i in 30 * MINUTE:
		f.step()
		if not f.colony.young.has(y):
			break
	assert_false(f.colony.young.has(y), "grew up once it was fed")
	assert_eq(f.colony.grown, 1)


func test_eggs_are_carried_to_a_brood_chamber() -> void:
	var f := _farm(6, 8, 0)  # no food, so no clutches of her own
	f.lay(6)  # the queen is still on the surface
	_run(f, 15 * MINUTE)
	assert_eq(f.colony.young.size(), 6)
	for y in f.colony.young:
		assert_true(_in_brood(f, y), "young at %s in chamber %d" % [y.pos, y.chamber])


func test_larvae_outside_a_brood_chamber_are_moved_and_fed() -> void:
	var f := _farm(7, 10, 2)
	f.lay(4)
	var mine := f.colony.young.duplicate()
	for y in mine:
		y.laid_at -= EGG  # larvae on the next step, still outside
	_run(f, 15 * MINUTE)
	for y in mine:
		assert_true(f.colony.young.has(y), "not grown up yet")
		assert_eq(y.stage, &"larva")
		assert_true(y.fed, "fed")
		assert_true(_in_brood(f, y), "moved to a brood chamber")


func test_a_dropped_carry_puts_the_young_down() -> void:
	var f := _farm(8, 8)
	f.lay(3)
	var carrier: Ant = null
	for i in 10 * MINUTE:
		f.step()
		for a in f.ants:
			if a.load == &"egg" or a.load == &"larva":
				carrier = a
		if carrier != null:
			break
	assert_not_null(carrier, "a nurse picked one up")
	if carrier == null:
		return
	var y: Colony.Young = carrier.task
	f.jobs.drop(carrier)
	assert_true(f.colony.young.has(y), "not lost")
	assert_false(y.carried)
	assert_false(y.taken)
	assert_eq(y.pos, carrier.pos, "put down where the nurse stood")
	assert_eq(carrier.load, &"")
	_run(f, 15 * MINUTE)
	assert_true(_in_brood(f, y), "picked up again and taken to a brood chamber")


func test_never_over_the_colony_limit() -> void:
	var f := _farm(9, 50, 3)
	var most := 0
	for i in HOUR:
		f.step()
		most = maxi(most, f.colony_size())
	assert_eq(f.colony_size(), f.ants.size() + f.colony.young.size())
	assert_eq(most, 60, "filled up to 60 and no further")
	assert_eq(f.colony.laid, 9, "the second clutch was cut down to fit")


func test_never_over_three_drones() -> void:
	var t := TuningValues.new()
	t.drone_chance = 1.0
	var f := _farm(10, 35, 3, t)
	var most := 0
	var problems: Array[String] = []
	for i in HOUR:
		f.step()
		most = maxi(most, f.drone_count())
		if i % MINUTE == 0:
			for a in f.ants:
				if a.kind == &"drone" and not [&"idle", &"eat", &"fly"].has(a.job):
					problems.append("minute %d: a drone doing %s" % [i / MINUTE, a.job])
	assert_eq(most, 3, "three drones and no more")
	assert_gt(f.colony.grown, 3, "the rest became workers")
	assert_eq(problems, [] as Array[String], "drones only eat, fly and idle")


func test_no_drones_under_30_workers() -> void:
	var t := TuningValues.new()
	t.drone_chance = 1.0
	var f := _farm(11, 10, 2, t)
	for i in 90 * MINUTE:
		f.step()
		if i % (30 * MINUTE) == 0:
			f.feed()
	assert_gt(f.colony.grown, 0, "some young grew up")
	assert_true(f.worker_count() < 30)
	assert_eq(f.drone_count(), 0)


func test_second_brood_chamber_at_12_young() -> void:
	var f := _farm(12, 20, 3)
	# Her own first clutch waits 5 min, so only these 6 eggs count for "not
	# yet" (with it, 6 + a clutch of 6 already made 12 on some seeds).
	f._next_clutch = f.steps + 5 * MINUTE
	f.lay(6)
	_run(f, 5 * MINUTE)
	assert_eq(f.chambers[&"brood"].size(), 1, "not yet: under 12 young")
	f.lay(6)
	# Measured (seeds 12-27, Dec 18, 2026): planned 0-57 min after the
	# second clutch, dug 12-97 min.
	for i in 60 * MINUTE:
		f.step()
		if f.chambers[&"brood"].size() > 1:
			break
	assert_eq(f.chambers[&"brood"].size(), 2, "planned within an hour once the first holds 12")
	var second: int = f.chambers[&"brood"][1]
	# A second food chamber may have been planned meanwhile too: the target
	# counts the cells of every food and brood chamber beyond the first.
	var t := f.tuning
	var extra := 0
	for kind in [&"food", &"brood"]:
		var ids: Array[int] = f.chambers[kind]
		for k in range(1, ids.size()):
			extra += f.tunnels.cells_of(ids[k]).size()
	assert_gt(extra, f.tunnels.cells_of(second).size() - 1, "the new chamber is counted")
	assert_eq(f.open_target(), mini(t.open_base + t.open_per_ant * f.ants.size() + extra,
			int(t.soil_width * t.soil_height * t.open_max_share)),
			"the target grew by the extra chambers' cells")
	for i in 2 * HOUR:
		f.step()
		if i % (30 * MINUTE) == 0:
			f.feed()
	assert_eq(f.tunnels.remaining(second), 0, "and dug")
	assert_eq(f.chambers[&"brood"].size(), 2, "never more than 2")


func test_young_go_to_the_brood_chamber_with_fewer_young() -> void:
	var f := _farm(13, 20, 3)
	f.lay(12)
	for i in 20 * MINUTE:
		f.step()
		if f.chambers[&"brood"].size() > 1:
			break
	assert_eq(f.chambers[&"brood"].size(), 2)
	f.dig_start_now()  # dig the second one at once
	var second: int = f.chambers[&"brood"][1]
	assert_eq(f.tunnels.remaining(second), 0)
	var first: int = f.chambers[&"brood"][0]
	assert_gte(f.colony.young_in(first), 12, "the first one is busy")
	var mine: Array[Colony.Young] = []
	f.lay(4)
	for k in 4:
		mine.append(f.colony.young[f.colony.young.size() - 1 - k])
	_run(f, 9 * MINUTE)
	for y in mine:
		assert_true(_in_brood(f, y))
		assert_eq(y.chamber, second, "went to the emptier chamber")


func test_young_and_crumbs_are_never_lost() -> void:
	var f := _farm(14, 12, 2)
	var problems: Array[String] = []
	for m in 4 * 60:
		_run(f, MINUTE)
		if m % 45 == 0:
			f.feed()
		if f.colony.laid != f.colony.young.size() + f.colony.grown:
			problems.append("minute %d: laid %d != young %d + grown %d" %
					[m, f.colony.laid, f.colony.young.size(), f.colony.grown])
		if f.ants.size() != 1 + 12 + f.colony.grown:
			problems.append("minute %d: %d ants after %d grew up" % [m, f.ants.size(), f.colony.grown])
		var b := _crumb_balance(f)
		if b != "":
			problems.append("minute %d: %s" % [m, b])
		if problems.size() > 5:
			break
	assert_eq(problems, [] as Array[String])
	assert_gt(f.colony.laid, 20, "plenty laid")
	assert_gt(f.colony.grown, 10, "plenty grew up")


func test_nurses_keep_to_their_limit() -> void:
	var f := _farm(15, 12, 2)
	var limit := f.jobs.limit(&"nurse")
	assert_eq(limit, 3, "a quarter of 12 workers")
	f.lay(6)
	f.lay(6)
	var most := 0
	for i in 30 * MINUTE:
		f.step()
		most = maxi(most, _nurses(f))
	assert_true(most <= limit, "most nurses %d" % most)
	assert_gt(most, 0)
