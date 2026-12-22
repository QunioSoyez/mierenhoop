extends GutTest
## Saving a farm as data and loading it back (Phase 4 step 3a, design §7): the
## loaded farm is the same farm, and goes on exactly like the original.

const Compare := preload("res://test/farm_compare.gd")
const Checks := preload("res://test/farm_checks.gd")
const MINUTE := 600  # steps
const HOUR := 36000  # steps

## Every job stage an ant can be in when the farm is saved.
const STAGES: Array[String] = [
	"dig/to_face", "dig/biting", "dig/to_drop", "dig/dropping",
	"refill/to_mound", "refill/taking", "refill/to_fill", "refill/filling",
	"carry_food/to_pile", "carry_food/taking", "carry_food/to_store", "carry_food/storing",
	"carry_waste/to_item", "carry_waste/picking", "carry_waste/to_waste", "carry_waste/dropping",
	"eat/to_food", "eat/eating",
	"feed_queen/to_food", "feed_queen/taking", "feed_queen/to_queen", "feed_queen/feeding",
	"feed_larva/to_food", "feed_larva/taking", "feed_larva/to_larva", "feed_larva/feeding",
	"move_young/to_young", "move_young/picking", "move_young/to_brood", "move_young/putting",
	"fly/to_surface", "fly/climbing", "fly/looping", "fly/landing"]


func _text(f: Farm) -> String:
	return JSON.stringify(f.to_dict(), "", false, true)


## Saved as text and loaded, as the app does it.
func _reload(f: Farm, t: TuningValues = null) -> Farm:
	return Farm.from_dict(JSON.parse_string(_text(f)), t if t != null else f.tuning)


func _assert_same(a: Farm, b: Farm, when: String) -> bool:
	var d := Compare.diff(a, b)
	assert_eq(d, [] as Array[String], when)
	return d.is_empty()


## Runs both for `steps` steps, pressing the same buttons on both, and compares
## them every minute.
func _run_alike(a: Farm, b: Farm, steps: int, care: bool, when: String) -> void:
	for i in steps:
		if care and i % MINUTE == 0:
			Checks.care(a)
			Checks.care(b)
		a.step()
		b.step()
		if (i + 1) % MINUTE == 0 and _text(a) != _text(b):
			_assert_same(a, b, "%s, minute %d" % [when, (i + 1) / MINUTE])
			fail_test("%s: no longer the same at minute %d" % [when, (i + 1) / MINUTE])
			return
	_assert_same(a, b, when + ", at the end")


## A colony at work: chambers dug, 30 workers, 2 drones
## that always fly, refills due often.
func _colony(seed_value: int) -> Farm:
	var t := TuningValues.new()
	t.start_piles = 2
	t.open_base = 300
	t.open_per_ant = 40
	t.refill_minutes = 2.0
	t.fly_chance = 1.0
	var f := Farm.new(seed_value, t)
	f.dig_start_now()
	for i in 25:
		f.add_worker()
	for i in 2:
		f.add_drone()
	return f


func test_a_brand_new_farm_comes_back() -> void:
	var f := Farm.new(4, TuningValues.new())
	var g := _reload(f)
	_assert_same(f, g, "new farm")
	assert_eq(_text(g), _text(f), "saving it again gives the same text")


## Saving mustn't change the farm either: `never` is never saved.
func test_a_young_farm_goes_on_the_same_for_an_hour() -> void:
	var f := Farm.new(11, TuningValues.new())
	var never := Farm.new(11, TuningValues.new())
	for i in 20 * MINUTE + 7:
		f.step()
		never.step()
	var g := _reload(f)
	if not _assert_same(f, g, "just loaded"):
		return
	_run_alike(f, g, HOUR, false, "young farm")
	for i in HOUR:
		never.step()
	_assert_same(f, never, "a farm that was never saved")


