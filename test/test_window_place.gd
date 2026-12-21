extends GutTest
## Where a window goes so it's fully on its screen (Phase 4 step 1, design §7).

const SMALL := Vector2i(512, 352)
const MEDIUM := Vector2i(768, 528)
const LARGE := Vector2i(1024, 704)
const AREA := Rect2i(0, 0, 1536, 816)  # a laptop screen above its taskbar


func _place(farm: Rect2i, size: Vector2i, area := AREA) -> Rect2i:
	return Rect2i(WindowPlace.over(farm, size, area), size)


func test_grows_and_shrinks_around_its_middle() -> void:
	var farm := Rect2i(Vector2i(300, 100), MEDIUM)
	for size: Vector2i in [SMALL, MEDIUM, LARGE]:
		assert_eq(_place(farm, size).get_center(), farm.get_center(), str(size))


func test_the_same_size_stays_put() -> void:
	var farm := Rect2i(Vector2i(17, 33), MEDIUM)
	assert_eq(_place(farm, MEDIUM), farm)


func test_growing_in_a_corner_stays_on_screen() -> void:
	for at: Vector2i in [Vector2i.ZERO, Vector2i(AREA.end.x - SMALL.x, 0),
			Vector2i(0, AREA.end.y - SMALL.y), AREA.end - SMALL]:
		var got := _place(Rect2i(at, SMALL), LARGE)
		assert_true(AREA.encloses(got), "%s -> %s" % [at, got])


func test_a_farm_hanging_off_the_edge_comes_back() -> void:
	assert_true(AREA.encloses(_place(Rect2i(Vector2i(-300, 700), LARGE), MEDIUM)))


func test_a_screen_left_of_and_above_the_primary() -> void:
	var left := Rect2i(-1920, -200, 1920, 1040)
	var got := _place(Rect2i(Vector2i(-600, 500), SMALL), LARGE, left)
	assert_true(left.encloses(got), str(got))


func test_too_big_for_the_screen_shows_the_top_left() -> void:
	var tiny := Rect2i(100, 50, 800, 600)
	assert_eq(_place(Rect2i(Vector2i(200, 100), SMALL), LARGE, tiny).position, tiny.position)


func test_no_screen_known_just_centers() -> void:
	var farm := Rect2i(Vector2i(300, 100), MEDIUM)
	assert_eq(_place(farm, SMALL, Rect2i()).get_center(), farm.get_center())
