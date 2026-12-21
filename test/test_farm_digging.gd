extends GutTest
## The Farm: fixed steps, ants that dig (plan Task 1.3, design §5.1, §5.8).
## Round 1: the clock. step() is 0.1 s of farm time; advance() turns real time
## into steps, never catching up more than 1 s of real time at once.
## Round 2: digging. The queen chamber first. Then a food and a brood chamber
## (with short connectors; these three are dug even past the target) and
## tunnels, until open space reaches open_target(). Soil is conserved:
## pellets x 4 + loose + carried cells = open cells.

const STEP := 0.1
const FRAME := 1.0 / 30.0
const MINUTE := 600  # steps
const HOUR := 36000  # steps


func _farm(seed_value: int = 1, workers: int = 5) -> Farm:
	var t := TuningValues.new()
	t.start_workers = workers
	return Farm.new(seed_value, t)


## Everything that should be identical between two runs of the same farm.
func _snapshot(f: Farm) -> Dictionary:
	var open := PackedByteArray()
	for y in f.soil.height:
		for x in f.soil.width:
			open.append(1 if f.soil.is_open(Vector2i(x, y)) else 0)
	var ants := []
	for a in f.ants:
		ants.append([a.kind, a.job, a.pos, a.carrying])
	return {steps = f.steps, open = open, pellets = f.soil.pellet_count(), ants = ants}


func _walkable(f: Farm, p: Vector2) -> bool:
	var c := Vector2i(floori(p.x), floori(p.y))
	if c.y == -1:
		return c.x >= 1 and c.x <= f.soil.width - 2
	return f.soil.is_open(c)


func test_new_farm_has_queen_and_workers() -> void:
	var f := _farm(1, 5)
	var queens := 0
	var workers := 0
	for a in f.ants:
		if a.kind == &"queen":
			queens += 1
		elif a.kind == &"worker":
			workers += 1
		assert_true(_walkable(f, a.pos), "ant starts on the surface at %s" % a.pos)
	assert_eq(queens, 1)
	assert_eq(workers, 5)
	assert_eq(f.soil.width, 232)
	assert_eq(f.soil.height, 96)


func test_advance_runs_whole_steps() -> void:
	var f := _farm()
	assert_eq(f.advance(1.0, 1), 10, "1 s at 1x = 10 steps")
	assert_eq(f.advance(0.05, 1), 0, "half a step waits")
	assert_eq(f.advance(0.05, 1), 1, "the leftover half is kept")
	assert_eq(f.advance(0.1, 10), 10, "0.1 s at 10x = 10 steps")
	assert_eq(f.steps, 21)


func test_long_gap_does_not_race() -> void:
	var f := _farm()
	var ran := f.advance(3600.0, 1)
	assert_true(ran <= 10, "an hour-long gap runs at most 1 s of steps (ran %d)" % ran)
	assert_eq(f.steps, ran)


func test_open_target() -> void:
	# 600 + 80 per adult (queen included), up to 25% of the soil.
	assert_eq(_farm(1, 5).open_target(), 600 + 80 * 6)
	assert_eq(_farm(1, 20).open_target(), 600 + 80 * 21)
	assert_eq(_farm(1, 80).open_target(), int(232 * 96 * 0.25))


func test_ants_move_and_stay_walkable() -> void:
	var f := _farm(3, 5)
	var start := []
	for a in f.ants:
		start.append(a.pos)
	var moved := false
	for i in 600:  # 60 s
		f.step()
		for a in f.ants:
			assert_true(_walkable(f, a.pos), "ant at %s is in soil" % a.pos)
	for i in f.ants.size():
		if f.ants[i].pos != start[i]:
			moved = true
	assert_true(moved, "some ant has moved in a minute")


func test_same_seed_same_farm() -> void:
	var a := _farm(7)
	var b := _farm(7)
	for i in 3000:
		a.step()
		b.step()
	assert_eq(_snapshot(a), _snapshot(b))


func test_speed_gives_same_result() -> void:
	# 600 s at 1x and 60 s at 10x, both fed 30 fps frames.
	var slow := _farm(11)
	var fast := _farm(11)
	for i in 18000:
		slow.advance(FRAME, 1)
	for i in 1800:
		fast.advance(FRAME, 10)
	assert_eq(slow.steps, 6000)
	assert_eq(fast.steps, 6000)
	assert_eq(_snapshot(slow), _snapshot(fast))


