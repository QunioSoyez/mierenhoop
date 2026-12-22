extends Node
## Starts Mierenhoop (design §7): one borderless farm window with see-through
## corners, plus Godot's main window tucked away (1x1, click-through, no
## taskbar button), as in Duizendpoot and the Phase 0 window test.
## Drag the frame (not the glass) to move it; right-click for the menu.
## The buttons on the base (BaseButtons) click instead of
## dragging, lit or not; Feed with max_piles out does nothing (design §5.5).
## INFO opens the control panel (PanelWindow), a second window tied to the farm.
## Every choice and request (menus, buttons, both panels) goes through FarmActions; _on_changed() and _on_asked() do the work.
## The choices and the farm's place are remembered in settings.cfg (SettingsFile).
## The farm is saved every SAVE_EVERY seconds and on quit (SaveFile), and comes
## back as it was; it stands still while the app is closed. Dev runs have their
## own save, so debug workers and bodies stay out of the real farm, and also
## open the debug panel beside the farm.
## The sim gets at most STEP_BUDGET_MS of work per frame; above that the farm
## runs slower than asked instead of the window stuttering (the panel shows the
## real speed).
## Tray icon: left-click shows the farm and brings it to the front, right-click
## opens the same menu. Windows draws that one, and the farm stands still while
## it's open. A hidden farm keeps running.
## Always on top never goes through Godot's setting (it freezes the window): see
## OnTopSwitch. set_topmost.ps1 makes the change until the Windows extension.

const STEP_BUDGET_MS := 20.0
const TRAY_ICON := preload("res://art/ui/tray_icon.png")  # tools/art/make_tray_icon.py
const SAVE_EVERY := 60.0  # seconds of real time
const MENU_REFRESH := 0.5  # seconds between menu updates (its status line)

var farm: Farm
var view: FarmView
var win: Window
var actions := FarmActions.new()
var tuning: TuningValues
var settings: SettingsFile
var save: SaveFile
var _save_wait := SAVE_EVERY
var _place: Vector2i  # where the farm was last noted for the settings
var menu: PopupMenu
var tray: StatusIndicator
var tray_menu: PopupMenu
var new_farm_box: NewFarmBox
var notice: NoticeBox
var on_top_switch := OnTopSwitch.new(_start_on_top_call, _on_top_call_running)
var _on_top_call := {}  # the running PowerShell helper (stdio, stderr, pid)
var _menu_t := 0.0
var buttons := BaseButtons.new()
var control_panel: PanelWindow
var panel: DebugPanel  # dev runs only, else null
var _step_ms := 0.05  # recent average time per step
var _actual := 1.0  # recent average real speed
var _dragging := false
var _grab := Vector2i.ZERO  # mouse position inside the window when the drag started


func _ready() -> void:
	Engine.max_fps = 30
	tuning = TuningValues.from_file("res://tuning.cfg")
	actions.px = clampi(tuning.scale, 2, 4)
	settings = SettingsFile.new(_settings_path())
	settings.load_into(actions)
	actions.changed.connect(_on_changed)
	actions.asked.connect(_on_asked)
	_make_window()
	_make_tray()
	if OS.is_debug_build():
		_make_panel()
	var text := _load_farm()
	_show_loaded()
	if text != "":
		_tell.call_deferred(text)
	_tuck_root_window.call_deferred()


func _settings_path() -> String:
	return "user://settings.cfg"


func _save_path() -> String:
	return "user://save-dev.json" if OS.is_debug_build() else "user://save.json"


## The loaded choices that aren't already in how the windows were made. Always
## on top isn't here: OnTopSwitch sees the difference by itself.
func _show_loaded() -> void:
	_show_frame_color()
	view.panel_open = actions.panel_open
	control_panel.farm_shown()
	if panel != null:
		_place_panel()
	_place = win.position


## The saved farm, or a new one. Returns what the user should be told, or "".
func _load_farm() -> String:
	save = SaveFile.new(_save_path())
	farm = save.read(tuning)
	var text := NoticeBox.about_save(save, farm != null)
	if farm != null:
		print("Farm loaded, seed %d" % farm.rng.seed)
	else:
		farm = _made_new(randi())
	_show_farm()
	return text


func _tell(text: String) -> void:
	notice.say(text, Rect2i(win.position, win.size))


