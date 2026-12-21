extends GutTest
## The gray status line at the top of the menu (Phase 4 step 1, design §6).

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


func _no_food() -> void:
	farm.colony.piles.clear()
	farm.colony.stores.clear()
	farm.colony.eaten = farm.colony.fed


func test_a_new_farm_counts_the_queen_and_leaves_out_zeros() -> void:
	assert_eq(FarmStatus.text(farm), "6 ants")


func test_drones_are_ants() -> void:
	farm.add_drone()
	assert_eq(FarmStatus.text(farm), "7 ants")


func test_eggs_and_larvae() -> void:
	_young(3, &"egg")
	_young(5, &"larva")
	assert_eq(FarmStatus.text(farm), "6 ants · 3 eggs · 5 larvae")


func test_one_of_each_is_singular() -> void:
	_young(1, &"egg")
	_young(1, &"larva")
	assert_eq(FarmStatus.text(farm), "6 ants · 1 egg · 1 larva")


func test_needs_show_when_the_lamps_light() -> void:
	farm.colony.piles[0].crumbs = farm.tuning.feed_below - 1
	_bodies(farm.tuning.clean_at)
	assert_true(farm.needs_feed() and farm.needs_clean(), "both lamps lit")
	assert_false(farm.in_trouble())
	assert_eq(FarmStatus.text(farm), "6 ants · needs feeding · needs cleaning")


func test_stronger_words_in_trouble() -> void:
	_bodies(farm.tuning.dirty_at)
	assert_eq(FarmStatus.text(farm), "6 ants · dirty")
	_no_food()
	farm._no_food_since = 0
	farm.steps = roundi(farm.tuning.hungry_hours * 3600.0 / Farm.STEP_SECONDS)
	assert_eq(FarmStatus.text(farm), "6 ants · hungry · dirty")


func test_dirty_but_only_low_on_food() -> void:
	_bodies(farm.tuning.dirty_at)
	_no_food()
	assert_eq(FarmStatus.text(farm), "6 ants · needs feeding · dirty", "each need has its own word")


func test_care_clears_it() -> void:
	_bodies(farm.tuning.dirty_at)
	_no_food()
	farm.feed()
	farm.clean()
	assert_eq(FarmStatus.text(farm), "6 ants")
