class_name BaseButtons
extends HeldButtons
## The Feed, INFO and Clean buttons on the farm's base (design §4 and §6.1,
## art/SPEC.md §5.2). Feed and Clean light up when the farm needs them
## (Farm.needs_feed() / needs_clean()), but a click works either way, like the
## menu items. INFO opens and closes the control panel. Positions are in art
## pixels (256x176) and must match tools/art/make_buttons.py.

## Where each sits on the frame.
const FEED := Rect2i(17, 156, 32, 9)
const INFO := Rect2i(169, 156, 26, 9)
const CLEAN := Rect2i(207, 156, 32, 9)
const RECTS := {&"feed": FEED, &"info": INFO, &"clean": CLEAN}


func _init() -> void:
	super(RECTS)


## Which button (&"feed", &"info", &"clean" or &"") is under `pos` in window
## pixels.
static func hit(pos: Vector2, px: int) -> StringName:
	return find(RECTS, pos, px)


## Feed's or Clean's frame on its row: off, lit, off pressed, lit pressed.
static func frame(is_lit: bool, is_pressed: bool) -> int:
	return (1 if is_lit else 0) + (2 if is_pressed else 0)


## True when `name`'s lamp should be on (INFO has none).
static func lit(farm: Farm, name: StringName) -> bool:
	match name:
		&"feed":
			return farm.needs_feed()
		&"clean":
			return farm.needs_clean()
	return false
