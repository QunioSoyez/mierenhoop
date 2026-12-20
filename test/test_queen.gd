extends GutTest
## The queen moves less (plan Phase 3 step 5c, decided Dec 19, 2026): she
## rests queen_rest_min_seconds to queen_rest_max_seconds (1-3 min) and then
## shuffles 1 to queen_shuffle_cells cells, within her chamber once she's in
## it, along the surface before. She moves in soon after her chamber is dug.
## ColonyWatch flags a queen standing still over QUEEN_STILL_MINUTES.

const Checks := preload("res://test/farm_checks.gd")
const MINUTE := 600  # steps
const HOUR := 36000


func _farm() -> Farm:
	var t := TuningValues.new()
	t.start_workers = 0
	t.start_piles = 0
	return Farm.new(3, t)


## Opens the queen chamber and its connector at once (no digging).
func _dig_home(f: Farm) -> void:
	var cells: Array[Vector2i] = []
	cells.append_array(f.tunnels.cells_of(f.queen_chamber))
	cells.append_array(f.tunnels.cells_of(f._connector_of(f.queen_chamber)))
	f.soil.dig(cells)


func _place(q: Ant, p: Vector2) -> void:
	q.pos = p
	q.prev_pos = p
	q.wait = 0.0
	q.path = PackedVector2Array()
	q.path_i = 0


func _cell(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x), floori(p.y))


func test_the_queen_rests_one_to_three_minutes() -> void:
	var f := _farm()
	var t := f.tuning
	for i in 200:
		f.rest(f.queen)
		assert_between(f.queen.wait, t.queen_rest_min_seconds, t.queen_rest_max_seconds)
	var w := f.add_worker()
	for i in 50:
		f.rest(w)
		assert_between(w.wait, t.rest_min_seconds, t.rest_max_seconds, "workers rest as before")


func test_on_the_surface_she_shuffles_a_few_cells() -> void:
	var f := _farm()
	var q := f.queen
	var n := f.tuning.queen_shuffle_cells
	for x: float in [100.5, 1.5, f.soil.width - 1.5]:  # middle and both ends
		for i in 30:
			_place(q, Vector2(x, -0.5))
			f.queen_next(q)
			assert_true(q.is_walking(), "she walks")
			var end := q.path[q.path.size() - 1]
			assert_eq(end.y, -0.5, "along the surface")
			assert_between(absf(end.x - x), 1.0, float(n), "1 to %d cells from %s, went to %s" % [n, x, end])


func test_at_home_she_shuffles_a_few_cells_within_her_chamber() -> void:
	var f := _farm()
	_dig_home(f)
	var q := f.queen
	var n := f.tuning.queen_shuffle_cells
	var home := f.tunnels.cells_of(f.queen_chamber)
	for start: Vector2i in [home[0], home[home.size() / 2], home[home.size() - 1]]:
		var from := Vector2(start) + Vector2(0.5, 0.5)
		for i in 30:
			_place(q, from)
			f.queen_next(q)
			assert_true(q.is_walking(), "she walks")
			var end := _cell(q.path[q.path.size() - 1])
			assert_true(home.has(end), "she stays in her chamber")
			var d := maxi(absi(end.x - start.x), absi(end.y - start.y))
			assert_between(d, 1, n, "1 to %d cells, went %d" % [n, d])


func test_she_moves_in_once_her_chamber_is_dug() -> void:
	var f := _farm()
	_dig_home(f)
	var q := f.queen
	_place(q, Vector2(20.5, -0.5))
	f.queen_next(q)
	assert_true(q.is_walking(), "she walks")
	var end := _cell(q.path[q.path.size() - 1])
	assert_true(f.tunnels.cells_of(f.queen_chamber).has(end), "into her chamber")


func test_she_moves_in_soon_after_her_chamber_is_dug() -> void:
	var f := _farm()
	var q := f.queen
	q.wait = f.tuning.queen_rest_max_seconds  # a long rest on the surface
	q.act = &"cleaning"
	q.act_steps = roundi(q.wait / Farm.STEP_SECONDS) - 1
	_dig_home(f)
	f.section_done(f.queen_chamber)
	assert_lte(q.wait, f.tuning.rest_max_seconds, "her rest is cut to a short one")
	assert_lte(q.act_steps, floori(q.wait / Farm.STEP_SECONDS), "a clean still ends inside it")


func test_an_hour_at_home_she_stays_put_most_of_the_time() -> void:
	var f := _farm()
	_dig_home(f)
	var q := f.queen
	var home := f.tunnels.cells_of(f.queen_chamber)
	_place(q, f._chamber_middle(f.queen_chamber))
	var walks := 0
	var walking := 0
	var was_walking := false
	for i in HOUR:
		f.step()
		if q.is_walking():
			walking += 1
			if not was_walking:
				walks += 1
		was_walking = q.is_walking()
		if not home.has(_cell(q.pos)):
			fail_test("step %d: she left her chamber at %s" % [i, q.pos])
			return
	gut.p("walks in an hour: %d, walking %d steps" % [walks, walking])
	assert_between(walks, 15, 45, "about one shuffle every 2 min")
	assert_lt(walking, HOUR / 20, "she walks under 5% of the time")


func test_colony_watch_flags_a_queen_standing_still() -> void:
	var f := _farm()
	var w := Checks.ColonyWatch.new(f, false)
	f.queen.wait = 1e9  # she never gets up
	for i in (Checks.ColonyWatch.QUEEN_STILL_MINUTES + 2) * MINUTE:
		f.step()
		w.step()
	var flagged := false
	for p in w.problems:
		if p.contains("queen") and p.contains("stuck"):
			flagged = true
	assert_true(flagged, "problems: %s" % [w.problems])