## The section that leads into `chamber` (the tunnel it branches from).
func _connector_of(f: Farm, chamber: int) -> int:
	for l in f.tunnels.links():
		if l.b == chamber and l.kind == &"branch":
			return l.a
	return -1


func _carried(f: Farm) -> int:
	var n := 0
	for a in f.ants:
		n += a.carrying
	return n


func _queen(f: Farm) -> Ant:
	for a in f.ants:
		if a.kind == &"queen":
			return a
	return null


func test_queen_chamber_comes_first() -> void:
	var f := _farm(5, 5)
	var ch := f.queen_chamber
	assert_true(ch >= 0, "the queen chamber is planned at the start")
	assert_eq(f.tunnels.kind_of(ch), &"queen")
	var conn := _connector_of(f, ch)
	assert_true(conn >= 0, "the queen chamber has a connector")
	var allowed := {}
	for c in f.tunnels.cells_of(ch):
		allowed[c] = true
	for c in f.tunnels.cells_of(conn):
		allowed[c] = true
	var stray: Array[Vector2i] = []
	var watch := func(cells: Array[Vector2i]) -> void:
		if f.tunnels.remaining(ch) > 0:
			for c in cells:
				if not allowed.has(c):
					stray.append(c)
	f.soil.changed.connect(watch)
	var limit := 2 * HOUR
	var i := 0
	while f.tunnels.remaining(ch) > 0 and i < limit:
		f.step()
		i += 1
	assert_eq(f.tunnels.remaining(ch), 0, "queen chamber dug within 2 hours (took %d min)" % (i / MINUTE))
	assert_eq(stray.size(), 0, "nothing else is dug before the queen chamber is done: %s" % [stray.slice(0, 5)])
	f.soil.changed.disconnect(watch)  # the watcher holds the farm; let it go
	# The queen walks in and stays.
	for j in 10 * MINUTE:
		f.step()
	var q := _queen(f)
	var qc := Vector2i(floori(q.pos.x), floori(q.pos.y))
	assert_true(f.tunnels.cells_of(ch).has(qc), "the queen is in her chamber (at %s)" % q.pos)


func test_start_chambers_get_dug() -> void:
	var f := _farm(6, 5)
	for i in 4 * HOUR:
		f.step()
	# One queen chamber; there can be more food and brood chambers by now (a
	# second is planned once the first fills, Phase 2 rounds 2 and 3).
	assert_eq(f.chambers[&"queen"].size(), 1, "one queen chamber")
	assert_between(f.chambers[&"brood"].size(), 1, f.tuning.max_brood_chambers, "brood chambers")
	for k in [&"queen", &"food", &"brood"]:
		var ids: Array[int] = f.chambers[k]
		assert_eq(f.tunnels.remaining(ids[0]), 0, "first %s chamber fully dug after 4 hours" % k)


func test_start_connectors_are_short() -> void:
	for s in 3:
		var f := _farm(40 + s, 5)
		for i in 4 * HOUR:
			f.step()
		for id in f.tunnels.section_ids():
			var k := f.tunnels.kind_of(id)
			if k == &"food" or k == &"brood":
				var conn := _connector_of(f, id)
				assert_lte(f.tunnels.points_of(conn).size(), f.tuning.max_connector_points,
						"seed %d %s connector length" % [40 + s, k])


func test_tunnels_start_once_the_queen_chamber_is_dug() -> void:
	var f := _farm(8, 20)
	var connectors := {}
	for i in 2 * HOUR:
		f.step()
	for id in f.tunnels.section_ids():
		if f.tunnels.kind_of(id) != &"tunnel":
			connectors[_connector_of(f, id)] = true
	var dug := 0
	for id in f.tunnels.section_ids():
		if f.tunnels.kind_of(id) == &"tunnel" and not connectors.has(id):
			dug += f.tunnels.cells_of(id).size() - f.tunnels.remaining(id)
	assert_gt(dug, 0, "plain tunnels are being dug within 2 hours, alongside food and brood")


func test_pellets_drop_beside_the_nearest_entrance() -> void:
	# An entrance far from the first gets its own mound. (A mound can spread
	# up to about 15 columns each way, so "far" is over 60 columns.)
	var far := 0
	# Seeds that grow one by 3 hours (re-picked in Phase 2 round 2, when food
	# changed how farms grow).
	for seed_value in [118, 121, 123]:
		var f := _farm(seed_value, 20)
		for i in 3 * HOUR:
			f.step()
		for x in f.tunnels.entrance_xs():
			if absi(x - f.entrance_x) <= 60:
				continue
			far += 1
			var near := 0
			for dx in range(-20, 21):
				near += f.soil.mound_height(x + dx)
			assert_gt(near, 0, "seed %d: mound beside the entrance at x %d" % [seed_value, x])
	assert_gt(far, 0, "found an entrance far from the first")


