class_name FarmActions
extends RefCounted
## What the user can choose or ask for (design §6), in one place, so the
## right-click menu, the tray menu, the base buttons, the debug panel and the
## control panel (§6.1) all do the same thing. main.gd listens and does the
## work. Nothing here touches a window or a file; main.gd has SettingsFile
## remember the choices.

## A choice changed: &"speed", &"px", &"frame_color", &"ant_color", &"on_top",
## &"shown", &"auto_care", &"panel_open" or &"autostart".
signal changed(what: StringName)
## Do something once: &"feed", &"clean", &"custom_color" (opens HexBox),
## &"new_farm" (asks first) or &"quit".
signal asked(what: StringName)

const SPEEDS: Array[int] = [1, 2, 5, 10]
const SIZES: Array[int] = [2, 3, 4]  # window pixels per art pixel
const FRAME_COLORS: Array[StringName] = [
	&"green", &"red", &"blue", &"yellow", &"purple", &"black", &"white"]
const ANT_COLORS: Array[StringName] = [
	&"reddish_brown", &"black", &"red", &"gold", &"blue", &"purple"]

var speed := 1
var px := 4
var frame_color: StringName = &"green"  # one of FRAME_COLORS, or &"#rrggbb"
var ant_color: StringName = &"reddish_brown"  # the whole colony
var on_top := true
var shown := true
## The farm presses Feed and Clean itself whenever they light up.
var auto_care := false
var panel_open := false
## Start with Windows. Windows keeps this one, not settings.cfg.
var autostart := false
## What works here: main.gd says so, and the menu grays out the rest.
var can_autostart := false
var can_switch_on_top := true


## Any speed from 1 up: the debug panel goes past the menu's 10x.
func set_speed(s: int) -> void:
	if s >= 1:
		_choose(&"speed", s)


func set_px(p: int) -> void:
	if p in SIZES:
		_choose(&"px", p)


func set_frame_color(color: StringName) -> void:
	if is_frame_color(color):
		_choose(&"frame_color", color)


static func is_frame_color(color: StringName) -> bool:
	return color in FRAME_COLORS or (is_custom(color) and hex_color(color) == color)


static func is_custom(color: StringName) -> bool:
	return String(color).begins_with("#")


## What the user typed as &"#rrggbb" in small letters, or &"" if it isn't six
## hex digits, with or without a #.
static func hex_color(text: String) -> StringName:
	var digits := text.strip_edges().trim_prefix("#").to_lower()
	if digits.length() != 6:
		return &""
	for c in digits:
		if not c in "0123456789abcdef":
			return &""
	return StringName("#" + digits)


func set_ant_color(color: StringName) -> void:
	if color in ANT_COLORS:
		_choose(&"ant_color", color)


func set_on_top(on: bool) -> void:
	_choose(&"on_top", on)


func set_shown(on: bool) -> void:
	_choose(&"shown", on)


func set_auto_care(on: bool) -> void:
	_choose(&"auto_care", on)


func set_panel_open(on: bool) -> void:
	_choose(&"panel_open", on)


func set_autostart(on: bool) -> void:
	_choose(&"autostart", on)


func ask(what: StringName) -> void:
	asked.emit(what)


## Picking what's already chosen does nothing.
func _choose(what: StringName, value: Variant) -> void:
	if get(what) == value:
		return
	set(what, value)
	changed.emit(what)
