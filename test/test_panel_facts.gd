extends GutTest
## What the control panel shows (Phase 4 step 1a, design §6.1).

var farm: Farm


func before_each() -> void:
	farm = Farm.new(5, TuningValues.new())  # starts with a queen, 5 workers, 1 pile


func _young(n: int, stage: StringName) -> void:
	for i in n:
		var y := Colony.Young.new(0, Vector2(10.5, 10.5), -1)
		y.stage = stage
		farm.colony.young.append(y)


func _bodies(n: int) -> void:
	for i in n:
		farm.colony.bodies.append(Colony.Item.new(&"body", Vector2(10.5, -0.5), &"worker"))


## No food anywhere, for `minutes` of farm time.
func _no_food(minutes: float) -> void:
	farm.colony.piles.clear()
	farm.colony.stores.clear()
	farm.colony.eaten = farm.colony.fed
	farm._no_food_since = 0
	farm.steps = roundi(minutes * Farm.MINUTE_STEPS)


func _status() -> String:
	return PanelFacts.of(farm).status


func test_farm_age() -> void:
	assert_eq(PanelFacts.of(farm).age, "0H 00M")
	farm.steps = Farm.MINUTE_STEPS * (26 * 60 + 14) + 599
	assert_eq(PanelFacts.of(farm).age, "26H 14M", "whole minutes only")
	farm.steps = Farm.MINUTE_STEPS * (120 * 60 + 5)
	assert_eq(PanelFacts.of(farm).age, "120H 05M", "hours keep counting")


func test_the_counts() -> void:
	farm.add_drone()
	_young(3, &"egg")
	_young(2, &"larva")
	var f := PanelFacts.of(farm)
	assert_eq([f.workers, f.drones, f.eggs, f.larvae], [5, 1, 3, 2])
	assert_eq(f.colony, 12, "with the queen")
	assert_eq(f.colony, farm.colony_size())
	assert_eq(f.colony_max, 60)


func test_food_is_the_lamps_total() -> void:
	var store := Colony.Store.new(3)
	store.crumbs = 25
	farm.colony.stores[3] = store
	farm.ants[1].load = &"crumb"  # carried: in neither
	var f := PanelFacts.of(farm)
	assert_eq([f.stored, f.piled], [25, farm.colony.piles[0].crumbs])
	assert_eq(f.stored + f.piled, farm.colony.food())
	assert_eq([f.food_mark, f.food_full], [40, 120])


func test_dirt() -> void:
	_bodies(4)
	var f := PanelFacts.of(farm)
	assert_eq([f.bodies, f.dirt_mark, f.dirt_full], [4, 10, 15])
	assert_false(f.dirty)
	_bodies(11)
	assert_true(PanelFacts.of(farm).dirty)


func test_needs_go_with_the_lamps() -> void:
	var f := PanelFacts.of(farm)
	assert_eq([f.needs_feed, f.needs_clean, f.alert], [false, false, false])
	farm.colony.piles[0].crumbs = 39
	_bodies(10)
	f = PanelFacts.of(farm)
	assert_eq([f.needs_feed, f.needs_clean, f.alert], [true, true, true])


func test_status_when_all_is_well_or_care_is_due() -> void:
	assert_eq(_status(), "ALL IS WELL")
	_bodies(10)
	assert_eq(_status(), "NEEDS CLEANING")
	farm.colony.piles[0].crumbs = 39
	assert_eq(_status(), "NEEDS FEED AND CLEAN")
	farm.clean()
	assert_eq(_status(), "NEEDS FEEDING")


func test_status_counts_down_to_hungry() -> void:
	_bodies(10)
	_no_food(0.0)
	assert_eq(_status(), "HUNGRY IN 120 MIN", "before the lamps' words")
	_no_food(75.5)
	assert_eq(_status(), "HUNGRY IN 45 MIN", "part of a minute rounds up")
	farm.steps = 120 * Farm.MINUTE_STEPS - 1
	assert_eq(_status(), "HUNGRY IN 1 MIN", "never 0")
	farm.steps += 1
	assert_eq(_status(), "HUNGRY")


func test_status_in_trouble() -> void:
	_bodies(15)
	assert_eq(_status(), "DIRTY")
	_no_food(10.0)
	assert_eq(_status(), "DIRTY", "trouble now comes before trouble coming")
	_no_food(121.0)
	assert_eq(_status(), "HUNGRY AND DIRTY")
	farm.clean()
	assert_eq(_status(), "HUNGRY")
	assert_true(PanelFacts.of(farm).alert)


func test_every_job_has_a_group() -> void:
	for name: StringName in farm.jobs._by_name:
		assert_true(PanelFacts.GROUP.has(name), "%s would be counted as resting" % name)


func test_jobs_add_up_to_everyone_but_the_queen() -> void:
	for i in 9:
		farm.add_worker()
	var some: Array[StringName] = [&"dig", &"refill", &"feed_larva", &"move_young", &"feed_queen",
			&"carry_food", &"carry_waste", &"carry_waste", &"eat", &"fly", &"idle"]
	var at := 0
	for a in farm.ants:
		if a.kind != &"queen" and at < some.size():
			a.job = some[at]
			at += 1
	assert_eq(at, some.size())
	# digging, nursing, foraging, cleaning, eating, resting (3 more are idle)
	assert_eq(PanelFacts.of(farm).jobs, [2, 3, 1, 2, 1, 5])
