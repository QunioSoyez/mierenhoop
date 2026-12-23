extends GutTest
## Quitting and starting again (Phase 4 step 2, design §7): the farm comes back
## with the user's choices, in the same place. Runs the real main.gd with its
## own settings file.

const Main := preload("res://test/main_for_tests.gd")
const AT := Vector2i(300, 120)

var main: Main
var _fps := Engine.max_fps


func before_each() -> void:
	Main.clear()
	main = _start()


func after_each() -> void:
	Engine.max_fps = _fps


func after_all() -> void:
	Main.clear()


func _start(screens: Array[Rect2i] = []) -> Main:
	var m := Main.new()
	if not screens.is_empty():
		m.screens = screens
	add_child_autofree(m)
	m.set_process(false)
	return m


## What Quit does, without ending the test run; then a new start.
func _restart(screens: Array[Rect2i] = []) -> void:
	main._save_on_quit()
	main.free()
	main = _start(screens)


func _saved() -> String:
	return FileAccess.get_file_as_string(Main.PATH)


func test_choices_come_back() -> void:
	main.actions.set_px(2)
	main.actions.set_speed(5)
	main.actions.set_frame_color(&"purple")
	main.actions.set_ant_color(&"gold")
	assert_eq(main.view.ant_color, &"gold", "right away")
	main.actions.set_on_top(false)
	main.actions.set_auto_care(true)
	_restart()
	var a := main.actions
	assert_eq([a.px, a.speed, a.frame_color, a.on_top, a.auto_care, a.panel_open, a.ant_color],
			[2, 5, &"purple", false, true, false, &"gold"])
	assert_eq(main.win.size, FarmView.ART * 2)
	assert_eq(main.view.frame_color, &"purple")
	assert_eq(main.control_panel.view.frame_color, &"purple")
	assert_eq(main.view.ant_color, &"gold")
	assert_eq(main.panel.asked_speed, 5)
	assert_true(main.panel.auto_care_box.button_pressed)
	assert_false(main.control_panel.visible)


func test_a_custom_frame_color() -> void:
	main.actions.ask(&"custom_color")
	assert_true(main.hex_box.visible)
	main.hex_box.field.text = "FF69B4"
	main.hex_box.ok_button.pressed.emit()
	assert_eq(main.actions.frame_color, &"#ff69b4")
	_restart()
	assert_eq([main.actions.frame_color, main.view.frame_color, main.control_panel.view.frame_color],
			[&"#ff69b4", &"#ff69b4", &"#ff69b4"])


func test_hiding_the_farm_closes_the_hex_box() -> void:
	main.actions.ask(&"custom_color")
	main.actions.shown = false
	main._show_or_hide()
	assert_false(main.hex_box.visible)


func test_the_place_comes_back() -> void:
	main.win.position = AT
	_restart()
	assert_eq(main.win.position, AT)


func test_a_missing_monitor_brings_it_to_the_primary() -> void:
	main.win.position = Vector2i(-2000, 100)
	_restart([main.screens[0]])
	assert_eq(Rect2i(main.win.position, main.win.size).get_center(), main.screens[0].get_center())
	_restart()
	assert_eq(main.win.position, Vector2i(-2000, 100), "and back when the monitor is")


func test_the_panel_comes_back_open_and_all_the_way_out() -> void:
	main.win.position = Vector2i(100, 100)
	main.actions.set_panel_open(true)
	_restart()
	assert_true(main.control_panel.visible)
	assert_true(main.view.panel_open, "INFO is pressed in")
	assert_eq(main.control_panel.view.position.x, 0.0, "no slide")
	assert_eq(main.win.position, Vector2i(100, 100))
	assert_eq(main.control_panel.position.x, 100 + main.win.size.x)


func test_the_place_the_panel_pushed_it_to_is_the_one() -> void:
	main.win.position = Vector2i(448, 100)
	main.actions.set_panel_open(true)
	var pushed := main.win.position
	assert_ne(pushed, Vector2i(448, 100))
	main.actions.set_panel_open(false)
	_restart()
	assert_eq(main.win.position, pushed)


func test_quit_while_hidden_starts_visible_in_its_last_place() -> void:
	main.win.position = AT
	main._process(0.0)
	main.actions.set_shown(false)
	await wait_process_frames(2)  # it's deferred
	assert_false(main.win.visible)
	_restart()
	assert_true(main.win.visible)
	assert_eq(main.win.position, AT)


func test_a_minimized_place_is_not_saved() -> void:
	main.win.position = AT
	main._process(0.0)
	main.win.mode = Window.MODE_MINIMIZED
	main.win.position = Vector2i(-32000, -32000)  # where Windows parks it
	main._process(1.0)
	_restart()
	assert_eq(main.win.mode, Window.MODE_WINDOWED)
	assert_eq(main.win.position, AT)


func test_a_drag_is_saved_once_dropped() -> void:
	main._dragging = true
	main.win.position = AT
	main._note_place()
	main.settings.update(1.0)
	assert_eq(_saved(), "")
	main._dragging = false
	main._note_place()
	main.settings.update(1.0)
	assert_string_contains(_saved(), "Vector2i(300, 120)")


func test_a_change_is_saved_without_quitting() -> void:
	main.actions.set_speed(10)
	main._process(0.6)
	assert_string_contains(_saved(), "speed=10")


func test_starting_and_quitting_saves_nothing() -> void:
	main._process(1.0)
	main._save_on_quit()
	assert_eq(_saved(), "")


func test_new_farm_keeps_the_settings() -> void:
	main.actions.set_frame_color(&"red")
	main.actions.set_ant_color(&"black")
	main.actions.set_px(3)
	main._save_on_quit()
	var before := _saved()
	main.new_farm(9)
	main._save_on_quit()
	assert_eq(_saved(), before)
	assert_eq([main.actions.frame_color, main.actions.px], [&"red", 3])
	assert_eq(main.view.frame_color, &"red")
	assert_eq([main.actions.ant_color, main.view.ant_color], [&"black", &"black"])


func test_the_debug_panel_starts_clear_of_the_control_panel() -> void:
	main.actions.set_panel_open(true)
	_restart()
	var farm := Rect2i(main.win.position, main.win.size)
	var info := Rect2i(main.control_panel.position, main.control_panel.size)
	var debug := Rect2i(main.panel.position, main.panel.size)
	assert_false(debug.intersects(info))
	assert_false(debug.intersects(farm))