## Replaces the farm with a new one from `seed_value`. It's saved at once; the
## old one is kept until the next time.
func new_farm(seed_value: int) -> void:
	var old := farm
	farm = _made_new(seed_value)
	save.start_over(old, farm)
	_save_wait = SAVE_EVERY
	_show_farm()


func _made_new(seed_value: int) -> Farm:
	print("New farm, seed %d" % seed_value)
	return Farm.new(seed_value, tuning)


func _show_farm() -> void:
	view.show_farm(farm)
	control_panel.view.show_farm(farm)
	if panel != null:
		panel.show_seed(farm.rng.seed)


func _save_farm() -> void:
	_save_wait = SAVE_EVERY
	save.write(farm)


func _process(delta: float) -> void:
	if actions.auto_care:
		if farm.needs_feed():
			farm.feed()
		if farm.needs_clean():
			farm.clean()
	_run_sim(delta)
	_menu_t -= delta
	if _menu_t <= 0.0:
		_menu_t = MENU_REFRESH
		_refresh_menu()
	buttons.cancel_if_let_go(win)
	if _dragging:
		if DisplayServer.mouse_get_button_state() & MOUSE_BUTTON_MASK_LEFT:
			win.position = DisplayServer.mouse_get_position() - _grab
		else:
			_dragging = false
			control_panel.pick_side()
	if win.size != FarmView.ART * actions.px and win.mode == Window.MODE_WINDOWED:
		_apply_size()  # Windows may resize it on a monitor with another scale
	control_panel.update(delta)
	_note_place()
	settings.update(delta)
	_save_wait -= delta
	if _save_wait <= 0.0:
		_save_farm()
	if win.visible and OS.get_name() == "Windows":
		on_top_switch.update(_hwnd(win), actions.on_top)


## Advances the farm within the per-frame budget and keeps the averages the
## panel shows.
func _run_sim(delta: float) -> void:
	var limit := maxi(1, floori(STEP_BUDGET_MS / maxf(_step_ms, 0.001)))
	var t0 := Time.get_ticks_usec()
	var n := farm.advance(delta, actions.speed, limit)
	if n > 0:
		var per := (Time.get_ticks_usec() - t0) / 1000.0 / n
		_step_ms = lerpf(_step_ms, per, 0.1)
	if delta > 0.0:
		_actual = lerpf(_actual, n * Farm.STEP_SECONDS / delta, 0.05)
	if panel != null:
		panel.actual_speed = _actual
		panel.step_ms = _step_ms


func _make_panel() -> void:
	panel = DebugPanel.new(view)
	panel.speed_picked.connect(actions.set_speed)
	panel.new_farm_asked.connect(new_farm)
	panel.workers_asked.connect(func(n: int) -> void:
		for i in n:
			farm.add_worker())
	panel.feed_asked.connect(actions.ask.bind(&"feed"))
	panel.clean_asked.connect(actions.ask.bind(&"clean"))
	panel.bodies_asked.connect(_add_bodies)
	panel.auto_care_toggled.connect(actions.set_auto_care)
	add_child(panel)
	panel.show_speed(actions.speed)
	panel.show_auto_care(actions.auto_care)


## Beside the farm and its control panel, on the side with room.
func _place_panel() -> void:
	const GAP := 12
	var both := Rect2i(win.position, win.size)
	if control_panel.visible:
		both = both.merge(Rect2i(control_panel.position, control_panel.size))
	var size := Vector2i(panel.get_contents_minimum_size()).max(panel.size)
	var right := WindowPlace.beside(both, size.x + GAP, _screen_under(both)) == 1
	panel.position = Vector2i(both.end.x + GAP if right else both.position.x - GAP - size.x, both.position.y)


## Debug panel: `n` worker bodies at random surface spots outside the waste
## corner, for the carriers to take away (as the tests add them).
func _add_bodies(n: int) -> void:
	for i in n:
		var x := randi_range(1, farm.waste_from() - 1) + 0.5
		farm.colony.bodies.append(Colony.Item.new(&"body", Vector2(x, -0.5), &"worker"))


# --- window ----------------------------------------------------------------

