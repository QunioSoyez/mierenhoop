extends GutTest
## The Feed, Clean and INFO buttons on the base (art/SPEC.md §5.2):
## which button a click hits at each size, which frame each shows, and that a
## click (press and release on the same button) asks for its action.


func _mid(r: Rect2i, px: int) -> Vector2:
	return (Vector2(r.position) + Vector2(r.size) / 2.0) * px


func test_the_sheet_matches_the_layout() -> void:
	var tex: Texture2D = load("res://art/frame/buttons.png")
	assert_eq(tex.get_width(), BaseButtons.FEED.size.x * 4, "4 frames across")
	assert_eq(tex.get_height(), BaseButtons.FEED.size.y * 2, "Feed and Clean rows")
	var info: Texture2D = load("res://art/frame/info_button.png")
	assert_eq(info.get_size(), Vector2(BaseButtons.INFO.size.x * 2, BaseButtons.INFO.size.y), "up and pressed")


func test_buttons_sit_on_the_base_away_from_the_word() -> void:
	for r in [BaseButtons.FEED, BaseButtons.CLEAN, BaseButtons.INFO]:
		assert_true(r.position.y >= FarmView.GLASS.end.y, "below the glass")
		assert_true(r.end.y <= FarmView.ART.y - FarmView.NOTCH_H, "on the plate, above the foot")
		assert_true(r.position.x >= 0 and r.end.x <= FarmView.ART.x)
	assert_true(BaseButtons.FEED.end.x < 98, "Feed left of MIERENHOOP")
	assert_true(BaseButtons.CLEAN.position.x > 157, "Clean right of MIERENHOOP")
	assert_true(BaseButtons.INFO.position.x > 157, "INFO right of MIERENHOOP")
	assert_true(BaseButtons.INFO.end.x < BaseButtons.CLEAN.position.x, "INFO left of Clean")


func test_a_click_hits_the_right_button_at_every_size() -> void:
	for px in [2, 3, 4]:
		assert_eq(BaseButtons.hit(_mid(BaseButtons.FEED, px), px), &"feed", "Feed at %dx" % px)
		assert_eq(BaseButtons.hit(_mid(BaseButtons.CLEAN, px), px), &"clean", "Clean at %dx" % px)
		assert_eq(BaseButtons.hit(_mid(BaseButtons.INFO, px), px), &"info", "INFO at %dx" % px)
		# Corners: first and last window pixel inside each button.
		for r: Rect2i in [BaseButtons.FEED, BaseButtons.CLEAN, BaseButtons.INFO]:
			var want := BaseButtons.hit(_mid(r, px), px)
			var tl := Vector2(r.position * px)
			var br := Vector2(r.end * px) - Vector2(0.5, 0.5)
			assert_eq(BaseButtons.hit(tl, px), want, "top-left at %dx" % px)
			assert_eq(BaseButtons.hit(br, px), want, "bottom-right at %dx" % px)
			assert_eq(BaseButtons.hit(tl - Vector2(0.5, 0), px), &"", "just left at %dx" % px)
			assert_eq(BaseButtons.hit(tl - Vector2(0, 0.5), px), &"", "just above at %dx" % px)
			assert_eq(BaseButtons.hit(Vector2(r.end * px), px), &"", "just past at %dx" % px)


func test_the_rest_of_the_frame_is_not_a_button() -> void:
	for px in [2, 3, 4]:
		for p: Vector2i in [Vector2i(128, 160), Vector2i(5, 160), Vector2i(250, 160),
				Vector2i(128, 3), Vector2i(3, 80), Vector2i(128, 170), Vector2i(128, 100)]:
			assert_eq(BaseButtons.hit(Vector2(p * px) + Vector2(0.5, 0.5), px), &"", "%s at %dx" % [p, px])


func test_frame_numbers() -> void:
	assert_eq(BaseButtons.frame(false, false), 0, "off")
	assert_eq(BaseButtons.frame(true, false), 1, "lit")
	assert_eq(BaseButtons.frame(false, true), 2, "off pressed")
	assert_eq(BaseButtons.frame(true, true), 3, "lit pressed")


