extends GutTest
## Soil grid and surface mounds (design §5.1, plan Task 1.1).
## Grid is 232x96 cells; (0,0) is the top-left soil cell, y grows downward.
## The glass edge (left column, right column, bottom row) can never be dug.

var s: Soil


func before_each() -> void:
	s = Soil.new()


func test_new_soil_is_solid() -> void:
	assert_eq(s.width, 232)
	assert_eq(s.height, 96)
	assert_eq(s.open_count(), 0)
	assert_false(s.is_open(Vector2i(100, 50)))


func test_dig_counts_each_cell_once() -> void:
	var cells: Array[Vector2i] = [Vector2i(10, 0), Vector2i(11, 0), Vector2i(10, 1), Vector2i(11, 1)]
	assert_eq(s.dig(cells), 4)
	assert_eq(s.dig(cells), 0)
	assert_eq(s.open_count(), 4)
	assert_true(s.is_open(Vector2i(11, 1)))


func test_cannot_dig_glass_edge() -> void:
	var cells: Array[Vector2i] = [Vector2i(0, 40), Vector2i(231, 40), Vector2i(50, 95), Vector2i(0, 95)]
	assert_eq(s.dig(cells), 0)
	for c in cells:
		assert_false(s.is_open(c), "glass cell %s stays solid" % c)
	assert_eq(s.open_count(), 0)


func test_outside_the_grid_is_not_open_and_not_dug() -> void:
	var cells: Array[Vector2i] = [Vector2i(-1, 5), Vector2i(232, 5), Vector2i(5, -1), Vector2i(5, 96)]
	assert_eq(s.dig(cells), 0)
	for c in cells:
		assert_false(s.is_open(c))


func test_fill_counts_each_cell_once() -> void:
	var cells: Array[Vector2i] = [Vector2i(20, 5), Vector2i(21, 5), Vector2i(22, 5), Vector2i(23, 5)]
	s.dig(cells)
	var half: Array[Vector2i] = [Vector2i(20, 5), Vector2i(21, 5)]
	assert_eq(s.fill(half), 2)
	assert_eq(s.fill(half), 0)
	assert_eq(s.open_count(), 2)
	assert_false(s.is_open(Vector2i(20, 5)))
	assert_true(s.is_open(Vector2i(22, 5)))


func test_mound_spreads() -> void:
	for i in 400:
		s.add_pellet(116)
	assert_eq(s.pellet_count(), 400)
	var total := 0
	for x in s.width:
		assert_lte(s.mound_height(x), 15, "mound at x=%d" % x)
		total += s.mound_height(x)
	assert_eq(total, 400, "every pellet is in some column")


func test_take_from_empty_is_false() -> void:
	assert_false(s.take_pellet(50))
	assert_eq(s.pellet_count(), 0)


func test_take_lowers_the_nearest_mound() -> void:
	for i in 3:
		s.add_pellet(30)
	assert_true(s.take_pellet(40))
	assert_eq(s.pellet_count(), 2)
	var total := 0
	for x in s.width:
		total += s.mound_height(x)
	assert_eq(total, 2)


func test_dig_and_fill_signal_only_real_changes() -> void:
	var soil := Soil.new()
	var seen: Array = []
	soil.changed.connect(func(cells: Array[Vector2i]) -> void: seen.append(cells.duplicate()))
	var cells: Array[Vector2i] = [Vector2i(5, 5), Vector2i(6, 5), Vector2i(0, 5)]
	soil.dig(cells)
	soil.dig(cells)  # nothing new: no signal
	soil.fill(cells)
	assert_eq(seen.size(), 2, "one signal for the dig, one for the fill")
	assert_eq(seen[0], [Vector2i(5, 5), Vector2i(6, 5)], "glass cell left out")
	assert_eq(seen[1], [Vector2i(5, 5), Vector2i(6, 5)])