func test_soil_balance() -> void:
	var f := _farm(9, 20)
	var diggers := maxi(1, 20 / 3)
	for i in 3 * HOUR:
		f.step()
		if i % MINUTE != 0:
			continue
		var open := f.soil.open_count()
		var carried := _carried(f)
		assert_eq(f.soil.pellet_count() * 4 + f.loose_cells + carried, open,
				"pellets x 4 + loose + carried = open cells at minute %d" % (i / MINUTE))
		# The plan's form: pellets plus carried bites, within one bite per digger.
		var bites := f.soil.pellet_count() + ceili(carried / 4.0)
		assert_true(absf(bites - open / 4.0) <= diggers,
				"pellets %d vs open/4 %.1f at minute %d" % [bites, open / 4.0, i / MINUTE])
	assert_true(f.soil.pellet_count() > 0, "some pellets reached the surface")


func test_ants_stay_walkable_while_digging() -> void:
	var f := _farm(10, 20)
	for i in HOUR:
		f.step()
		if i % 50 == 0:
			for a in f.ants:
				assert_true(_walkable(f, a.pos), "ant (%s) at %s is in soil at step %d" % [a.job, a.pos, i])
	assert_true(f.soil.open_count() > 0, "something was dug in an hour")


# --- refilling (round 3) ---------------------------------------------------

const Checks := preload("res://test/farm_checks.gd")


func test_use_fades_with_its_half_life() -> void:
	# No workers, so nothing gets dug and no ant walks into the connector.
	var f := _farm(2, 0)
	var conn := _connector_of(f, f.queen_chamber)
	f.tunnels._use[conn] = 1000.0
	for i in MINUTE:
		f.step()
	var one := 1000.0 * pow(0.5, 1.0 / f.tuning.use_half_life_minutes)
	assert_almost_eq(f.tunnels.use_of(conn), one, 0.01, "faded by one minute's share")
	for i in (int(f.tuning.use_half_life_minutes) - 1) * MINUTE:
		f.step()
	assert_almost_eq(f.tunnels.use_of(conn), 500.0, 0.5, "halved after one half-life")


func test_refill_keeps_everyone_free() -> void:
	var f := _farm(12, 20)
	var r: Dictionary = Checks.run(f, 6 * HOUR)
	assert_eq(r.problems, [] as Array[String], "problems: %s" % [r.problems])
	var filled := Checks.retired_count(f)
	assert_gte(filled, 2, "at least two side tunnels refilled in 6 hours (starts %s)" % [r.starts])
	# Refills start only near the target, and the next one is due
	# refill_minutes (+-jitter) after the previous one ends.
	var share := f.tuning.refill_at_share
	for s in r.starts:
		assert_gte(s[1], int(s[2] * share) - 8, "refill at minute %d started near the target" % s[0])
	var least := f.tuning.refill_minutes * (1.0 - f.tuning.refill_jitter) - 1
	for k in r.ends.size():
		if k + 1 < r.starts.size():
			var gap: int = r.starts[k + 1][0] - r.ends[k]
			assert_gte(float(gap), least, "gap after the refill ending at minute %d" % r.ends[k])
	# Refilling opens room, and the colony digs new tunnels to make it up.
	var open := f.soil.open_count()
	var target := f.open_target()
	assert_true(absf(open - target) <= target * 0.1,
			"open %d is within 10%% of the target %d after 6 hours" % [open, target])


func test_refill_is_dropped_without_pellets() -> void:
	var t := TuningValues.new()
	t.start_workers = 20
	t.refill_at_share = 0.0  # refill as soon as anything can be filled
	t.refill_minutes = 1.0
	t.refill_jitter = 0.0
	var f := Farm.new(14, t)
	var i := 0
	while f.refill_section < 0 and i < 3 * HOUR:
		f.step()
		i += 1
	var id := f.refill_section
	assert_true(id >= 0, "a refill started")
	if id < 0:
		return
	# Keep the mounds empty (diggers may still drop pellets).
	var dropped := false
	for j in 10 * MINUTE:
		while f.soil.take_pellet(0):
			pass
		f.step()
		if f.refill_section != id:
			dropped = true
			break
	assert_true(dropped, "the refill is given up without pellets")
	assert_false(f.tunnels.is_retired(id), "the half-filled tunnel isn't retired")
	for a in f.ants:
		assert_ne(a.job, &"refill", "no ant is still refilling")