## One farm runs on; its twin is saved and loaded again each time an ant is in a
## stage of a job (or a greeting, a clean, trouble) not saved in before, and must
## stay the same all along and for an hour after the last load.
func test_saved_in_every_stage_of_every_job() -> void:
	var f := _colony(5)
	var g := _reload(f)
	var left := {}
	for s in STAGES + (["act/greeting", "act/cleaning", "trouble"] as Array[String]):
		left[s] = true
	for i in 4 * HOUR:
		if i % MINUTE == 0:
			Checks.care(f)
			Checks.care(g)
		if i == HOUR:  # a mess, so there's trouble and waste to carry
			for h: Farm in [f, g]:
				for n in h.tuning.dirty_at:
					h.colony.bodies.append(Colony.Item.new(&"body", Vector2(20.5 + 5 * n, -0.5), &"worker"))
		if i == HOUR + 10 * MINUTE:  # as if it just grew up in a chamber
			for h: Farm in [f, g]:
				h.add_drone().pos = h.queen.pos
		f.step()
		g.step()
		var found := false
		if f.in_trouble():
			found = left.erase("trouble") or found
		for a in f.ants:
			found = left.erase("%s/%s" % [a.job, a.stage]) or found
			found = left.erase("act/%s" % a.act) or found
		if found:
			g = _reload(g)
			if not _assert_same(f, g, "loaded at step %d" % i):
				return
		if left.is_empty():
			break
	assert_eq(left.keys(), [], "every stage was saved in")
	_run_alike(f, g, HOUR, true, "after the last load")


func test_nothing_is_lost() -> void:
	var f := _colony(8)
	for i in 30 * MINUTE:
		f.step()
	var g := _reload(f)
	var c := g.colony
	var crumbs := c.food()
	var soil := g.loose_cells + g.soil.pellet_count() * 4
	var bodies := g.body_count()
	for a in g.ants:
		crumbs += 1 if a.load == &"crumb" else 0
		soil += a.carrying
	assert_eq(g.ants.size(), f.ants.size())
	assert_eq(c.fed, crumbs + c.eaten, "crumbs")
	assert_eq(soil, f.loose_cells + f.soil.pellet_count() * 4 + _carried(f), "soil")
	assert_eq(c.laid, c.young.size() + c.grown, "young")
	assert_eq(bodies, f.body_count(), "bodies")
	assert_gt(c.laid, 0, "there were some")


func _carried(f: Farm) -> int:
	var n := 0
	for a in f.ants:
		n += a.carrying
	return n


func test_the_view_time_between_steps_comes_back() -> void:
	var f := Farm.new(2, TuningValues.new())
	f.advance(0.057, 1)
	assert_eq(_reload(f).step_fraction(), f.step_fraction())


func test_a_loaded_farm_uses_the_new_numbers() -> void:
	var f := _colony(6)
	for i in 5 * MINUTE:
		f.step()
	var t := TuningValues.new()
	t.worker_speed = 7.0
	t.queen_speed = 3.0
	t.meal_hours = 2.0
	t.max_mound = 1
	var tallest := 0
	for x in f.soil.width:
		tallest = maxi(tallest, f.soil.mound_height(x))
	assert_gt(tallest, 1)
	var g := _reload(f, t)
	assert_eq(g.max_diggers(), f.max_diggers())
	assert_eq(g.meal_steps(), 72000)
	assert_eq(g.queen.speed, 3.0)
	assert_eq(g.soil.max_mound, tallest, "the tallest mound still fits")
	for i in g.ants.size():
		assert_eq(g.ants[i].lifespan, f.ants[i].lifespan)
		if g.ants[i].kind != &"queen":
			assert_eq(g.ants[i].speed, 7.0)
	for i in 5 * MINUTE:
		g.step()
	assert_eq(g.steps, 10 * MINUTE, "and it runs")


func test_another_soil_size_is_refused() -> void:
	var t := TuningValues.new()
	t.soil_width = 200
	assert_null(_reload(Farm.new(3, TuningValues.new()), t))


func test_refilled_tunnels_hardly_take_room() -> void:
	var f := Farm.new(7, TuningValues.new())
	var before := _text(f).length()
	for i in 1000:
		var id := f.tunnels.plan_tunnel(f.rng)
		if id < 0 or not f.tunnels.mark_filled(id):
			fail_test("couldn't plan and retire tunnel %d" % i)
			return
	var g := _reload(f)
	assert_eq(g.tunnels.section_ids().size(), f.tunnels.section_ids().size())
	assert_lt((_text(g).length() - before) / 1000.0, 60.0, "characters for each")
