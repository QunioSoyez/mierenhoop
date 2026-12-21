class_name PanelButtons
extends HeldButtons
## The control panel's buttons (design §6.1): four speeds, Feed, Clean and
## Auto-care. Positions are in art pixels from the panel's top-left and must
## match art/SPEC.md §9.

const RECTS := {
	&"speed_1": Rect2i(6, 114, 25, 11), &"speed_2": Rect2i(33, 114, 26, 11),
	&"speed_5": Rect2i(61, 114, 26, 11), &"speed_10": Rect2i(89, 114, 29, 11),
	&"feed": Rect2i(6, 127, 55, 11), &"clean": Rect2i(63, 127, 55, 11),
	&"auto_care": Rect2i(6, 140, 112, 11)}
## The speed each speed button picks.
const SPEED: Dictionary[StringName, int] = {
	&"speed_1": 1, &"speed_2": 2, &"speed_5": 5, &"speed_10": 10}


func _init() -> void:
	super(RECTS)


## Which button (a key of RECTS, or &"") is under `pos` in window pixels.
static func hit(pos: Vector2, px: int) -> StringName:
	return find(RECTS, pos, px)
