extends Node
## THROWAWAY Phase 0 spike: does one farm window behave like a regular Windows window?
## The farm is its own child Window (like the real app). Godot's main window is tucked
## away (1x1, click-through, no taskbar button), as in Duizendpoot.
## A test ant walks all the time, so a frozen window is easy to spot.
##
## Always on top uses a direct Windows call (set_topmost.ps1): Godot's own switch froze
## the window on Michael's PC (Dec 17). The Godot flip stays in the menu to compare.
##
## Controls: drag the frame (not the glass) to move, right-click for the menu.
## Tray icon: left-click = bring the farm to the front, right-click = the same menu.
## Run from the repo root:
##   C:\games\GODOT\Godot_v4.6.2-stable_win64_console.exe --path . res://spike/window_test.tscn

const ART := Vector2i(256, 176)  # drawn size; shown at exactly 2x, 3x or 4x
const NOTCH := 12  # the see-through corners: this wide...
const NOTCH_H := 10  # ...and this high
const GLASS := Rect2i(12, 10, 232, 144)  # inside of the frame
const SOIL_Y := 58  # top of the soil (top bar 10 + sky 48)
const FLIPS := 20  # "flip test": 10 times off and 10 times on

enum Menu { ON_TOP, FLIP_WIN, FLIP_GODOT, SIZE_2, SIZE_3, SIZE_4, INFO, QUIT }
const SIZES := {
	2: [Menu.SIZE_2, "Small (512 x 352)"],
	3: [Menu.SIZE_3, "Medium (768 x 528)"],
	4: [Menu.SIZE_4, "Large (1024 x 704)"],
}

var farm: Window
var view: FarmView
var tray: StatusIndicator
var menus: Array[PopupMenu] = []  # farm menu and tray menu, kept the same
var px := 3
var on_top := true
var _dragging := false
var _grab := Vector2i.ZERO  # mouse position inside the window when the drag started
var _last_screen := -1
var _flips_left := 0
var _flip_t := 0.0
var _helpers: Array[Dictionary] = []  # PowerShell helpers still running (stdio, stderr, pid, label)


## Draws in art pixels (256x176); the node is scaled up by a whole number.
class FarmView extends Node2D:
	const FRAME := Color("2f8f4e")
	const FRAME_DARK := Color("1f6336")
	const FRAME_LIGHT := Color("5fbf7c")
	const ANT := Color("7a3018")
	var t := 0.0

	func _process(delta: float) -> void:
		t += delta
		queue_redraw()

	func _draw() -> void:
		# Frame: full width in the middle, narrower at the top and bottom.
		draw_rect(Rect2(NOTCH, 0, ART.x - NOTCH * 2, ART.y), FRAME)
		draw_rect(Rect2(0, NOTCH_H, ART.x, ART.y - NOTCH_H * 2), FRAME)
		draw_rect(Rect2(NOTCH, 0, ART.x - NOTCH * 2, 1), FRAME_LIGHT)
		draw_rect(Rect2(0, NOTCH_H, 1, ART.y - NOTCH_H * 2), FRAME_LIGHT)
		draw_rect(Rect2(NOTCH, ART.y - 1, ART.x - NOTCH * 2, 1), FRAME_DARK)
		draw_rect(Rect2(ART.x - 1, NOTCH_H, 1, ART.y - NOTCH_H * 2), FRAME_DARK)
		# Sky and soil.
		draw_rect(Rect2(GLASS), Color("bfe3f2"))
		draw_rect(Rect2(GLASS.position.x, SOIL_Y, GLASS.size.x, GLASS.end.y - SOIL_Y), Color("d9b77c"))
		# Sharpness patches: a 1 px checkerboard and 1 px stripes. Even = sharp, uneven = blurry.
		for y in 16:
			for x in 16:
				if (x + y) % 2 == 0:
					draw_rect(Rect2(24 + x, 20 + y, 1, 1), Color.BLACK)
		for x in range(0, 24, 2):
			draw_rect(Rect2(48 + x, 20, 1, 16), Color.BLACK)
		# Spinner: one step every 1/4 s, a second way to see that drawing hasn't stopped.
		var spots: Array[Vector2] = [Vector2(0, 0), Vector2(8, 0), Vector2(8, 8), Vector2(0, 8)]
		for i in 4:
			var lit := int(t * 4.0) % 4 == i
			draw_rect(Rect2(Vector2(220, 20) + spots[i], Vector2(6, 6)),
				Color("e03c31") if lit else Color("8fb6c6"))
		_draw_ant()

	## Walks back and forth over the soil.
	func _draw_ant() -> void:
		var span := 200.0
		var d := fposmod(t * 30.0, span * 2.0)
		var right := d < span
		var x := floorf(24.0 + (d if right else span * 2.0 - d))
		var y := SOIL_Y - 4.0
		var step := int(t * 8.0) % 2
		for part: Rect2 in [Rect2(0, 0, 3, 3), Rect2(3, 1, 2, 2), Rect2(5, 0, 3, 3)]:
			draw_rect(Rect2(Vector2(x, y) + part.position, part.size), ANT)
		for i in 3:
			draw_rect(Rect2(x + 2 + i * 2 - step, y + 3, 1, 1), ANT)
		draw_rect(Rect2(x + (8 if right else -1), y, 1, 1), ANT)


