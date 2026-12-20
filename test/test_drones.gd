extends GutTest
## Drones (plan Phase 2 round 6, design §5.3): they rest on the surface (never
## in the waste corner) and fly short loops 20-45 cells above it, with no
## routing: straight up from where they take off, 1-3 laps of an oval, then
## straight to a random spot on the surface. They still eat (a meal due
## mid-flight cuts the flight short) and age; one that dies in the air falls
## straight down. Flying slows down in trouble like walking.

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


## A farm whose drones fly whenever they're free.
func _flying_farm(seed_value: int) -> Farm:
	var t := TuningValues.new()
	t.fly_chance = 1.0
	return _farm(seed_value, 8, 1, t)


func _run(f: Farm, steps: int) -> void:
	for i in steps:
		f.step()


## Runs until drone `d` is on the loop part of a flight. False if it never got there.
func _until_looping(f: Farm, d: Ant, steps: int = 5 * MINUTE) -> bool:
	for i in steps:
		f.step()
		if d.job == &"fly" and d.stage == &"looping":
			return true
	return false


## Problems with where drone `d` is: inside the farm's walls, no higher than
## the loops go, and underground only in open cells.
func _where_problem(f: Farm, d: Ant) -> String:
	var t := f.tuning
	if d.pos.x < 1.0 or d.pos.x > f.soil.width - 1.0:
		return "x %.2f outside the farm" % d.pos.x
	if d.pos.y < -t.sky_high or d.pos.y > f.soil.height:
		return "y %.2f outside the farm and sky" % d.pos.y
	var c := Vector2i(floori(d.pos.x), floori(d.pos.y))
	if c.y >= 0 and not f.soil.is_open(c):
		return "in the soil at %s" % c
	return ""


func test_drone_defaults_match_design() -> void:
	var t := TuningValues.new()
	assert_almost_eq(t.fly_chance, 0.4, 0.0001)
	assert_almost_eq(t.fly_speed, 8.0, 0.0001)
	assert_eq(t.fly_loops_min, 1)
	assert_eq(t.fly_loops_max, 3)
	assert_eq(t.sky_low, 20)
	assert_eq(t.sky_high, 45)
	assert_eq(t.loop_min_width, 20)
	assert_eq(t.loop_max_width, 60)
	assert_eq(t.loop_min_height, 6)
	assert_eq(t.loop_max_height, 20)
	assert_eq(t.sky_margin, 4)


func test_drones_stay_inside_the_farm_and_sky() -> void:
	for s in [1, 2, 3]:
		var f := _farm(s, 8)
		var drones: Array[Ant] = [f.add_drone(), f.add_drone(), f.add_drone()]
		var problems: Array[String] = []
		var flights := 0
		var was_flying := {}
		for i in 2 * HOUR:
			f.step()
			for k in drones.size():
				var d := drones[k]
				var p := _where_problem(f, d)
				if p != "" and problems.size() < 10:
					problems.append("seed %d step %d drone %d (%s/%s): %s" % [s, i, k, d.job, d.stage, p])
				var flying := d.job == &"fly" and d.stage == &"looping"
				if flying and not was_flying.get(k, false):
					flights += 1
				was_flying[k] = flying
		assert_eq(problems, [] as Array[String], "seed %d" % s)
		assert_gt(flights, 6, "seed %d: they flew (%d flights)" % [s, flights])


func test_loops_are_20_to_45_cells_above_the_surface() -> void:
	var f := _flying_farm(4)
	var drones: Array[Ant] = [f.add_drone(), f.add_drone()]
	var t := f.tuning
	var low := INF
	var high := -INF
	var problems: Array[String] = []
	for i in HOUR:
		f.step()
		for d in drones:
			if d.job != &"fly" or d.stage != &"looping":
				continue
			low = minf(low, -d.pos.y)
			high = maxf(high, -d.pos.y)
			if d.pos.x < t.sky_margin or d.pos.x > f.soil.width - t.sky_margin:
				problems.append("step %d: loop at x %.2f, too near the glass" % [i, d.pos.x])
	assert_eq(problems.slice(0, 5), [] as Array[String])
	assert_gte(low, float(t.sky_low) - 0.001, "never under 20 cells while looping")
	assert_lte(high, float(t.sky_high) + 0.001, "never over 45 cells while looping")
	assert_gt(high - low, 15.0, "loops are at different heights (%.1f to %.1f)" % [low, high])