# --- Task 1.4: what the view needs ------------------------------------------

func test_prev_pos_is_where_the_last_step_started() -> void:
	var f := _farm(3, 5)
	for i in 50:
		f.step()
	var before: Array[Vector2] = []
	for a in f.ants:
		before.append(a.pos)
	f.step()
	for i in f.ants.size():
		assert_eq(f.ants[i].prev_pos, before[i], "ant %d" % i)


func test_new_ant_has_prev_pos_at_its_start() -> void:
	var f := _farm()
	for a in f.ants:
		assert_eq(a.prev_pos, a.pos)


func test_step_fraction() -> void:
	var f := _farm()
	assert_almost_eq(f.step_fraction(), 0.0, 1e-6)
	f.advance(0.05, 1)
	assert_almost_eq(f.step_fraction(), 0.5, 1e-6, "half a step owed")
	f.advance(0.05, 1)
	assert_almost_eq(f.step_fraction(), 0.0, 1e-5, "the whole step ran")
	f.advance(0.025, 2)
	assert_almost_eq(f.step_fraction(), 0.5, 1e-6, "speed counts")


func test_add_worker() -> void:
	var f := _farm(1, 5)
	var target := f.open_target()
	var a := f.add_worker()
	assert_eq(a.kind, &"worker")
	assert_eq(f.ants.size(), 7, "queen + 6 workers")
	assert_true(_walkable(f, a.pos), "starts on the surface at %s" % a.pos)
	assert_eq(a.prev_pos, a.pos)
	assert_eq(f.open_target(), target + f.tuning.open_per_ant)
	for i in 6:
		f.add_worker()
	assert_eq(f.max_diggers(), 4, "12 workers / 3")


func test_refill_due_is_minus_one_at_the_start() -> void:
	var f := _farm()
	assert_eq(f.refill_due(), -1)


func test_advance_step_limit_drops_the_rest() -> void:
	var f := _farm()
	assert_eq(f.advance(1.0, 10, 30), 30, "at most 30 steps")
	assert_almost_eq(f.step_fraction(), 0.0, 1e-6, "the rest is dropped, not owed")
	assert_eq(f.advance(0.05, 1, 30), 0, "half a step still waits under the limit")
	assert_almost_eq(f.step_fraction(), 0.5, 1e-6)
	assert_eq(f.advance(1.0, 1, 0), 0, "a limit of 0 runs nothing")
	assert_eq(f.advance(1.0, 1, -1), 10, "-1 = no limit")


## Untouched plans are dropped while a refill is stuck (_drop_untouched_plans),
## but never one that a kept tunnel (being dug) joins into or branches from:
## that would leave it linked to a filled tunnel.
func _dropping_keeps(kind: StringName) -> bool:
	for s in 60:
		var f := _farm(700 + s)
		f.dig_start_now()
		var rng := RandomNumberGenerator.new()
		rng.seed = s
		for k in 12:
			var id := f.tunnels.plan_tunnel(rng)
			if id >= 0:
				f._work.append(id)
		for l in f.tunnels.links():
			if l.kind != kind or not f._work.has(l.a) or not f._work.has(l.b):
				continue
			var kept: int = l.a if kind == &"join" else l.b
			var into: int = l.b if kind == &"join" else l.a
			if f.tunnels.is_started(into) or f.tunnels.is_started(kept):
				continue
			f.soil.dig(f.tunnels._own_cells(kept).slice(0, 4))  # someone started it
			f._drop_untouched_plans()
			assert_false(f.tunnels.is_retired(into), "%s target %d kept" % [kind, into])
			assert_eq(Checks.hanging_off_filled(f), [] as Array[String])
			return true
	return false


func test_dropped_plans_never_strand_a_join() -> void:
	assert_true(_dropping_keeps(&"join"), "a join between two plans found")


func test_dropped_plans_never_strand_a_branch() -> void:
	assert_true(_dropping_keeps(&"branch"), "a branch between two plans found")


func test_three_of_the_five_first_workers_may_dig() -> void:
	# At a plain third only one did, and the other four just rested (Dec 21, 2026).
	var f := Farm.new(5, TuningValues.new())
	assert_eq(f.max_diggers(), 3)
	for i in 6:
		f.add_worker()
	assert_eq(f.max_diggers(), 3, "a third of 11 is still 3")
	f.add_worker()
	assert_eq(f.max_diggers(), 4, "a third from there")