func _ready() -> void:
	Engine.max_fps = 30
	_make_farm()
	_make_tray()
	_sync_menus()
	_tuck_root_window.call_deferred()
	_print_info()


func _make_farm() -> void:
	farm = Window.new()
	farm.title = "Mierenhoop"
	farm.borderless = true
	farm.transparent = true
	farm.transparent_bg = true
	farm.unresizable = true
	farm.always_on_top = on_top
	farm.size = ART * px
	var area := DisplayServer.screen_get_usable_rect(DisplayServer.get_primary_screen())
	farm.initial_position = Window.WINDOW_INITIAL_POSITION_ABSOLUTE
	farm.position = area.position + (area.size - farm.size) / 2
	view = FarmView.new()
	farm.add_child(view)
	farm.window_input.connect(_on_farm_input)
	farm.close_requested.connect(func() -> void: _quit("closed from the taskbar or Alt+F4"))
	farm.focus_entered.connect(func() -> void: print("Farm window: focus in"))
	farm.focus_exited.connect(func() -> void: print("Farm window: focus out"))
	add_child(farm)
	farm.add_child(_make_menu())
	_apply_size()


func _apply_size() -> void:
	view.scale = Vector2(px, px)
	farm.size = ART * px
	farm.mouse_passthrough_polygon = _outline(px)


## The frame's outline in window pixels. Outside it the window is see-through and
## clicks go to whatever is behind.
func _outline(s: int) -> PackedVector2Array:
	var w := ART.x
	var h := ART.y
	var pts := PackedVector2Array([
		Vector2(NOTCH, 0), Vector2(w - NOTCH, 0), Vector2(w - NOTCH, NOTCH_H), Vector2(w, NOTCH_H),
		Vector2(w, h - NOTCH_H), Vector2(w - NOTCH, h - NOTCH_H), Vector2(w - NOTCH, h), Vector2(NOTCH, h),
		Vector2(NOTCH, h - NOTCH_H), Vector2(0, h - NOTCH_H), Vector2(0, NOTCH_H), Vector2(NOTCH, NOTCH_H)])
	for i in pts.size():
		pts[i] *= s
	return pts


# ---------------------------------------------------------------- menus

## The farm and the tray each get their own copy: Godot hands the tray's menu to
## Windows, so one menu can't safely be used for both.
func _make_menu() -> PopupMenu:
	var m := PopupMenu.new()
	m.add_check_item("Always on top", Menu.ON_TOP)
	m.add_item("Flip on top 10 times, Windows call (test)", Menu.FLIP_WIN)
	m.add_item("Flip on top 10 times, Godot (test, froze before)", Menu.FLIP_GODOT)
	m.add_separator()
	for s: int in SIZES:
		m.add_radio_check_item(SIZES[s][1], SIZES[s][0])
	m.add_separator()
	m.add_item("Print info (test)", Menu.INFO)
	m.add_item("Quit", Menu.QUIT)
	m.id_pressed.connect(_on_menu)
	menus.append(m)
	return m


