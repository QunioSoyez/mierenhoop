class_name BaseButtons
extends RefCounted
## The Feed and Clean buttons on the farm's base (design §4, art/SPEC.md §5.2).
## Each lights up when the farm needs it (Farm.needs_feed() / needs_clean()),
## but a click works either way, like the menu items. A click is a press and
## a release on the same button; the farm window turns it into Farm.feed() or
## Farm.clean(). Positions are in art pixels (256x176) and must match
## tools/art/make_buttons.py; clicks come in window pixels at `px` per art pixel.

## One button's size, and where each sits on the frame.
const SIZE := Vector2i(32, 9)
const FEED := Rect2i(Vector2i(17, 156), SIZE)
const CLEAN := Rect2i(Vector2i(207, 156), SIZE)
## Rows in art/frame/buttons.png.
const ROW := {&"feed": 0, &"clean": 1}

## The button held down right now (&"" for none), drawn pressed.
var pressed: StringName = &""


## Which button (&"feed", &"clean" or &"") is under `pos` in window pixels.
static func hit(pos: Vector2, px: int) -> StringName:
	var art := pos / float(px)
	for name: StringName in [&"feed", &"clean"]:
		var r: Rect2i = rect(name)
		if art.x >= r.position.x and art.y >= r.position.y and art.x < r.end.x and art.y < r.end.y:
			return name
	return &""


static func rect(name: StringName) -> Rect2i:
	return FEED if name == &"feed" else CLEAN


## Frame on the sheet: off, lit, off pressed, lit pressed.
static func frame(is_lit: bool, is_pressed: bool) -> int:
	return (1 if is_lit else 0) + (2 if is_pressed else 0)


## True when `name`'s lamp should be on.
static func lit(farm: Farm, name: StringName) -> bool:
	return farm.needs_feed() if name == &"feed" else farm.needs_clean()


## Left button down at `pos`. True if it's on a button (so the window doesn't
## start a drag).
func press(pos: Vector2, px: int) -> bool:
	pressed = hit(pos, px)
	return pressed != &""


## Left button up at `pos`: the button clicked, or &"" if it was let go
## somewhere else (or nothing was pressed).
func release(pos: Vector2, px: int) -> StringName:
	var was := pressed
	pressed = &""
	if was != &"" and hit(pos, px) == was:
		return was
	return &""


## Lets go without a click (the button came up outside the window).
func cancel() -> void:
	pressed = &""
