class_name DebugPanel
extends Window
## Dev runs only (plan Task 1.4): a small window beside the farm with speed up
## to 100x, new farm by seed, add workers, the plan and job overlays, and a few
## live numbers. main.gd owns the farm; this panel only asks for changes.

signal speed_picked(speed: int)
signal new_farm_asked(seed_value: int)
signal workers_asked(count: int)

const SPEEDS: Array[int] = [1, 2, 5, 10, 25, 50, 100]
const REFRESH := 0.25  # seconds between info updates

var view: FarmView
var _info: Label
var _seed: LineEdit
var _speed_buttons := {}  # speed -> Button
var _t := 0.0
## Filled in by main.gd each frame.
var asked_speed := 1
var actual_speed := 0.0
var step_ms := 0.0
var seed_value := 0


func _init(v: FarmView) -> void:
	view = v
	title = "Mierenhoop debug"
	size = Vector2i(320, 0)
	wrap_controls = true  # grows to fit its contents
	close_requested.connect(hide)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 8)
	add_child(box)
	_info = Label.new()
	_info.add_theme_font_size_override("font_size", 13)
	box.add_child(_info)
	box.add_child(HSeparator.new())
	box.add_child(_label("Speed"))
	var row := HBoxContainer.new()
	var group := ButtonGroup.new()
	for s in SPEEDS:
		var b := Button.new()
		b.text = "%dx" % s
		b.toggle_mode = true
		b.button_group = group
		b.pressed.connect(func() -> void: speed_picked.emit(s))
		_speed_buttons[s] = b
		row.add_child(b)
	box.add_child(row)
	box.add_child(_label("New farm"))
	row = HBoxContainer.new()
	_seed = LineEdit.new()
	_seed.placeholder_text = "seed"
	_seed.custom_minimum_size.x = 110
	row.add_child(_seed)
	row.add_child(_button("This seed", func() -> void:
		if _seed.text.strip_edges().is_valid_int():
			new_farm_asked.emit(_seed.text.strip_edges().to_int())))
	row.add_child(_button("Random", func() -> void: new_farm_asked.emit(randi())))
	box.add_child(row)
	box.add_child(_label("Add workers"))
	row = HBoxContainer.new()
	row.add_child(_button("+1", func() -> void: workers_asked.emit(1)))
	row.add_child(_button("+10", func() -> void: workers_asked.emit(10)))
	box.add_child(row)
	box.add_child(HSeparator.new())
	box.add_child(_check("Show tunnel plan", func(on: bool) -> void: view.show_plan = on))
	box.add_child(_check("Show jobs", func(on: bool) -> void: view.show_jobs = on))


func show_speed(s: int) -> void:
	asked_speed = s
	if _speed_buttons.has(s):
		_speed_buttons[s].button_pressed = true


func show_seed(s: int) -> void:
	seed_value = s
	_seed.text = str(s)


func _process(delta: float) -> void:
	_t -= delta
	if _t > 0.0 or not visible or view.farm == null:
		return
	_t = REFRESH
	_info.text = _info_text(view.farm)


func _info_text(f: Farm) -> String:
	var secs := int(f.steps * Farm.STEP_SECONDS)
	var workers := 0
	var diggers := 0
	var carried := 0
	for a in f.ants:
		if a.kind == &"worker":
			workers += 1
		if a.job == &"dig" or a.job == &"refill":
			diggers += 1
		carried += a.carrying
	var open := f.soil.open_count()
	var target := f.open_target()
	var refill := "not started (open under %d%% of target)" % roundi(f.tuning.refill_at_share * 100)
	if f.refill_section >= 0:
		refill = "filling tunnel #%d" % f.refill_section
	elif f.refill_due() >= 0:
		refill = "next in %d min" % maxi(0, ceili((f.refill_due() - f.steps) / float(Farm.MINUTE_STEPS)))
	var lines := [
		"Seed %d" % seed_value,
		"Farm time %d:%02d:%02d" % [secs / 3600, secs / 60 % 60, secs % 60],
		"Speed %dx, running %.0fx" % [asked_speed, actual_speed],
		"%d fps, %.2f ms per step" % [Engine.get_frames_per_second(), step_ms],
		"Ants: queen + %d workers" % workers,
		"Open %d / target %d (%d%%)" % [open, target, roundi(100.0 * open / maxf(target, 1))],
		"Pellets %d (+%d loose, %d carried)" % [f.soil.pellet_count(), f.loose_cells, carried],
		"Digging %d / %d max" % [diggers, f.max_diggers()],
		"Refill: " + refill,
	]
	return "\n".join(lines)


func _label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	return l


func _button(text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(on_press)
	return b


func _check(text: String, on_toggle: Callable) -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	c.toggled.connect(on_toggle)
	return c
