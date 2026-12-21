class_name DebugPanel
extends Window
## Dev runs only (plan Task 1.4, Phase 2 round 7): a small window beside the
## farm with speed up to 100x, new farm by seed, add workers, Feed and Clean
## (lit up when the farm needs them), add bodies, auto-care (presses Feed and
## Clean by the button rule; turn it off to neglect the farm), the plan and job
## overlays, and live numbers. main.gd owns the farm; this panel only asks for
## changes.

signal speed_picked(speed: int)
signal new_farm_asked(seed_value: int)
signal workers_asked(count: int)
signal feed_asked
signal clean_asked
signal bodies_asked(count: int)
signal auto_care_toggled(on: bool)

const SPEEDS: Array[int] = [1, 2, 5, 10, 25, 50, 100]
const REFRESH := 0.25  # seconds between info updates
const LIT := Color(1.0, 0.85, 0.3)  # a button the farm needs pressed

var view: FarmView
var _info: Label
var _seed: LineEdit
var _speed_buttons := {}  # speed -> Button
var _feed: Button
var _clean: Button
var auto_care_box: CheckBox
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
	box.add_child(_label("Care"))
	row = HBoxContainer.new()
	_feed = _button("Feed", func() -> void: feed_asked.emit())
	_clean = _button("Clean", func() -> void: clean_asked.emit())
	row.add_child(_feed)
	row.add_child(_clean)
	row.add_child(_button("+5 bodies", func() -> void: bodies_asked.emit(5)))
	box.add_child(row)
	auto_care_box = _check("Auto-care (off = neglect)", func(on: bool) -> void: auto_care_toggled.emit(on))
	box.add_child(auto_care_box)
	box.add_child(HSeparator.new())
	box.add_child(_check("Show tunnel plan", func(on: bool) -> void: view.show_plan = on))
	box.add_child(_check("Show jobs", func(on: bool) -> void: view.show_jobs = on))


func show_speed(s: int) -> void:
	asked_speed = s
	if _speed_buttons.has(s):
		_speed_buttons[s].button_pressed = true


## Matches the box to the shared choice, whoever changed it.
func show_auto_care(on: bool) -> void:
	auto_care_box.set_pressed_no_signal(on)


func show_seed(s: int) -> void:
	seed_value = s
	_seed.text = str(s)


func _process(delta: float) -> void:
	_t -= delta
	if _t > 0.0 or not visible or view.farm == null:
		return
	_t = REFRESH
	_info.text = _info_text(view.farm)
	_light(_feed, view.farm.needs_feed())
	_light(_clean, view.farm.needs_clean())


func _light(b: Button, on: bool) -> void:
	b.modulate = LIT if on else Color.WHITE


func _info_text(f: Farm) -> String:
	var secs := int(f.steps * Farm.STEP_SECONDS)
	var diggers := 0
	var carried := 0
	var crumbs := 0
	var jobs := {}
	for a in f.ants:
		if a.job == &"dig" or a.job == &"refill":
			diggers += 1
		carried += a.carrying
		if a.load == &"crumb":
			crumbs += 1
		if a.kind != &"queen":
			jobs[a.job] = jobs.get(a.job, 0) + 1
	var eggs := 0
	for y in f.colony.young:
		if y.stage == &"egg":
			eggs += 1
	var piled := 0
	for p in f.colony.piles:
		piled += p.crumbs
	var job_list: Array[String] = []
	for j in jobs:
		job_list.append("%s %d" % [j, jobs[j]])
	job_list.sort()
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
		"Colony %d / %d: queen, %d workers, %d drones, %d eggs, %d larvae" % [
				f.colony_size(), f.tuning.max_colony, f.worker_count(), f.drone_count(),
				eggs, f.colony.young.size() - eggs],
		"Food: %d on %d piles, %d stored, %d carried" % [piled, f.colony.piles.size(),
				f.colony.food() - piled, crumbs],
		"Bodies %d (Clean at %d, dirty at %d), scraps %d" % [f.body_count(), f.tuning.clean_at,
				f.tuning.dirty_at, f.colony.scraps.size()],
		"Trouble: " + _trouble_text(f),
		"Jobs: " + ", ".join(job_list),
		"Open %d / target %d (%d%%)" % [open, target, roundi(100.0 * open / maxf(target, 1))],
		"Pellets %d (+%d loose, %d carried)" % [f.soil.pellet_count(), f.loose_cells, carried],
		"Digging %d / %d max" % [diggers, f.max_diggers()],
		"Refill: " + refill,
	]
	return "\n".join(lines)


## Dirty and/or hungry, or fine; while there's no food, minutes until hungry.
func _trouble_text(f: Farm) -> String:
	var words: Array[String] = []
	if f.dirty():
		words.append("DIRTY")
	if f.hungry():
		words.append("HUNGRY")
	elif f.no_food_since() >= 0:
		var left := f.tuning.hungry_hours * 60.0 - (f.steps - f.no_food_since()) / float(Farm.MINUTE_STEPS)
		words.append("no food, hungry in %d min" % ceili(maxf(left, 0.0)))
	return ", ".join(words) if not words.is_empty() else "none"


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