func _sync_menus() -> void:
	for m in menus:
		m.set_item_checked(m.get_item_index(Menu.ON_TOP), on_top)
		for s: int in SIZES:
			m.set_item_checked(m.get_item_index(SIZES[s][0]), s == px)


func _make_tray() -> void:
	var tray_menu := _make_menu()
	add_child(tray_menu)
	tray = StatusIndicator.new()
	tray.tooltip = "Mierenhoop (window test)"
	tray.icon = _tray_icon()
	add_child(tray)
	tray.menu = tray.get_path_to(tray_menu)
	tray.pressed.connect(_on_tray_pressed)


## Placeholder: a small green farm with soil.
func _tray_icon() -> ImageTexture:
	var img := Image.create_empty(32, 32, false, Image.FORMAT_RGBA8)
	img.fill_rect(Rect2i(1, 3, 30, 26), FarmView.FRAME)
	img.fill_rect(Rect2i(5, 7, 22, 18), Color("bfe3f2"))
	img.fill_rect(Rect2i(5, 14, 22, 11), Color("d9b77c"))
	img.fill_rect(Rect2i(14, 14, 3, 8), Color("7a3018"))
	return ImageTexture.create_from_image(img)


func _on_tray_pressed(button: int, _at: Vector2i) -> void:
	if button == MOUSE_BUTTON_LEFT:
		print("Tray left-click: bring the farm to the front")
		if farm.mode == Window.MODE_MINIMIZED:
			farm.mode = Window.MODE_WINDOWED
		farm.grab_focus()


func _on_menu(id: int) -> void:
	match id:
		Menu.ON_TOP:
			_set_on_top_win(not on_top)
		Menu.FLIP_WIN:
			print("Flip test (Windows call) started: about 10 s")
			_run_helper("set_topmost.ps1", PackedStringArray(["-Hwnd", str(_farm_hwnd()),
				"-Mode", "flip", "-Count", str(FLIPS), "-DelayMs", "500"]), "Flip test (Windows call)")
		Menu.FLIP_GODOT:
			_flips_left = FLIPS
			_flip_t = 0.0
		Menu.SIZE_2, Menu.SIZE_3, Menu.SIZE_4:
			for s: int in SIZES:
				if SIZES[s][0] == id:
					_set_size(s)
		Menu.INFO:
			_print_info()
		Menu.QUIT:
			_quit("menu")


## Godot's own switch (froze the window). Only used by the Godot flip test.
func _set_on_top(on: bool) -> void:
	on_top = on
	farm.always_on_top = on
	_sync_menus()
	print("Always on top (Godot): %s" % on)


## Direct Windows call (SetWindowPos), done by a PowerShell helper in this spike.
## Godot isn't told, so its own setting stays as it was at start (on).
func _set_on_top_win(on: bool) -> void:
	on_top = on
	_sync_menus()
	_run_helper("set_topmost.ps1", PackedStringArray(["-Hwnd", str(_farm_hwnd()),
		"-Mode", "on" if on else "off"]), "Always on top (Windows call) -> %s" % on)


func _farm_hwnd() -> int:
	return DisplayServer.window_get_native_handle(DisplayServer.WINDOW_HANDLE, farm.get_window_id())


## Keeps the farm's middle where it was, then pulls it fully onto its screen.
func _set_size(s: int) -> void:
	var middle := farm.position + farm.size / 2
	px = s
	_apply_size()
	var area := DisplayServer.screen_get_usable_rect(farm.current_screen)
	var at := middle - farm.size / 2
	farm.position = at.clamp(area.position, (area.end - farm.size).max(area.position))
	_sync_menus()
	print("Size: %dx = %s" % [px, farm.size])


func _quit(why: String) -> void:
	print("Quit: ", why)
	get_tree().quit()


