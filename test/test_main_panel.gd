extends GutTest
## The control panel in the running app (Phase 4 step 1a): INFO opens and
## closes it, and it goes along with the farm window. Runs the real main.gd,
## without its Windows helpers.


class Main extends "res://main/main.gd":
	func _tuck_root_window() -> void:
		pass

	func _run_ps1(_script: String, _args: Array[String]) -> Dictionary:
		return {}


var main: Main
var _fps := Engine.max_fps


func before_each() -> void:
	main = Main.new()
	add_child_autofree(main)
	main.set_process(false)


func after_each() -> void:
	Engine.max_fps = _fps


func _click_info() -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = Vector2(BaseButtons.INFO.get_center() * main.actions.px)
		main.win.window_input.emit(e)


func _show_or_hide(on: bool) -> void:
	main.actions.set_shown(on)
	await wait_process_frames(2)  # it's deferred


func test_info_opens_and_closes_it() -> void:
	watch_signals(main.actions)
	_click_info()
	assert_true(main.actions.panel_open)
	assert_true(main.control_panel.visible)
	assert_true(main.view.panel_open, "INFO stays pressed in")
	_click_info()
	main.control_panel.update(1.0)
	assert_false(main.control_panel.visible)
	assert_false(main.view.panel_open)
	assert_signal_not_emitted(main.actions, "asked", "INFO isn't a request")


func test_hide_and_show_take_both() -> void:
	_click_info()
	main.control_panel.update(1.0)
	var order := []
	main.win.visibility_changed.connect(func() -> void: order.append("farm"))
	main.control_panel.visibility_changed.connect(func() -> void: order.append("panel"))
	await _show_or_hide(false)
	assert_false(main.win.visible)
	assert_false(main.control_panel.visible)
	assert_eq(order, ["panel", "farm"], "the panel goes first")
	order.clear()
	await _show_or_hide(true)
	assert_true(main.win.visible)
	assert_true(main.control_panel.visible)
	assert_eq(order, ["farm", "panel"], "and comes back last")


func test_closed_stays_closed() -> void:
	await _show_or_hide(false)
	await _show_or_hide(true)
	assert_false(main.control_panel.visible)


func test_tray_click_on_a_minimized_farm_brings_both_back() -> void:
	_click_info()
	main.win.mode = Window.MODE_MINIMIZED
	main._on_tray_pressed(MOUSE_BUTTON_LEFT, Vector2i.ZERO)
	assert_eq(main.win.mode, Window.MODE_WINDOWED)
	assert_true(main.win.visible)
	assert_true(main.control_panel.visible)


func test_opening_puts_the_on_top_choice_back() -> void:
	main.on_top_switch._now = false
	_click_info()
	assert_true(main.on_top_switch._now, "Godot opened it on top")


func test_it_follows_color_size_and_new_farm() -> void:
	_click_info()
	main.actions.set_frame_color(&"red")
	assert_eq(main.control_panel.view.frame_color, &"red")
	main.actions.set_px(2)
	assert_eq(main.control_panel.size, PanelView.SIZE * 2)
	main.new_farm(9)
	assert_eq(main.control_panel.view.farm, main.farm)


func test_dragging_the_panel_moves_the_farm() -> void:
	_click_info()
	main.control_panel.drag_started.emit()
	assert_true(main._dragging)
