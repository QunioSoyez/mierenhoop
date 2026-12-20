extends GutTest
## Refills never pack soil across a walking ant's route (plan Phase 2 round 8,
## design §5.1, easy-to-miss case 2). After the refiller packs a bite, every
## walking ant whose remaining route crosses the packed cells (or the corner
## cells a diagonal step passes) gets a new route to the same place. With no
## way there, an idle ant rests and an ant with a job drops it. Drones in the
## air need no open cells, so they're left alone. ColonyWatch and
## FarmChecks.run check every step that no ant stands in a soil cell.

const Checks := preload("res://test/farm_checks.gd")
const MINUTE := 600  # steps


## A farm with only the queen (she stays on the surface), so nothing is dug
## and the tests' own tunnels are the only open soil.
func _farm() -> Farm:
	var t := TuningValues.new()
	t.start_workers = 0
	return Farm.new(3, t)


func _block(x0: int, y0: int, x1: int, y1: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			out.append(Vector2i(x, y))
	return out


## A U of 4-wide tunnels (like the real ones): shaft A (x 60-63), a tunnel
## along rows 10-13 to shaft B (x 80-83), both shafts open to the surface.
## Returns the cells to pack: a slice across the middle of the bottom tunnel.
func _u_tunnel(f: Farm) -> Array[Vector2i]:
	f.soil.dig(_block(60, 0, 63, 13))
	f.soil.dig(_block(60, 10, 83, 13))
	f.soil.dig(_block(80, 0, 83, 13))
	return _block(71, 10, 72, 13)


## A worker standing at `from`, walking to `to`.
func _walker(f: Farm, from: Vector2, to: Vector2) -> Ant:
	var a := f.add_worker()
	a.pos = from
	a.prev_pos = from
	a.walk(f.tunnels.route(from, to))
	return a


func _cells_of(path: PackedVector2Array, from: int = 0) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for i in range(from, path.size()):
		out.append(Vector2i(floori(path[i].x), floori(path[i].y)))
	return out


func _in_soil(f: Farm, a: Ant) -> bool:
	var c := Vector2i(floori(a.pos.x), floori(a.pos.y))
	return c.y >= 0 and not f.soil.is_open(c)


func test_a_route_through_packed_cells_gets_a_new_one() -> void:
	var f := _farm()
	var packed := _u_tunnel(f)
	var goal := Vector2(81.5, 9.5)
	var a := _walker(f, Vector2(61.5, 11.5), goal)
	var before := _cells_of(a.path)
	var crossed := false
	for c in packed:
		if before.has(c):
			crossed = true
	assert_true(crossed, "setup: the first route runs through the bottom tunnel")
	assert_true(f.route_crosses(a, packed), "route_crosses sees it")
	f.soil.fill(packed)
	f.reroute_across(packed)
	assert_true(a.is_walking(), "still walking")
	assert_false(f.route_crosses(a, packed), "the new route misses the packed cells")
	for c in packed:
		assert_false(_cells_of(a.path).has(c), "the new route doesn't use %s" % c)
	assert_eq(a.path[a.path.size() - 1], goal, "same destination")
	for i in 2 * MINUTE:
		f.step()
		assert_false(_in_soil(f, a), "step %d: the ant at %s is in soil" % [i, a.pos])
		if not a.is_walking():
			break
	assert_eq(a.pos, goal, "it got there by the other way")


func test_a_route_clear_of_the_packed_cells_is_kept() -> void:
	var f := _farm()
	var packed := _u_tunnel(f)
	var a := _walker(f, Vector2(81.5, 9.5), Vector2(81.5, 2.5))
	var before := a.path.duplicate()
	f.soil.fill(packed)
	f.reroute_across(packed)
	assert_eq(a.path, before, "untouched")


func test_only_the_route_still_ahead_counts() -> void:
	var f := _farm()
	var packed := _u_tunnel(f)
	var a := _walker(f, Vector2(61.5, 11.5), Vector2(81.5, 9.5))
	# Walk it past the packed cells first.
	var i := 0
	while a.pos.x < 74.0 and i < 2 * MINUTE:
		f.step()
		i += 1
	assert_true(a.pos.x >= 74.0, "setup: it walked past x 74")
	assert_false(f.route_crosses(a, packed), "cells already behind it don't count")


func test_a_diagonal_step_past_a_packed_corner_counts() -> void:
	var f := _farm()
	f.soil.dig(_block(100, 20, 101, 21))  # a 2x2 room
	var a := f.add_worker()
	a.pos = Vector2(100.5, 20.5)
	a.walk(PackedVector2Array([Vector2(100.5, 20.5), Vector2(101.5, 21.5)]))
	var corner: Array[Vector2i] = [Vector2i(101, 20)]
	assert_true(f.route_crosses(a, corner), "a diagonal step passes the corner cell")
	f.soil.fill(corner)
	f.reroute_across(corner)
	assert_false(f.route_crosses(a, corner), "the new route goes around the corner")
	assert_eq(a.path[a.path.size() - 1], Vector2(101.5, 21.5), "same destination")
	for k in MINUTE:
		f.step()
		assert_false(_in_soil(f, a), "step %d: the ant at %s is in soil" % [k, a.pos])
		if not a.is_walking():
			break


func test_an_idle_ant_with_no_way_there_rests() -> void:
	var f := _farm()
	var packed := _u_tunnel(f)
	var a := _walker(f, Vector2(61.5, 4.5), Vector2(71.5, 11.5))  # goal is packed
	f.soil.fill(packed)
	f.reroute_across(packed)
	assert_false(a.is_walking(), "it stops")
	assert_gt(a.wait, 0.0, "and rests")
	assert_eq(a.job, &"idle")
	assert_false(_in_soil(f, a), "where it stands is open")


func test_an_ant_with_a_job_and_no_way_there_drops_it() -> void:
	var f := _farm()
	var packed := _u_tunnel(f)
	var a := _walker(f, Vector2(61.5, 4.5), Vector2(71.5, 11.5))
	var dig: JobDig = f.jobs.kind_named(&"dig")
	a.job = &"dig"
	a.stage = &"to_face"
	a.section = 0
	dig.digger_of[0] = [a]
	f.jobs._count[&"soil"] = 1
	f.soil.fill(packed)
	f.reroute_across(packed)
	assert_eq(a.job, &"idle", "job dropped")
	assert_false(a.is_walking(), "it stops")
	assert_gt(a.wait, 0.0, "and rests")
	assert_eq(f.jobs.count(&"soil"), 0, "its place in the pool is free")
	assert_false(dig.digger_of.has(0), "the dig job let it go")


func test_a_flying_drone_is_left_alone() -> void:
	var f := _farm()
	var packed := _u_tunnel(f)
	var d := f.add_drone()
	d.flying = true
	d.pos = Vector2(71.5, 9.5)
	var path := PackedVector2Array([Vector2(71.5, 9.5), Vector2(71.5, 12.5)])
	d.walk(path)
	f.soil.fill(packed)
	f.reroute_across(packed)
	assert_eq(d.path, path, "a drone in the air keeps its path")


## Through the job itself: the refiller packs a bite on the route of an ant
## walking into it, and that ant doesn't walk on into the soil.
func test_the_refiller_reroutes_walkers() -> void:
	var t := TuningValues.new()
	t.start_workers = 20
	t.refill_at_share = 0.0  # refill as soon as anything can be filled
	t.refill_minutes = 1.0
	t.refill_jitter = 0.0
	var f := Farm.new(14, t)
	var refiller: Ant = null
	for i in 3 * 36000:
		f.step()
		for a in f.ants:
			if a.job == &"refill" and a.stage == &"filling":
				refiller = a
		if refiller != null:
			break
	assert_not_null(refiller, "setup: a refiller got to its bite")
	if refiller == null:
		return
	var bite := f.tunnels.next_fill_cells(f.refill_section)
	# A walker next to the bite, about to walk into it.
	var spot := Vector2.ZERO
	for s in f.standing_spots(bite):
		var c := Vector2i(floori(s.x), floori(s.y))
		if not bite.has(c) and c != Vector2i(refiller.pos.floor()):
			spot = s
			break
	assert_ne(spot, Vector2.ZERO, "setup: a spot beside the bite")
	var w := _walker(f, spot, Vector2(bite[0]) + Vector2(0.5, 0.5))
	assert_true(w.is_walking(), "setup: the walker is on its way into the bite")
	refiller.wait = 0.0
	(f.jobs.kind_named(&"refill") as JobRefill)._fill(refiller)
	assert_false(f.soil.is_open(bite[0]), "the bite is packed")
	assert_false(f.route_crosses(w, bite), "the walker's route no longer crosses it")
	for i in MINUTE:
		f.step()
		assert_false(_in_soil(f, w), "step %d: the walker at %s is in soil" % [i, w.pos])


func test_colony_watch_flags_an_ant_in_soil() -> void:
	var f := _farm()
	var w := Checks.ColonyWatch.new(f, false)
	f.step()
	w.step()
	assert_eq(w.problems, [] as Array[String], "nothing yet")
	var a := f.add_worker()
	a.pos = Vector2(50.5, 30.5)  # solid soil
	f.step()
	w.step()
	assert_eq(w.problems.size(), 1, "flagged on the step it happens: %s" % [w.problems])
	if w.problems.size() == 1:
		assert_string_contains(w.problems[0], "in soil")
	f.step()
	w.step()
	assert_eq(w.problems.size(), 1, "each ant is reported once")


func test_colony_watch_skips_a_flying_drone() -> void:
	var f := _farm()
	var w := Checks.ColonyWatch.new(f, false)
	f.step()  # past minute 0, so the once-a-minute reach check stays out of it
	var d := f.add_drone()
	d.flying = true
	d.pos = Vector2(50.5, 30.5)
	d.walk(PackedVector2Array([Vector2(50.5, 30.5), Vector2(50.5, -20.5)]))
	w.step()
	assert_eq(w.problems, [] as Array[String], "a drone in the air isn't in soil")


func test_farm_checks_run_flags_an_ant_in_soil() -> void:
	var f := _farm()
	var a := f.add_worker()
	a.pos = Vector2(50.5, 30.5)
	a.wait = 1000.0  # keep it there
	var r: Dictionary = Checks.run(f, 5)
	var found := false
	for p: String in r.problems:
		if p.contains("in soil"):
			found = true
	assert_true(found, "problems: %s" % [r.problems])