# ---------------------------------------------------------------- moving

func _on_farm_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed:
		return
	if mb.button_index == MOUSE_BUTTON_LEFT:
		if not Rect2(GLASS.position * px, GLASS.size * px).has_point(mb.position):
			_dragging = true
			_grab = DisplayServer.mouse_get_position() - farm.position
	elif mb.button_index == MOUSE_BUTTON_RIGHT:
		menus[0].popup(Rect2i(DisplayServer.mouse_get_position(), Vector2i.ZERO))


func _process(delta: float) -> void:
	if _dragging:
		if DisplayServer.mouse_get_button_state() & MOUSE_BUTTON_MASK_LEFT:
			farm.position = DisplayServer.mouse_get_position() - _grab
		else:
			_dragging = false
	if farm.current_screen != _last_screen:
		_last_screen = farm.current_screen
		print("Farm is on screen %d (dpi %d), window size %s" % [_last_screen,
			DisplayServer.screen_get_dpi(_last_screen), farm.size])
	if farm.size != ART * px and farm.mode == Window.MODE_WINDOWED:
		# Windows may resize a window when it moves to a monitor with another scale.
		print("Windows resized the farm to %s; setting it back to %s" % [farm.size, ART * px])
		_apply_size()
	if _flips_left > 0:
		_flip_t -= delta
		if _flip_t <= 0.0:
			_flip_t = 0.5
			_flips_left -= 1
			_set_on_top(not on_top)
			if _flips_left == 0:
				print("Flip test (Godot) done: is the ant still walking?")
	_poll_helpers()


func _print_info() -> void:
	print("--- Info ---")
	for i in DisplayServer.get_screen_count():
		print("  screen %d%s: size %s, usable %s, dpi %d" % [i,
			" (primary)" if i == DisplayServer.get_primary_screen() else "",
			DisplayServer.screen_get_size(i), DisplayServer.screen_get_usable_rect(i),
			DisplayServer.screen_get_dpi(i)])
	print("  farm: screen %d, position %s, size %s, on top %s, fps %d" % [farm.current_screen,
		farm.position, farm.size, farm.always_on_top, Engine.get_frames_per_second()])


# ---------------------------------------------------------------- main window (from Duizendpoot)

func _tuck_root_window() -> void:
	var root := get_window()
	root.mouse_passthrough = true
	root.size = Vector2i(1, 1)
	root.position = DisplayServer.screen_get_usable_rect(DisplayServer.get_primary_screen()).position
	var hwnd := DisplayServer.window_get_native_handle(DisplayServer.WINDOW_HANDLE, root.get_window_id())
	# Spike only: no taskbar button or Alt+Tab entry for the main window. The real app
	# will do this (and the on-top switch) in the Windows extension.
	_run_helper("set_tool_window.ps1", PackedStringArray(["-Hwnd", str(hwnd)]), "Taskbar helper")


## Starts a PowerShell helper from spike\ and does NOT wait for it: the helpers call
## into our windows, which must keep answering, so waiting would deadlock.
func _run_helper(script: String, args: PackedStringArray, label: String) -> void:
	if OS.get_name() != "Windows":
		print("(not Windows) skipped: ", label)
		return
	var ps1 := ProjectSettings.globalize_path("res://spike/" + script)
	var p := OS.execute_with_pipe("powershell.exe", PackedStringArray(["-NoProfile",
		"-ExecutionPolicy", "Bypass", "-File", ps1]) + args, false)
	if p.is_empty():
		push_warning("Couldn't start %s (%s)." % [script, label])
		return
	p["label"] = label
	_helpers.append(p)


func _poll_helpers() -> void:
	for p in _helpers.duplicate():
		if OS.is_process_running(p.pid):
			continue
		# Only stdout: reading the already-closed stderr pipe prints a harmless engine error.
		var out: String = p.stdio.get_as_text()
		print("%s: done (exit %d) %s" % [p.label, OS.get_process_exit_code(p.pid), out.strip_edges()])
		_helpers.erase(p)
