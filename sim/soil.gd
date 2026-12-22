class_name Soil
extends RefCounted
## The soil grid and the surface mounds (design §5.1). No drawing, no clock.
## Cells: (0,0) is the top-left soil cell, y grows downward. Each cell is soil or open.
## The glass edge (left column, right column, bottom row) can never be dug.
## Mounds: one pile height per column, sitting on top of the soil. Pellets roll
## off any slope steeper than 1 per column, and no column goes over max_mound.

## Emitted by dig() and fill() with only the cells that actually changed.
signal changed(cells: Array[Vector2i])

var width: int
var height: int
var max_mound: int

var _open := PackedByteArray()
var _open_count := 0
var _mounds := PackedInt32Array()
var _pellets := 0


func _init(w: int = 232, h: int = 96, mound_limit: int = 15) -> void:
	width = w
	height = h
	max_mound = mound_limit
	_open.resize(width * height)
	_open.fill(0)
	_mounds.resize(width)
	_mounds.fill(0)


func is_open(c: Vector2i) -> bool:
	return _in_grid(c) and _open[c.y * width + c.x] == 1


## Opens the given cells. Returns how many were actually opened.
func dig(cells: Array[Vector2i]) -> int:
	var done: Array[Vector2i] = []
	for c in cells:
		if _diggable(c) and _open[c.y * width + c.x] == 0:
			_open[c.y * width + c.x] = 1
			done.append(c)
	_open_count += done.size()
	if not done.is_empty():
		changed.emit(done)
	return done.size()


## Turns the given open cells back into soil. Returns how many were filled.
func fill(cells: Array[Vector2i]) -> int:
	var done: Array[Vector2i] = []
	for c in cells:
		if _in_grid(c) and _open[c.y * width + c.x] == 1:
			_open[c.y * width + c.x] = 0
			done.append(c)
	_open_count -= done.size()
	if not done.is_empty():
		changed.emit(done)
	return done.size()


func open_count() -> int:
	return _open_count


## Drops one pellet at column x. It rolls downhill until it rests.
func add_pellet(x: int) -> void:
	var col := clampi(x, 0, width - 1)
	if _mounds[col] >= max_mound:
		col = _nearest(col, func(i: int) -> bool: return _mounds[i] < max_mound)
		if col < 0:
			push_warning("Soil: every mound column is full; pellet dropped")
			return
	while true:
		var next := _lower_neighbor(col)
		if next < 0:
			break
		col = next
	_mounds[col] += 1
	_pellets += 1


## Takes one pellet from the top of the mound nearest to near_x.
## Returns false if there are no pellets anywhere.
func take_pellet(near_x: int) -> bool:
	var col := _nearest(clampi(near_x, 0, width - 1), func(i: int) -> bool: return _mounds[i] > 0)
	if col < 0:
		return false
	# Climb to the peak of this mound so it shrinks from the top.
	while true:
		var up := _higher_neighbor(col)
		if up < 0:
			break
		col = up
	_mounds[col] -= 1
	_pellets -= 1
	return true


func mound_height(x: int) -> int:
	if x < 0 or x >= width:
		return 0
	return _mounds[x]


func pellet_count() -> int:
	return _pellets


func _in_grid(c: Vector2i) -> bool:
	return c.x >= 0 and c.x < width and c.y >= 0 and c.y < height


func _diggable(c: Vector2i) -> bool:
	return c.x > 0 and c.x < width - 1 and c.y >= 0 and c.y < height - 1


## A neighbor at least 2 lower (slope steeper than 1), lowest first.
## Ties alternate sides by pellet count so mounds stay symmetric.
func _lower_neighbor(col: int) -> int:
	var best := -1
	var best_h := _mounds[col] - 1
	for n in _sides(col):
		if _mounds[n] < best_h:
			best = n
			best_h = _mounds[n]
	return best


func _higher_neighbor(col: int) -> int:
	var best := -1
	var best_h := _mounds[col]
	for n in _sides(col):
		if _mounds[n] > best_h:
			best = n
			best_h = _mounds[n]
	return best


func _sides(col: int) -> Array[int]:
	var out: Array[int] = []
	var order := [-1, 1] if _pellets % 2 == 0 else [1, -1]
	for d in order:
		var n: int = col + d
		if n >= 0 and n < width:
			out.append(n)
	return out


## Nearest column to col (col itself first) where ok(i) is true, or -1.
func _nearest(col: int, ok: Callable) -> int:
	for dist in width:
		for n in [col - dist, col + dist]:
			if n >= 0 and n < width and ok.call(n):
				return n
	return -1


# --- saving ----------------------------------------------------------------

func to_dict() -> Dictionary:
	return {width = width, height = height, open = Marshalls.raw_to_base64(_open), mounds = Array(_mounds)}


## A mound limit lowered since the save leaves room for the tallest one.
static func from_dict(d: Dictionary, mound_limit: int) -> Soil:
	var mounds := SaveData.to_ints(d.mounds)
	var s := Soil.new(int(d.width), int(d.height), maxi(mound_limit, mounds.max()))
	s._open = Marshalls.base64_to_raw(d.open)
	s._open_count = s._open.count(1)
	for x in mounds.size():
		s._mounds[x] = mounds[x]
		s._pellets += mounds[x]
	return s
