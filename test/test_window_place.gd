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


# --- the control panel beside the farm (step 1a) ---------------------------

const WIDE := Rect2i(2400, 0, 1920, 1020)  # Michael's primary screen, usable part
const PANEL := 496  # the panel's width at Large


func _farm_at(x: int) -> Rect2i:
	return Rect2i(Vector2i(x, 100), LARGE)


func test_panel_opens_right_when_it_fits() -> void:
	assert_eq(WindowPlace.beside(_farm_at(2400), PANEL, WIDE), 1)
	assert_eq(WindowPlace.beside(_farm_at(2800), PANEL, WIDE), 1, "exactly fits")


func test_panel_opens_left_near_the_right_edge() -> void:
	assert_eq(WindowPlace.beside(_farm_at(4320 - LARGE.x), PANEL, WIDE), -1)
	assert_eq(WindowPlace.beside(_farm_at(3700), PANEL, WIDE), -1, "farm hanging off the edge")


func test_panel_takes_the_roomier_side_when_neither_fits() -> void:
	assert_eq(WindowPlace.beside(_farm_at(2848), PANEL, WIDE), 1, "centered: right")
	assert_eq(WindowPlace.beside(_farm_at(2840), PANEL, WIDE), 1)
	assert_eq(WindowPlace.beside(_farm_at(2860), PANEL, WIDE), -1)


func test_panel_on_a_screen_left_of_the_primary() -> void:
	var left := Rect2i(-2400, 0, 2400, 1290)
	assert_eq(WindowPlace.beside(_farm_at(-2400), PANEL, left), 1)
	assert_eq(WindowPlace.beside(_farm_at(-LARGE.x), PANEL, left), -1)


func test_farm_makes_room_only_when_neither_side_fits() -> void:
	for x: int in [2400, 2800, 4320 - LARGE.x]:
		assert_eq(WindowPlace.make_room(_farm_at(x), PANEL, WIDE), Vector2i(x, 100), str(x))
	assert_eq(WindowPlace.make_room(_farm_at(2848), PANEL, WIDE), Vector2i(2800, 100), "48 px over")
	assert_eq(WindowPlace.make_room(_farm_at(2860), PANEL, WIDE), Vector2i(2896, 100))


func test_after_making_room_the_panel_fits_on_the_same_side() -> void:
	for x in range(2801, 2896):
		var side := WindowPlace.beside(_farm_at(x), PANEL, WIDE)
		var farm := Rect2i(WindowPlace.make_room(_farm_at(x), PANEL, WIDE), LARGE)
		assert_eq(WindowPlace.beside(farm, PANEL, WIDE), side)
		var from := farm.end.x if side == 1 else farm.position.x - PANEL
		assert_true(from >= WIDE.position.x and from + PANEL <= WIDE.end.x, str(x))


func test_farm_stays_put_when_both_are_wider_than_the_screen() -> void:
	var narrow := Rect2i(0, 0, 1400, 900)
	assert_eq(WindowPlace.make_room(_farm_at(200), PANEL, narrow), Vector2i(200, 100))
	assert_eq(WindowPlace.make_room(_farm_at(200), PANEL, Rect2i()), Vector2i(200, 100), "no screen known")
