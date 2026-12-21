extends GutTest
## The control panel's buttons (Phase 4 step 1a, design §6.1): which one a
## click hits at each size. Press and release follow HeldButtons, as on the
## base (test_base_buttons.gd).

const NAMES: Array[StringName] = [&"speed_1", &"speed_2", &"speed_5", &"speed_10",
		&"feed", &"clean", &"auto_care"]


func _mid(r: Rect2i, px: int) -> Vector2:
	return (Vector2(r.position) + Vector2(r.size) / 2.0) * px


func test_a_click_hits_the_right_button_at_every_size() -> void:
	assert_eq(PanelButtons.RECTS.keys(), NAMES)
	for px in FarmActions.SIZES:
		for name in NAMES:
			var r: Rect2i = PanelButtons.RECTS[name]
			var tl := Vector2(r.position * px)
			var br := Vector2(r.end * px) - Vector2(0.5, 0.5)
			assert_eq(PanelButtons.hit(_mid(r, px), px), name, "middle at %dx" % px)
			assert_eq(PanelButtons.hit(tl, px), name, "top-left at %dx" % px)
			assert_eq(PanelButtons.hit(br, px), name, "bottom-right at %dx" % px)


func test_the_gaps_are_not_buttons() -> void:
	for px in FarmActions.SIZES:
		for name in NAMES:
			var r: Rect2i = PanelButtons.RECTS[name]
			var mid := _mid(r, px)
			assert_eq(PanelButtons.hit(Vector2(r.position.x * px - 0.5, mid.y), px), &"", "left of %s" % name)
			assert_eq(PanelButtons.hit(Vector2(r.end.x * px, mid.y), px), &"", "right of %s" % name)
			assert_eq(PanelButtons.hit(Vector2(mid.x, r.position.y * px - 0.5), px), &"", "above %s" % name)
			assert_eq(PanelButtons.hit(Vector2(mid.x, r.end.y * px), px), &"", "below %s" % name)
		assert_eq(PanelButtons.hit(Vector2(60, 60) * px, px), &"", "the card")


func test_the_speeds_are_the_menus() -> void:
	assert_eq(PanelButtons.SPEED.values(), FarmActions.SPEEDS)


func test_a_click_is_a_press_and_release_on_the_same_button() -> void:
	var b := PanelButtons.new()
	var feed := _mid(PanelButtons.RECTS[&"feed"], 3)
	var auto := _mid(PanelButtons.RECTS[&"auto_care"], 3)
	assert_true(b.press(feed, 3))
	assert_eq(b.pressed, &"feed")
	assert_eq(b.release(feed, 3), &"feed")
	b.press(feed, 3)
	assert_eq(b.release(auto, 3), &"", "let go on another button: no click")
	assert_eq(b.pressed, &"")
	assert_false(b.press(Vector2(60, 60) * 3, 3), "the card drags")
