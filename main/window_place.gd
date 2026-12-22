class_name WindowPlace
extends RefCounted
## Where a window goes so all of it is on a screen (design §7), in screen
## pixels.


## The usable part of the screen most of `window` is on (works for a hidden one).
static func screen_under(window: Rect2i) -> Rect2i:
	return DisplayServer.screen_get_usable_rect(DisplayServer.get_screen_from_rect(Rect2(window)))


## Top-left corner for a window of `size` with the same middle as `on`, moved
## as little as needed to be fully inside `area` (a screen's usable part). If
## it's bigger than `area`, its top-left corner is what shows.
static func over(on: Rect2i, size: Vector2i, area: Rect2i) -> Vector2i:
	var at := on.position + (on.size - size) / 2
	if not area.has_area():
		return at
	return at.clamp(area.position, (area.end - size).max(area.position))


## Top-left corner for a window of `size` last seen at `at`: fully on the one of
## `screens` (usable parts) most of it is on, or in the middle of `primary` if
## it's on none, because that monitor is gone.
static func restored(at: Vector2i, size: Vector2i, screens: Array[Rect2i], primary: Rect2i) -> Vector2i:
	var window := Rect2i(at, size)
	var most := 0
	var on := Rect2i()
	for screen in screens:
		var part := screen.intersection(window).get_area()
		if part > most:
			most = part
			on = screen
	if most == 0:
		return over(primary, size, primary)
	return over(window, size, on)


## Which side of `farm` a panel `width` wide opens on: 1 = right, if it fits in
## `area` there; else -1 = left; the roomier side if neither fits.
static func beside(farm: Rect2i, width: int, area: Rect2i) -> int:
	var right := area.end.x - farm.end.x
	var left := farm.position.x - area.position.x
	return 1 if right >= width or (left < width and right >= left) else -1


## Top-left corner for `farm` so the panel fits beside it on that side: where
## it is if there's room, else moved over just enough. Unchanged if the two
## together are wider than `area`.
static func make_room(farm: Rect2i, width: int, area: Rect2i) -> Vector2i:
	var at := farm.position
	if farm.size.x + width > area.size.x:
		return at
	if beside(farm, width, area) == 1:
		at.x = mini(at.x, area.end.x - width - farm.size.x)
	else:
		at.x = maxi(at.x, area.position.x + width)
	return at