func _make_window() -> void:
	win = Window.new()
	win.title = "Mierenhoop"
	win.borderless = true
	win.transparent = true
	win.transparent_bg = true
	win.unresizable = true
	win.always_on_top = true  # set once at start; never flipped through Godot
	win.initial_position = Window.WINDOW_INITIAL_POSITION_ABSOLUTE
	win.size = FarmView.ART * actions.px
	if settings.has_position:
		win.position = WindowPlace.restored(settings.position, win.size, _screens(), _primary())
	else:
		win.position = WindowPlace.over(_primary(), win.size, _primary())
	view = FarmView.new()
	view.buttons = buttons
	win.add_child(view)
	win.window_input.connect(_on_input)
	win.close_requested.connect(_quit)
	add_child(win)
	control_panel = PanelWindow.new(win, actions)
	control_panel.screen_under = _screen_under
	control_panel.put_up.connect(on_top_switch.godot_put_it_on_top)
	control_panel.drag_started.connect(_start_drag)
	control_panel.menu_asked.connect(_open_menu)
	win.add_child(control_panel)
	menu = FarmMenu.build(actions)
	win.add_child(menu)
	new_farm_box = NewFarmBox.new()
	new_farm_box.confirmed.connect(func() -> void: new_farm(randi()))
	add_child(new_farm_box)
	notice = NoticeBox.new()
	add_child(notice)
	_apply_size()


## The usable part of every screen.
func _screens() -> Array[Rect2i]:
	var all: Array[Rect2i] = []
	for i in DisplayServer.get_screen_count():
		all.append(DisplayServer.screen_get_usable_rect(i))
	return all


func _screen_under(window: Rect2i) -> Rect2i:
	return WindowPlace.screen_under(window)


func _primary() -> Rect2i:
	return DisplayServer.screen_get_usable_rect(DisplayServer.get_primary_screen())


## Remembers where the farm is once it has moved. Not halfway a drag, and not
## while hidden or minimized (Windows parks it far off screen). A farm brought
## back from a missing monitor keeps its old place in the file until it moves.
func _note_place() -> void:
	if _dragging or not win.visible or win.mode != Window.MODE_WINDOWED or win.position == _place:
		return
	_place = win.position
	settings.note_position(_place)


## Size picked: the farm keeps its middle, then moves fully onto its screen, and
## over a bit more if the control panel needs the room.
func _change_size() -> void:
	var before := Rect2i(win.position, win.size)
	var area := _screen_under(before)
	_apply_size()
	win.position = WindowPlace.over(before, win.size, area)
	control_panel.change_size()


func _apply_size() -> void:
	view.scale = Vector2(actions.px, actions.px)
	win.size = FarmView.ART * actions.px
	win.mouse_passthrough_polygon = _outline(actions.px)


## The frame's outline in window pixels. Outside it the window is see-through
## and clicks go to whatever is behind.
func _outline(s: int) -> PackedVector2Array:
	var w := FarmView.ART.x
	var h := FarmView.ART.y
	var n := FarmView.NOTCH
	var nh := FarmView.NOTCH_H
	var pts := PackedVector2Array([
		Vector2(n, 0), Vector2(w - n, 0), Vector2(w - n, nh), Vector2(w, nh),
		Vector2(w, h - nh), Vector2(w - n, h - nh), Vector2(w - n, h), Vector2(n, h),
		Vector2(n, h - nh), Vector2(0, h - nh), Vector2(0, nh), Vector2(n, nh)])
	for i in pts.size():
		pts[i] *= s
	return pts


func _on_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null:
		return
	if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
		var clicked := buttons.release(mb.position, actions.px)
		if clicked == &"info":
			actions.set_panel_open(not actions.panel_open)
		elif clicked != &"":
			actions.ask(clicked)  # &"feed" or &"clean"
		return
	if not mb.pressed:
		return
	if mb.button_index == MOUSE_BUTTON_LEFT:
		if buttons.press(mb.position, actions.px):
			return  # on a button: no drag
		var glass := FarmView.GLASS
		if not Rect2(glass.position * actions.px, glass.size * actions.px).has_point(mb.position):
			_start_drag()
	elif mb.button_index == MOUSE_BUTTON_RIGHT:
		_open_menu()


## From the farm's frame or the control panel; the two move together.
func _start_drag() -> void:
	_dragging = true
	_grab = DisplayServer.mouse_get_position() - win.position


func _open_menu() -> void:
	_refresh_menu()
	menu.popup(Rect2i(DisplayServer.mouse_get_position(), Vector2i.ZERO))


# --- tray, hide and show ---------------------------------------------------

func _make_tray() -> void:
	tray_menu = FarmMenu.build(actions)
	add_child(tray_menu)
	tray = StatusIndicator.new()
	tray.tooltip = "Mierenhoop"
	tray.icon = TRAY_ICON
	add_child(tray)
	tray.menu = tray.get_path_to(tray_menu)
	tray.pressed.connect(_on_tray_pressed)