func test_lit_follows_the_farm() -> void:
	var farm := Farm.new(5, TuningValues.new())
	assert_eq(BaseButtons.lit(farm, &"feed"), farm.needs_feed())
	assert_eq(BaseButtons.lit(farm, &"clean"), farm.needs_clean())
	while farm.colony.piles.size() < farm.tuning.max_piles:
		farm.feed()
	assert_false(BaseButtons.lit(farm, &"feed"), "plenty of food: Feed off")
	for i in farm.tuning.clean_at:
		farm.colony.bodies.append(Colony.Item.new(&"body", Vector2(10.5, -0.5), &"worker"))
	assert_true(BaseButtons.lit(farm, &"clean"), "enough bodies: Clean lit")
	farm.clean()
	assert_false(BaseButtons.lit(farm, &"clean"), "after Clean: off")


func test_press_and_release_on_the_same_button_clicks() -> void:
	var b := BaseButtons.new()
	var p := _mid(BaseButtons.FEED, 3)
	assert_true(b.press(p, 3), "a press on a button is taken (no drag)")
	assert_eq(b.pressed, &"feed", "shows pressed while held")
	assert_eq(b.release(p, 3), &"feed", "release on it = click")
	assert_eq(b.pressed, &"", "not pressed after")


func test_release_somewhere_else_does_nothing() -> void:
	var b := BaseButtons.new()
	assert_true(b.press(_mid(BaseButtons.CLEAN, 2), 2))
	assert_eq(b.release(_mid(BaseButtons.FEED, 2), 2), &"", "slid onto Feed: no click")
	assert_true(b.press(_mid(BaseButtons.CLEAN, 2), 2))
	assert_eq(b.release(Vector2(5, 5), 2), &"", "slid off: no click")
	assert_eq(b.pressed, &"")


func test_a_press_elsewhere_is_not_taken() -> void:
	var b := BaseButtons.new()
	assert_false(b.press(Vector2(128, 166) * 4, 4), "the plate between the buttons still drags")
	assert_eq(b.pressed, &"")
	assert_eq(b.release(_mid(BaseButtons.FEED, 4), 4), &"", "a release without a press does nothing")


func test_cancel_lets_go_without_a_click() -> void:
	var b := BaseButtons.new()
	b.press(_mid(BaseButtons.FEED, 3), 3)
	b.cancel()
	assert_eq(b.pressed, &"")


func test_view_shows_the_right_frames() -> void:
	var farm := Farm.new(5, TuningValues.new())
	var view := FarmView.new()
	add_child_autofree(view)
	view.show_farm(farm)
	var b := BaseButtons.new()
	view.buttons = b
	for i in farm.tuning.clean_at:
		farm.colony.bodies.append(Colony.Item.new(&"body", Vector2(10.5, -0.5), &"worker"))
	b.press(_mid(BaseButtons.CLEAN, 2), 2)
	view._update_buttons()
	var lit_feed := 1 if farm.needs_feed() else 0
	assert_eq(view._button_frame(&"feed"), lit_feed, "Feed: lit only if needed, not pressed")
	assert_eq(view._button_frame(&"clean"), 3, "Clean: lit and pressed")
	b.release(_mid(BaseButtons.CLEAN, 2), 2)
	farm.clean()
	view._update_buttons()
	assert_eq(view._button_frame(&"clean"), 0, "Clean: off after cleaning")


func test_info_is_pressed_in_while_held_or_the_panel_is_open() -> void:
	var view := FarmView.new()
	add_child_autofree(view)
	view.buttons = BaseButtons.new()
	view._update_buttons()
	var src := func() -> Rect2: return view._button_sprites[&"info"].region_rect
	assert_eq(src.call(), Rect2(0, 0, 26, 9), "up")
	view.buttons.pressed = &"info"
	view._update_buttons()
	assert_eq(src.call(), Rect2(26, 0, 26, 9), "held")
	view.buttons.cancel()
	view.panel_open = true
	view._update_buttons()
	assert_eq(src.call(), Rect2(26, 0, 26, 9), "panel open")