func test_a_flight_goes_straight_up_and_lands_on_the_surface() -> void:
	var f := _flying_farm(5)
	var d := f.add_drone()
	f.step()
	assert_eq(d.job, &"fly", "flies as soon as it's free")
	assert_eq(d.stage, &"climbing")
	var from := d.pos
	assert_true(d.is_walking())
	if d.is_walking():
		var top := d.path[d.path.size() - 1]
		assert_almost_eq(top.x, from.x, 0.0001, "straight up")
		assert_true(-top.y >= f.tuning.sky_low and -top.y <= f.tuning.sky_high, "up to the loop")
	var landed := false
	for i in 5 * MINUTE:
		f.step()
		if d.stage == &"landing" and d.is_walking():
			var end := d.path[d.path.size() - 1]
			assert_almost_eq(end.y, -0.5, 0.0001, "lands on the surface row")
			assert_true(end.x >= 1.0 and end.x < f.waste_from(), "outside the waste corner: x %.1f" % end.x)
		if d.job != &"fly" and d.pos.y > -1.0:
			landed = true
			break
	assert_true(landed, "back on the surface within 5 minutes")
	assert_false(d.flying)


func test_drones_rest_on_the_surface_outside_the_waste_corner() -> void:
	var f := _farm(6, 8)
	var drones: Array[Ant] = [f.add_drone(), f.add_drone()]
	# One starts down in the brood chamber, as a drone that just grew up there.
	drones[1].pos = f.chamber_spot(f.chambers[&"brood"][0])
	var rests := 0
	var problems: Array[String] = []
	for i in 2 * HOUR:
		f.step()
		if i < 10 * MINUTE:
			continue
		for d in drones:
			if d.job == &"idle" and not d.is_walking() and d.wait > 0.0:
				rests += 1
				if d.pos.y > -0.5 or d.pos.x >= f.waste_from():
					problems.append("step %d: resting at %s" % [i, d.pos])
	assert_eq(problems.slice(0, 5), [] as Array[String])
	assert_gt(rests, 1000, "they rest a lot")


func test_a_drone_grown_underground_comes_up_to_fly() -> void:
	var f := _flying_farm(7)
	var d := f.add_drone()
	d.pos = f.chamber_spot(f.chambers[&"brood"][0])
	d.prev_pos = d.pos
	assert_true(_until_looping(f, d), "walked up and took off")


func test_workers_and_the_queen_never_fly() -> void:
	var f := _flying_farm(8)
	f.add_drone()
	var problems: Array[String] = []
	for i in HOUR:
		f.step()
		if i % 10 != 0:
			continue
		for a in f.ants:
			if a.kind != &"drone" and (a.job == &"fly" or a.flying or a.pos.y < -1.0):
				problems.append("step %d: %s %s/%s at %s" % [i, a.kind, a.job, a.stage, a.pos])
	assert_eq(problems.slice(0, 5), [] as Array[String])


func test_a_meal_due_mid_flight_cuts_the_flight_short() -> void:
	var f := _flying_farm(9)
	var d := f.add_drone()
	assert_true(_until_looping(f, d))
	_run(f, 20)
	var x := d.pos.x
	d.next_meal = f.steps
	f.step()
	assert_eq(d.stage, &"landing", "comes down at once")
	if d.is_walking():
		var end := d.path[d.path.size() - 1]
		assert_almost_eq(end.x, floori(x) + 0.5, 1.0, "straight down")
		assert_almost_eq(end.y, -0.5, 0.0001)
	var meals := d.meals
	for i in 5 * MINUTE:
		f.step()
		if d.meals > meals:
			break
	assert_eq(d.meals, meals + 1, "and goes to eat")