func _on_tray_pressed(button: int, _at: Vector2i) -> void:
	if button != MOUSE_BUTTON_LEFT:
		return
	if actions.shown:
		_bring_to_front()
	else:
		actions.set_shown(true)


func _show_or_hide() -> void:
	if actions.shown:
		_show_farm_again()
		_bring_to_front()
	else:
		_dragging = false
		buttons.cancel()
		menu.hide()
		new_farm_box.hide()
		control_panel.farm_hiding()
		win.hide()


## The farm, then the control panel if it's open. Godot puts both on top.
func _show_farm_again() -> void:
	control_panel.farm_hiding()
	show_again(win)
	on_top_switch.godot_put_it_on_top()
	control_panel.farm_shown()


## Shows `w`, also from minimized. Not by setting its mode while it's on screen:
## Godot then marks a borderless window invisible in Windows, and only a
## see-through outline comes back. Hiding first makes a new window, on top.
static func show_again(w: Window) -> void:
	w.hide()
	w.mode = Window.MODE_WINDOWED  # else it would be made minimized again
	w.show()


func _bring_to_front() -> void:
	if win.mode == Window.MODE_MINIMIZED:
		_show_farm_again()
	win.grab_focus()


## Not waited for: the helper calls into our window, which must keep answering.
func _start_on_top_call(hwnd: int, on: bool) -> void:
	_on_top_call = _run_ps1("set_topmost.ps1", ["-Hwnd", str(hwnd), "-Mode", "on" if on else "off"])


func _on_top_call_running() -> bool:
	return not _on_top_call.is_empty() and OS.is_process_running(_on_top_call.pid)


func _refresh_menu() -> void:
	FarmMenu.refresh(menu, actions, farm)
	FarmMenu.refresh(tray_menu, actions, farm)


# --- actions ---------------------------------------------------------------

## A choice changed, whoever changed it.
func _on_changed(what: StringName) -> void:
	match what:
		&"speed":
			if panel != null:
				panel.show_speed(actions.speed)
		&"auto_care":
			if panel != null:
				panel.show_auto_care(actions.auto_care)
		&"px":
			_change_size()
		&"frame_color":
			_show_frame_color()
		&"panel_open":
			view.panel_open = actions.panel_open
			control_panel.open_or_close()
		&"shown":
			_show_or_hide.call_deferred()  # not while its own menu is still closing
	settings.note(what, actions.get(what))
	_refresh_menu()


func _show_frame_color() -> void:
	view.set_frame_color(actions.frame_color)
	control_panel.view.set_frame_color(actions.frame_color)


func _on_asked(what: StringName) -> void:
	match what:
		&"feed":
			farm.feed()  # does nothing with max_piles already out
		&"clean":
			farm.clean()
		&"new_farm":
			new_farm_box.open(Rect2i(win.position, win.size))
		&"quit":
			_quit()


func _quit() -> void:
	_save_on_quit()
	get_tree().quit()


func _save_on_quit() -> void:
	_dragging = false
	_note_place()
	settings.save_now()
	_save_farm()


# --- main window (from Duizendpoot) ----------------------------------------

func _tuck_root_window() -> void:
	var root := get_window()
	root.mouse_passthrough = true
	root.size = Vector2i(1, 1)
	root.position = _primary().position
	if OS.get_name() != "Windows":
		return
	# No taskbar button or Alt+Tab entry for the main window. Phase 4 moves this
	# into the Windows extension. Not waited for: the helper calls into our
	# window, which must keep answering.
	_run_ps1("set_tool_window.ps1", ["-Hwnd", str(_hwnd(root))])


func _hwnd(w: Window) -> int:
	return DisplayServer.window_get_native_handle(DisplayServer.WINDOW_HANDLE, w.get_window_id())


## Starts a PowerShell helper from main/ and doesn't wait for it.
func _run_ps1(script: String, args: Array[String]) -> Dictionary:
	var all := PackedStringArray(["-NoProfile", "-ExecutionPolicy", "Bypass", "-File",
			ProjectSettings.globalize_path("res://main/" + script)])
	all.append_array(PackedStringArray(args))
	var p := OS.execute_with_pipe("powershell.exe", all, false)
	if p.is_empty():
		push_warning("Couldn't start %s." % script)
	return p
