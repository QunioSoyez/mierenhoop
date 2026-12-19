extends GutTest
## Food (plan Phase 2 round 2, design §5.5): piles, carrying crumbs to food
## chambers, eating, feeding the queen, scraps to the waste corner.

const MINUTE := 600  # steps
const HOUR := 36000


func _farm(seed_value: int = 1, workers: int = 6, piles: int = 1) -> Farm:
	var t := TuningValues.new()
	t.start_workers = workers
	t.start_piles = piles
	var f := Farm.new(seed_value, t)
	f.dig_start_now()
	return f


func _carried(f: Farm) -> int:
	var n := 0
	for a in f.ants:
		if a.load == &"crumb":
			n += 1
	return n


func _stored(f: Farm) -> int:
	var n := 0
	for id in f.colony.stores:
		n += f.colony.stores[id].crumbs
	return n


func _on_piles(f: Farm) -> int:
	var n := 0
	for p in f.colony.piles:
		n += p.crumbs
	return n


func _crumb_balance(f: Farm) -> String:
	var have := _on_piles(f) + _carried(f) + _stored(f) + f.colony.eaten
	if have == f.colony.fed:
		return ""
	return "piles %d + carried %d + stored %d + eaten %d != fed %d" % [
			_on_piles(f), _carried(f), _stored(f), f.colony.eaten, f.colony.fed]


func _queen(f: Farm) -> Ant:
	for a in f.ants:
		if a.kind == &"queen":
			return a
	return null


func test_dig_start_now_opens_the_start_chambers() -> void:
	var f := _farm()
	assert_eq(f.chambers[&"queen"].size(), 1)
	assert_eq(f.chambers[&"food"].size(), 1)
	assert_eq(f.chambers[&"brood"].size(), 1)
	for kind in [&"queen", &"food", &"brood"]:
		assert_eq(f.tunnels.remaining(f.chambers[kind][0]), 0, "%s chamber dug" % kind)
	var carried := 0
	assert_eq(f.soil.pellet_count() * 4 + f.loose_cells + carried, f.soil.open_count(),
			"soil balance")


func test_new_farm_starts_with_one_pile() -> void:
	var f := _farm()
	assert_eq(f.colony.piles.size(), 1)
	assert_eq(f.colony.piles[0].crumbs, 40)
	assert_eq(f.colony.fed, 40)


func test_fourth_pile_is_refused() -> void:
	var f := _farm()
	assert_true(f.feed())
	assert_true(f.feed())
	assert_eq(f.colony.piles.size(), 3)
	assert_false(f.feed(), "a fourth pile is refused")
	assert_eq(f.colony.piles.size(), 3)
	assert_eq(f.colony.fed, 120)


func test_piles_stay_out_of_the_waste_corner() -> void:
	for s in 30:
		var f := _farm(s, 6, 0)
		f.feed()
		f.feed()
		f.feed()
		var waste_from := f.soil.width - 1 - f.tuning.waste_columns
		for p in f.colony.piles:
			assert_true(p.x >= 1 and p.x < waste_from, "seed %d pile at %d" % [s, p.x])


func test_crumbs_are_never_lost_or_made() -> void:
	var f := _farm(3, 12)
	var problems: Array[String] = []
	for m in 6 * 60:
		for i in MINUTE:
			f.step()
		if m % 90 == 0:
			f.feed()
		var b := _crumb_balance(f)
		if b != "":
			problems.append("minute %d: %s" % [m, b])
			break
	assert_eq(problems, [] as Array[String])
	assert_gt(f.colony.eaten, 0, "the ants ate")
	assert_gt(_stored(f), 0, "food reached the stores")


func test_stores_never_exceed_a_chamber() -> void:
	var f := _farm(4, 20)
	var most := 0
	for m in 8 * 60:
		for i in MINUTE:
			f.step()
		f.feed()
		for id in f.colony.stores:
			most = maxi(most, f.colony.stores[id].crumbs)
	assert_true(most <= 40, "fullest chamber held %d" % most)
	assert_eq(most, 40, "a chamber filled up")


