class_name WindowPlace
extends RefCounted
## Where a window goes so all of it is on a screen (design §7). Just numbers,
## in screen pixels.


## Top-left corner for a window of `size` with the same middle as `on`, moved
## as little as needed to be fully inside `area` (a screen's usable part). If
## it's bigger than `area`, its top-left corner is what shows.
static func over(on: Rect2i, size: Vector2i, area: Rect2i) -> Vector2i:
	var at := on.position + (on.size - size) / 2
	if not area.has_area():
		return at
	return at.clamp(area.position, (area.end - size).max(area.position))
