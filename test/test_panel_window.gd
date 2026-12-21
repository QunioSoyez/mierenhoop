extends GutTest
## The control panel's window (Phase 4 step 1a, design §6.1): the slide, which
## side it's on, staying with the farm, and what its clicks do. How Windows
## treats the two windows (taskbar, on top, minimize) is checked by hand.

const WIDE := Rect2i(0, 0, 2560, 1400)
const LAPTOP := Rect2i(0, 0, 1920, 1040)  # 48 px short for a centred Large farm

var area := WIDE
var farm: Window
var actions: FarmActions
var panel: PanelWindow


func before_each() -> void:
	area = WIDE
	actions = FarmActions.new()
	farm = Window.new()
	farm.borderless = true
	farm.size = FarmView.ART * actions.px
	farm.position = Vector2i(500, 200)
	add_child_autofree(farm)
	panel = PanelWindow.new(farm, actions)
	panel.screen_under = func(_r: Rect2i) -> Rect2i: return area
	farm.add_child(panel)
	panel.view.show_farm(Farm.new(5, TuningValues.new()))
	actions.changed.connect(func(what: StringName) -> void:
		if what == &"panel_open":
			panel.open_or_close())


func _flush(side: int) -> Vector2i:
	return farm.position + Vector2i(256 if side == 1 else -124, 11) * actions.px


func _open() -> void:
	actions.set_panel_open(true)
	panel.update(1.0)


func _mouse(name: StringName, down: bool, button := MOUSE_BUTTON_LEFT) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = down
	var r: Rect2i = PanelButtons.RECTS.get(name, Rect2i(60, 60, 1, 1))  # else the card
	e.position = Vector2(r.get_center() * actions.px)
	panel.window_input.emit(e)


func _click(name: StringName) -> void:
	_mouse(name, true)
	_mouse(name, false)


func test_it_starts_closed() -> void:
	panel.update(0.1)
	assert_false(panel.visible)


func test_it_slides_out_flush_with_the_farm() -> void:
	var where := farm.position
	actions.set_panel_open(true)
	assert_true(panel.visible)
	assert_eq(panel.position, _flush(1))
	assert_eq(panel.size, PanelView.SIZE * 4)
	assert_eq(panel.view.position.x, -496.0, "tucked in behind the farm")
	panel.update(0.1)
	assert_almost_eq(panel.view.position.x, -248.0, 1.0, "halfway")
	panel.update(0.11)
	assert_eq(panel.view.position.x, 0.0)
	assert_eq(farm.position, where, "there's room: the farm stays put")


func test_a_frame_that_takes_no_time_doesnt_close_it() -> void:
	actions.set_panel_open(true)
	panel.update(0.0)
	assert_true(panel.visible)


func test_it_slides_back_in_and_hides() -> void:
	_open()
	actions.set_panel_open(false)
	panel.update(0.1)
	assert_true(panel.visible, "still sliding")
	panel.update(0.11)
	assert_false(panel.visible)


func test_closing_during_the_slide_ends_closed() -> void:
	actions.set_panel_open(true)
	panel.update(0.05)
	actions.set_panel_open(false)
	panel.update(0.05)
	panel.update(0.05)
	assert_false(panel.visible)


func test_it_opens_on_the_left_without_room_on_the_right() -> void:
	farm.position.x = WIDE.end.x - farm.size.x
	var where := farm.position
	actions.set_panel_open(true)
	assert_eq(panel.position, _flush(-1))
	assert_eq(panel.view.position.x, 496.0, "comes out to the left")
	assert_eq(panel.view._body.region_rect.position.x, 124.0, "the left version")
	assert_eq(farm.position, where)


func test_the_farm_makes_room_when_neither_side_has_it() -> void:
	area = LAPTOP
	farm.position = Vector2i(448, 168)
	_open()
	assert_eq(farm.position, Vector2i(400, 168), "48 px over")
	assert_eq(panel.position, _flush(1))
	assert_true(LAPTOP.encloses(Rect2i(panel.position, panel.size)))
	actions.set_panel_open(false)
	panel.update(1.0)
	assert_eq(farm.position, Vector2i(400, 168), "doesn't move back")


