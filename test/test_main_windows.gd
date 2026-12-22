extends GutTest
## The Windows features in the app (Phase 4 step 4, design §7): one copy at a
## time, behind full-screen apps, Always on top and Start with Windows. Runs the
## real main.gd with a pretend extension.

const Main := preload("res://test/main_for_tests.gd")
const PretendWindows := preload("res://test/pretend_windows.gd")
const VIDEO := 50

var windows: PretendWindows
var _fps := Engine.max_fps


func before_each() -> void:
	Main.clear()
	windows = PretendWindows.new()


func after_each() -> void:
	Engine.max_fps = _fps


func after_all() -> void:
	Main.clear()


func _start(change := func(_m: Main) -> void: pass) -> Main:
	var m := Main.new()
	m.pretend = windows
	change.call(m)
	add_child_autofree(m)
	m.set_process(false)
	windows.calls.clear()
	return m


func _start_video(m: Main) -> void:
	windows.full = [VIDEO]
	windows.use(VIDEO)
	m._process(1.1)


# --- one copy at a time ----------------------------------------------------

func test_a_second_copy_calls_the_first_and_leaves_no_trace() -> void:
	windows.first = false
	var m := Main.new()
	m.pretend = windows
	add_child_autofree(m)
	assert_eq(windows.calls, ["claim Mierenhoop.SingleInstance.Dev", "call first copy"])
	assert_true(m.ended)
	assert_false(m.is_processing())
	assert_null(m.win, "no farm window")
	assert_null(m.tray)
	for path: String in [Main.PATH, Main.SAVE]:
		assert_false(FileAccess.file_exists(path), path)


func test_the_first_copy_starts_normally() -> void:
	var m := Main.new()
	m.pretend = windows
	add_child_autofree(m)
	assert_eq(windows.calls, ["claim Mierenhoop.SingleInstance.Dev"])
	assert_false(m.ended)
	assert_true(m.win.visible)


func test_a_call_shows_a_hidden_farm() -> void:
	var m := _start()
	m.actions.set_shown(false)
	await wait_process_frames(2)
	assert_false(m.win.visible)
	windows.called = true
	m._process(0.0)
	await wait_process_frames(2)
	assert_true(m.win.visible)
	assert_true(m.actions.shown, "the menu says Hide farm again")


func test_a_call_restores_a_minimized_farm() -> void:
	var m := _start()
	m.win.mode = Window.MODE_MINIMIZED
	windows.called = true
	m._process(0.0)
	assert_eq(m.win.mode, Window.MODE_WINDOWED)
	assert_true(m.win.visible)


# --- full-screen apps ------------------------------------------------------

func test_behind_and_back() -> void:
	var m := _start()
	_start_video(m)
	windows.full = []
	windows.use(VIDEO)
	m._process(1.1)
	assert_eq(windows.calls, ["behind 50", "on top"])


func test_the_panel_stays_open_behind_an_app() -> void:
	var m := _start()
	m.actions.set_panel_open(true)
	_start_video(m)
	assert_eq(windows.calls, ["behind 50"])
	assert_true(m.win.visible and m.control_panel.visible)


func test_called_up_from_behind() -> void:
	var m := _start()
	_start_video(m)
	windows.called = true
	m._process(0.0)
	assert_eq(windows.calls, ["behind 50", "on top"])
	m._process(0.5)
	assert_eq(windows.calls.size(), 2, "not sent straight back")


func test_a_regular_farm_is_left_alone() -> void:
	var m := _start()
	m.actions.set_on_top(false)
	m._process(0.0)
	_start_video(m)
	assert_eq(windows.calls, ["regular"])


func test_a_hidden_farm_stays_hidden() -> void:
	var m := _start()
	m.actions.set_shown(false)
	await wait_process_frames(2)
	_start_video(m)
	windows.full = []
	windows.use(VIDEO)
	m._process(1.1)
	assert_false(m.win.visible)
	assert_eq(windows.calls, [])


# --- Start with Windows ----------------------------------------------------

func test_start_with_windows_writes_and_removes_the_entry() -> void:
	var m := _start(func(n: Main) -> void: n.release = true)
	assert_true(m.actions.can_autostart)
	assert_false(m.actions.autostart)
	m.actions.set_autostart(true)
	assert_eq(windows.run_values, {"Mierenhoop": "\"%s\"" % OS.get_executable_path().replace("/", "\\")})
	m.actions.set_autostart(false)
	assert_eq(windows.run_values, {})


func test_start_with_windows_shows_what_windows_has() -> void:
	windows.run_values = {"Mierenhoop": "\"C:\\somewhere\\Mierenhoop.exe\""}
	assert_true(_start(func(n: Main) -> void: n.release = true).actions.autostart)
	assert_eq(windows.run_values.size(), 1, "starting changes nothing")


func test_a_dev_run_cannot_start_with_windows() -> void:
	var m := _start()
	assert_false(m.actions.can_autostart)
	assert_true(m.actions.can_switch_on_top)
	m.actions.set_autostart(true)
	assert_eq(windows.run_values, {}, "it would start Godot itself")
	assert_false(m.actions.autostart)


func test_a_refused_change_takes_the_check_mark_back() -> void:
	var m := _start(func(n: Main) -> void: n.release = true)
	windows.refuses = true
	m.actions.set_autostart(true)
	assert_false(m.actions.autostart)
	assert_false(FarmMenu.is_checked(FarmMenu.Id.AUTOSTART, m.actions))


# --- without the extension -------------------------------------------------

func test_everything_else_works_without_the_extension() -> void:
	windows = null
	var m := Main.new()
	m.pretend = null
	add_child_autofree(m)
	m.set_process(false)
	m._process(1.1)
	m.actions.set_on_top(false)
	m.actions.set_autostart(true)
	m.actions.set_panel_open(true)
	m._process(1.1)
	m._bring_to_front()
	assert_true(m.win.visible)
	assert_false(m.actions.autostart)
	assert_false(m.actions.can_switch_on_top or m.actions.can_autostart)