func test_more_food_chambers_as_stores_fill() -> void:
	var f := _farm(5, 20)
	for m in 10 * 60:
		for i in MINUTE:
			f.step()
		f.feed()
	assert_eq(f.chambers[&"food"].size(), 3, "three food chambers")
	for id in f.chambers[&"food"]:
		assert_eq(f.tunnels.remaining(id), 0, "food chamber %d dug" % id)


func test_queen_is_fed_every_hour() -> void:
	var f := _farm(6, 6)
	var q := _queen(f)
	var last := 0
	var longest := 0
	var meals := q.meals
	for m in 5 * 60:
		for i in MINUTE:
			f.step()
		if m % 120 == 0:
			f.feed()
		if q.meals != meals:
			meals = q.meals
			longest = maxi(longest, m - last)
			last = m
	assert_gte(q.meals, 4, "fed about every hour")
	assert_true(longest <= 75, "longest gap %d min" % longest)


func test_workers_eat_about_every_eight_hours() -> void:
	var f := _farm(7, 6)
	# Only the start workers: ones grown from young meanwhile have their first
	# meal a full interval after growing up.
	var start: Array[Ant] = []
	for a in f.ants:
		if a.kind == &"worker":
			start.append(a)
	for h in 9:
		for i in HOUR:
			f.step()
		f.feed()
	for a in start:
		assert_between(a.meals, 1, 2, "worker ate once or twice in 9 hours")


func test_hungry_ants_eat_once_there_is_food() -> void:
	var f := _farm(8, 6, 0)
	for i in 9 * HOUR:
		f.step()
	assert_eq(f.colony.eaten, 0, "nothing to eat")
	f.feed()
	for i in 20 * MINUTE:
		f.step()
	for a in f.ants:
		if a.kind == &"worker":
			assert_eq(a.meals, 1, "every worker ate once the food came")


func test_finished_pile_leaves_scraps_in_the_waste_corner() -> void:
	var f := _farm(9, 12)
	var p = f.colony.piles[0]
	for i in 4 * HOUR:
		f.step()
	assert_false(f.colony.piles.has(p), "the pile is used up")
	assert_eq(f.colony.scraps.size(), 0, "no scraps left lying around")
	assert_eq(f.colony.waste.size(), f.tuning.pile_scraps, "the scraps reached the waste corner")
	var waste_from := f.soil.width - 1 - f.tuning.waste_columns
	for w in f.colony.waste:
		assert_true(w.x >= waste_from and w.x <= f.soil.width - 2, "waste at %d" % w.x)


func test_carriers_keep_to_their_limit() -> void:
	var f := _farm(10, 12)
	f.feed()
	f.feed()
	var limit := f.jobs.limit(&"food")
	assert_eq(limit, 4, "a third of 12 workers")
	var most := 0
	var over := 0
	for i in 2 * HOUR:
		f.step()
		var n := 0
		for a in f.ants:
			if a.job == &"carry_food":
				n += 1
		most = maxi(most, n)
		# The colony grows (young), and the limit with it.
		if n > f.jobs.limit(&"food"):
			over += 1
	assert_eq(over, 0, "steps with more carriers than the limit (most %d)" % most)
	assert_gt(most, 0)


func test_needs_feed() -> void:
	var f := _farm(11, 6, 0)
	assert_true(f.needs_feed(), "nothing anywhere")
	f.feed()
	assert_false(f.needs_feed(), "a full pile")


func test_extra_chambers_raise_the_open_target() -> void:
	var f := _farm(12, 20)
	var before := f.open_target()
	for m in 10 * 60:
		for i in MINUTE:
			f.step()
		f.feed()
		if f.chambers[&"food"].size() >= 2:
			break
	var ids: Array[int] = f.chambers[&"food"]
	assert_eq(ids.size(), 2, "a second food chamber was planned")
	assert_eq(f.open_target(), before + f.tunnels.cells_of(ids[1]).size(),
			"the target grew by the new chamber's cells")