func test_it_stays_with_the_farm() -> void:
	_open()
	farm.position += Vector2i(130, -40)
	panel.update(0.03)
	assert_eq(panel.position, _flush(1))


func test_the_side_changes_only_when_asked() -> void:
	_open()
	farm.position.x = WIDE.end.x - farm.size.x
	panel.update(0.03)
	assert_eq(panel.position, _flush(1), "not during a drag")
	panel.pick_side()
	assert_eq(panel.position, _flush(-1), "after it")


func test_every_size_stays_flush() -> void:
	area = LAPTOP
	_open()
	for px in FarmActions.SIZES:
		actions.set_px(px)
		farm.size = FarmView.ART * px
		farm.position = (LAPTOP.size - farm.size) / 2
		panel.change_size()
		assert_eq(panel.size, PanelView.SIZE * px)
		assert_eq(panel.view.scale, Vector2(px, px))
		assert_eq(panel.position, _flush(1))
		assert_eq(panel.view.position.x, 0.0)
		assert_true(LAPTOP.encloses(Rect2i(panel.position, panel.size)), "%dx on screen" % px)


func test_a_size_change_while_closed_leaves_the_farm_alone() -> void:
	area = LAPTOP
	farm.position = Vector2i(448, 168)
	panel.change_size()
	assert_eq(farm.position, Vector2i(448, 168))
	assert_false(panel.visible)


func test_it_goes_and_comes_back_with_the_farm() -> void:
	_open()
	panel.farm_hiding()
	assert_false(panel.visible)
	panel.update(0.1)
	assert_false(panel.visible, "stays away while the farm is hidden")
	panel.farm_shown()
	assert_true(panel.visible)
	assert_eq(panel.view.position.x, 0.0, "without sliding again")


func test_closed_stays_closed_after_hide_and_show() -> void:
	panel.farm_hiding()
	panel.farm_shown()
	panel.update(0.1)
	assert_false(panel.visible)


func test_hidden_while_closing_stays_closed() -> void:
	_open()
	actions.set_panel_open(false)
	panel.update(0.05)
	panel.farm_hiding()
	panel.farm_shown()
	assert_false(panel.visible)
	actions.set_panel_open(true)
	assert_eq(panel.view.position.x, -496.0, "slides from the start next time")


func test_every_showing_is_reported() -> void:
	# Godot puts it on top each time, so main.gd has to put the choice back.
	watch_signals(panel)
	_open()
	assert_signal_emit_count(panel, "put_up", 1)
	panel.farm_hiding()
	panel.farm_shown()
	assert_signal_emit_count(panel, "put_up", 2)


func test_the_buttons_do_what_they_say() -> void:
	watch_signals(actions)
	_open()
	_click(&"speed_5")
	assert_eq(actions.speed, 5)
	_click(&"feed")
	assert_signal_emitted_with_parameters(actions, "asked", [&"feed"])
	_click(&"clean")
	assert_signal_emitted_with_parameters(actions, "asked", [&"clean"])
	_click(&"auto_care")
	assert_true(actions.auto_care)
	_click(&"auto_care")
	assert_false(actions.auto_care)


func test_dragging_and_right_click() -> void:
	watch_signals(panel)
	_open()
	_click(&"feed")
	assert_signal_not_emitted(panel, "drag_started", "a button isn't a handle")
	_mouse(&"card", true)
	assert_signal_emit_count(panel, "drag_started", 1)
	_mouse(&"feed", true, MOUSE_BUTTON_RIGHT)
	assert_signal_emit_count(panel, "menu_asked", 1)


func test_a_click_during_the_slide_hits_what_is_seen() -> void:
	actions.set_panel_open(true)
	panel.update(0.1)  # the picture is 62 art pixels to the left
	_mouse(&"speed_1", true)
	assert_eq(panel.buttons.pressed, &"speed_5")