func test_with_no_food_a_due_meal_doesnt_ground_them() -> void:
	var t := TuningValues.new()
	t.fly_chance = 1.0
	var f := _farm(10, 8, 0, t)
	var d := f.add_drone()
	d.next_meal = 0
	assert_true(_until_looping(f, d), "flies while it waits for food")
	_run(f, 10)
	assert_eq(d.stage, &"looping", "keeps looping")


func test_drones_still_eat_while_resting() -> void:
	var f := _farm(11, 8)
	var d := f.add_drone()
	_run(f, 10 * MINUTE)
	d.next_meal = f.steps
	var meals := d.meals
	for i in 10 * MINUTE:
		f.step()
		if d.meals > meals:
			break
	assert_eq(d.meals, meals + 1, "ate within 10 minutes of its meal coming due")


func test_drones_age_while_flying() -> void:
	var f := _flying_farm(12)
	var d := f.add_drone()
	var before := d.age
	var flew := 0
	for i in 10 * MINUTE:
		f.step()
		if d.flying:
			flew += 1
	assert_almost_eq(d.age, before + 600.0, 0.01)
	assert_gt(flew, 2 * MINUTE, "it was flying a good part of that")


func test_a_drone_that_dies_in_the_air_falls_straight_down() -> void:
	var f := _flying_farm(13)
	var d := f.add_drone()
	assert_true(_until_looping(f, d))
	var at := d.pos
	d.age = d.lifespan - 0.05
	f.step()
	assert_false(f.ants.has(d), "it died")
	assert_eq(f.colony.bodies.size(), 1)
	if f.colony.bodies.size() == 1:
		var b: Colony.Item = f.colony.bodies[0]
		assert_eq(b.of, &"drone")
		assert_almost_eq(b.pos.y, -0.5, 0.0001, "on the surface")
		assert_almost_eq(b.pos.x, floori(d.pos.x) + 0.5, 0.0001, "below where it died")
		assert_almost_eq(b.pos.x, at.x, 2.0)
	_run(f, 60 * MINUTE)
	assert_eq(f.colony.bodies.size(), 0, "carried away like any other")


func test_flying_slows_down_in_trouble() -> void:
	for dirty in [false, true]:
		var f := _flying_farm(14)
		if dirty:
			for i in 15:
				f.colony.bodies.append(Colony.Item.new(&"body", Vector2(20.5 + i, -0.5), &"worker"))
		var d := f.add_drone()
		assert_true(_until_looping(f, d))
		_run(f, 3)
		var from := d.pos
		f.step()
		var want := f.tuning.fly_speed * 0.1 * (0.7 if dirty else 1.0)
		# A loop is many short straight pieces, so allow a little for corners.
		assert_almost_eq(d.pos.distance_to(from), want, 0.05, "dirty %s" % dirty)


func test_flights_leave_the_main_generator_alone() -> void:
	# Same farm twice, one drone each; one flies all the time, one never.
	var states := []
	for chance in [0.0, 1.0]:
		var t := TuningValues.new()
		t.fly_chance = chance
		# A drone walking the surface greets workers it meets, and a greeting
		# pauses them, so greeting is off here (step 5a): this is about flights.
		t.greet_chance = 0.0
		var f := _farm(15, 8, 1, t)
		var d := f.add_drone()
		d.next_meal = 1 << 30  # no meals, so it never touches the main generator
		_run(f, 30 * MINUTE)
		var workers := []
		for a in f.ants:
			if a.kind == &"worker":
				workers.append([a.pos, a.job])
		states.append([f.rng.state, workers])
	assert_eq(states[0][0], states[1][0], "same main random sequence")
	assert_eq(states[0][1], states[1][1], "the workers did exactly the same")
