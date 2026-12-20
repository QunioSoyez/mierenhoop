class_name FarmView
extends Node2D
## Draws a Farm (design §4) in art pixels: 256x176, shown at exactly 2x, 3x or
## 4x by scaling this node. The frame and scenery are gray art tinted with the
## frame color (art/SPEC.md §3, §5): child sprites, the sky and scenery behind
## what this node draws, the frame in front. Placeholder ants, food, young,
## bodies until the rest of Phase 3: simple pixels at true size. Soil, tunnel
## walls, mounds and food follow art/SPEC.md §6; small items are sprites from
## art/items/items.png.
## Soil is an image that only updates the cells Soil.changed reports; mounds
## are a second image that only updates columns whose height changed. Ants are
## blended from prev_pos to pos by the farm's step fraction, so they move
## smoothly between the 0.1 s steps. Positions aren't rounded to art pixels:
## the screen-pixel snap in project.godot keeps edges sharp and lets ants move
## in screen pixels at 3x and 4x.

const ART := Vector2i(256, 176)
const NOTCH := 12  # see-through corners: this wide...
const NOTCH_H := 10  # ...and this high
## Inside of the frame: top bar 10, sides 12, base 22.
const GLASS := Rect2i(12, 10, 232, 144)
## Top-left of soil cell (0, 0). Sky and scenery are the 48 rows above it.
const SOIL_AT := Vector2i(12, 58)

const FRAME_ART := preload("res://art/frame/frame.png")
const SCENERY_ART := preload("res://art/frame/scenery.png")
const SKY := Color("bfe3f2")
const ITEMS_ART := preload("res://art/items/items.png")
## Frames in items.png (4x4 each), and each item's drawn size: it's drawn with
## its bottom row on the cell it lies in, centred on it (SPEC §6).
const ITEM_FRAME := 4
const ITEM := {&"pellet": [0, Vector2i(2, 2)], &"crumb": [1, Vector2i(1, 1)],
		&"scrap": [2, Vector2i(1, 1)], &"egg": [3, Vector2i(2, 1)],
		&"larva": [4, Vector2i(3, 2)], &"larva_fed": [5, Vector2i(3, 2)]}
const SOIL := [Color("d9b77c"), Color("d4b075"), Color("dfbf86"), Color("cfaa6e")]
const SPECK := Color("b08a55")
const OPEN := [Color("6b4a2b"), Color("664628")]
const WALL := Color("57391f")  # tunnel cells next to soil
## Per 100 sand cells: dark specks anywhere, and crumbly ones beside a tunnel.
const SPECKS := 4
const RAGGED := 45
const MOUND := [Color("c9a066"), Color("c39a60")]
const MOUND_TOP := Color("cea76d")  # top grain of each column
const SIDES: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]
const WORKER := Color("7a3018")
const QUEEN := Color("4a1c0e")
const DRONE := Color("3a1a10")
const WING := Color("d8d8d8")
const PELLET := Color("cea76d")
const CRUMB := Color("f0d060")
const CRUMB_SH := Color("c8a040")
const SCRAP := Color("5c5a2a")
const EGG := Color("ffffff")
const LARVA := Color("f2e6c4")
const BODY := Color("8c8c8c")
const WASTE := Color(0.25, 0.2, 0.1, 0.25)  # strip over the waste corner
const TROUBLE_SKY := Color("a7b0b4")
const TROUBLE_TINT := 0.5
# Debug overlays.
const PLAN_KIND := {&"tunnel": Color(0.2, 0.45, 1.0, 0.5), &"queen": Color(0.7, 0.3, 1.0, 0.5),
		&"food": Color(0.2, 0.8, 0.3, 0.5), &"brood": Color(1.0, 0.45, 0.7, 0.5)}
const PLAN_RETIRED := Color(0.35, 0.35, 0.35, 0.35)
const PLAN_REFILL := Color(1.0, 0.1, 0.1, 0.6)
const JOB_DIG := Color("ff8c1a")
const JOB_REFILL := Color("e01ee0")
const PLAN_EVERY := 15  # frames between plan overlay rebuilds

## Debug: undug plan cells by kind, retired tunnels gray, the refill red.
var show_plan := false
## Debug: diggers orange, the refiller magenta, each with a line to its bite.
var show_jobs := false

var farm: Farm
## Frame and scenery color: a ramp name in art/ramps.json (Phase 4 menu).
var frame_color: StringName = &"green"
var _sky: ColorRect
var _scenery: Sprite2D
var _frame: Sprite2D
var _frame_mat: ShaderMaterial
var _soil_img: Image
var _soil_tex: ImageTexture
var _soil_dirty := false
var _mound_img: Image
var _mound_tex: ImageTexture
var _heights := PackedInt32Array()
var _facing := {}  # Ant -> Vector2i, kept while the ant stands still
var _plan_img: Image
var _plan_tex: ImageTexture
var _plan_frames := 0
## Food chamber id -> its floor cells, crumbs fill them in this order.
var _floors := {}


func _ready() -> void:
	_frame_mat = Shades.material(Shades.ramp(&"frame", frame_color))
	# Sky and scenery draw before this node (show_behind_parent), in this order.
	_sky = ColorRect.new()
	_sky.position = Vector2(GLASS.position)
	_sky.size = Vector2(GLASS.size)
	_sky.color = SKY
	_sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sky.show_behind_parent = true
	add_child(_sky)
	_scenery = _art_sprite(SCENERY_ART, Vector2(GLASS.position))
	_scenery.show_behind_parent = true
	_frame = _art_sprite(FRAME_ART, Vector2.ZERO)


## Picks the frame and scenery color by its ramp name.
func set_frame_color(name: StringName) -> void:
	frame_color = name
	if _frame_mat != null:
		Shades.set_ramp(_frame_mat, Shades.ramp(&"frame", name))


func _art_sprite(tex: Texture2D, at: Vector2) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = tex
	s.centered = false
	s.position = at
	s.material = _frame_mat
	add_child(s)
	return s


## Shows `f`. Call again for a new farm.
func show_farm(f: Farm) -> void:
	if farm != null and farm.soil.changed.is_connected(_on_soil_changed):
		farm.soil.changed.disconnect(_on_soil_changed)
	farm = f
	_facing.clear()
	_floors.clear()
	var s := farm.soil
	_soil_img = Image.create_empty(s.width, s.height, false, Image.FORMAT_RGBA8)
	for y in s.height:
		for x in s.width:
			_paint_cell(Vector2i(x, y))
	_soil_tex = ImageTexture.create_from_image(_soil_img)
	s.changed.connect(_on_soil_changed)
	_mound_img = Image.create_empty(s.width, s.max_mound, false, Image.FORMAT_RGBA8)
	_heights.resize(s.width)
	_heights.fill(0)
	_mound_tex = ImageTexture.create_from_image(_mound_img)
	_update_mounds()
	_plan_img = Image.create_empty(s.width, s.height, false, Image.FORMAT_RGBA8)
	_plan_tex = ImageTexture.create_from_image(_plan_img)
	_plan_frames = 0


func _process(_delta: float) -> void:
	if farm == null:
		return
	if _soil_dirty:
		_soil_tex.update(_soil_img)
		_soil_dirty = false
	_update_mounds()
	_sky.color = SKY.lerp(TROUBLE_SKY, TROUBLE_TINT) if farm.in_trouble() else SKY
	if show_plan:
		_plan_frames -= 1
		if _plan_frames <= 0:
			_plan_frames = PLAN_EVERY
			_update_plan()
	queue_redraw()


func _on_soil_changed(cells: Array[Vector2i]) -> void:
	# A cell's look depends on its neighbours (walls), so repaint those too.
	var todo := {}
	for c in cells:
		todo[c] = true
		for d in SIDES:
			todo[c + d] = true
	var w := farm.soil.width
	var h := farm.soil.height
	for c: Vector2i in todo:
		if c.x >= 0 and c.y >= 0 and c.x < w and c.y < h:
			_paint_cell(c)
	_soil_dirty = true


## SPEC §6, by a fixed pattern per cell so the grain never flickers: sand with
## a few dark specks; tunnel cells next to soil in the darker wall color; some
## sand cells beside a tunnel crumbly (the speck color), so walls look ragged.
## Only the look: the sim's cells don't change.
func _paint_cell(c: Vector2i) -> void:
	var h := _grain(c.x, c.y)
	var col: Color
	if farm.soil.is_open(c):
		col = WALL if _touches(c, false) else OPEN[h % OPEN.size()]
	elif _touches(c, true) and (h >> 3) % 100 < RAGGED:
		col = SPECK
	elif h % 100 < SPECKS:
		col = SPECK
	else:
		col = SOIL[(h >> 7) % SOIL.size()]
	_soil_img.set_pixelv(c, col)


## True if a side neighbour of c inside the grid is open (want_open) or soil.
func _touches(c: Vector2i, want_open: bool) -> bool:
	var s := farm.soil
	for d in SIDES:
		var n := c + d
		if n.x < 0 or n.y < 0 or n.x >= s.width or n.y >= s.height:
			continue
		if s.is_open(n) == want_open:
			return true
	return false


func _grain(x: int, y: int) -> int:
	var h := (x * 73856093) ^ (y * 19349663)
	h = (h ^ (h >> 13)) * 1274126177
	return absi(h ^ (h >> 16))


func _update_mounds() -> void:
	var s := farm.soil
	var top := s.max_mound
	var changed := false
	for x in s.width:
		var h := s.mound_height(x)
		if h == _heights[x]:
			continue
		_heights[x] = h
		changed = true
		for k in top:  # k = rows above the soil line, 0 = lowest
			var col := Color(0, 0, 0, 0)
			if k == h - 1:
				col = MOUND_TOP
			elif k < h:
				col = MOUND[_grain(x, k + 1000) % MOUND.size()]
			_mound_img.set_pixel(x, top - 1 - k, col)
	if changed:
		_mound_tex.update(_mound_img)


func _draw() -> void:
	if farm == null:
		return
	draw_texture(_soil_tex, Vector2(SOIL_AT))
	draw_texture(_mound_tex, Vector2(SOIL_AT.x, SOIL_AT.y - farm.soil.max_mound))
	_draw_waste_corner()
	if show_plan:
		draw_texture(_plan_tex, Vector2(SOIL_AT))
	_draw_food()
	_draw_items()
	_draw_young()
	var f := farm.step_fraction()
	if show_jobs:
		for a in farm.ants:
			_draw_job_line(a, f)
	for a in farm.ants:
		_draw_ant(a, f)


## Soil cells the plan still wants dug, by kind; a retired tunnel's cells gray;
## the tunnel being refilled red (all its cells).
func _update_plan() -> void:
	_plan_img.fill(Color(0, 0, 0, 0))
	var t := farm.tunnels
	for id in t.section_ids():
		var col: Color = PLAN_KIND.get(t.kind_of(id), PLAN_KIND[&"tunnel"])
		var all := false
		if t.is_retired(id):
			col = PLAN_RETIRED
		elif id == farm.refill_section:
			col = PLAN_REFILL
			all = true
		for c in t.cells_of(id):
			if all or not farm.soil.is_open(c):
				_plan_img.set_pixelv(c, col)
	_plan_tex.update(_plan_img)


func _draw_job_line(a: Ant, f: float) -> void:
	if a.bite.is_empty() or (a.job != &"dig" and a.job != &"refill"):
		return
	var from := Vector2(SOIL_AT) + a.prev_pos.lerp(a.pos, f)
	var to := Vector2(SOIL_AT) + Vector2(a.bite[0]) + Vector2(0.5, 0.5)
	var col := JOB_DIG if a.job == &"dig" else JOB_REFILL
	col.a = 0.7
	draw_line(from, to, col)


# --- food, young, bodies -----------------------------------------------------

## A faint strip just above the soil line over the waste corner.
func _draw_waste_corner() -> void:
	var from := farm.waste_from()
	var w := farm.soil.width - 1 - from
	draw_rect(Rect2(SOIL_AT.x + from, SOIL_AT.y - 3, w, 3), WASTE)


## Piles as heaps on the soil line; stored crumbs scattered on each food
## chamber's floor.
func _draw_food() -> void:
	for p in farm.colony.piles:
		_draw_heap(p.x, p.crumbs)
	for id in farm.colony.stores:
		var n: int = farm.colony.stores[id].crumbs
		if n <= 0 or farm.tunnels.remaining(id) > 0:
			continue
		var floor_cells := _floor_of(id)
		for i in mini(n, floor_cells.size()):
			var fc: Vector2i = floor_cells[i]
			_pixel(Vector2(SOIL_AT) + Vector2(fc), CRUMB_SH if _grain(fc.x, fc.y) % 3 == 0 else CRUMB)


## A heap of `n` crumb pixels centred on column x: rows 11, 9, 7... wide,
## filled from the bottom, so it shrinks from the top. The right end of each
## row and a few crumbs on the bottom row are in shadow.
func _draw_heap(x: int, n: int) -> void:
	var left := n
	var row := 0
	while left > 0 and row < 6:
		var half := 5 - row
		for dx in range(-half, half + 1):
			if left <= 0:
				break
			var shade := dx == half or (row == 0 and _grain(dx, 7) % 3 == 0)
			_pixel(Vector2(SOIL_AT.x + x + dx, SOIL_AT.y - 1 - row), CRUMB_SH if shade else CRUMB)
			left -= 1
		row += 1


## Floor cells of a dug chamber: the lowest open cells of each column first,
## then the row above, mixed by a fixed hash so crumbs look scattered. Kept,
## since a dug chamber doesn't change.
func _floor_of(id: int) -> Array[Vector2i]:
	if _floors.has(id):
		return _floors[id]
	var by_col := {}
	for c in farm.tunnels.cells_of(id):
		if farm.soil.is_open(c):
			by_col[c.x] = maxi(by_col.get(c.x, -1), c.y)
	var cells: Array[Vector2i] = []
	for layer in 3:
		var row: Array[Vector2i] = []
		for x in by_col:
			var c := Vector2i(x, by_col[x] - layer)
			if farm.soil.is_open(c):
				row.append(c)
		row.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return _grain(a.x, a.y) < _grain(b.x, b.y))
		cells.append_array(row)
	_floors[id] = cells
	return cells


## Scraps and bodies lying around or in the waste corner.
func _draw_items() -> void:
	for list in [farm.colony.scraps, farm.colony.bodies, farm.colony.waste]:
		for it: Colony.Item in list:
			var at := _lying_at(it.pos)
			if it.kind == &"scrap":
				_item(&"scrap", at)
			else:
				var t := farm.tuning
				var l := t.drone_width if it.of == &"drone" else t.worker_width
				var h := t.drone_height if it.of == &"drone" else t.worker_height
				# Flat on its side: a little lower than a standing ant.
				draw_rect(Rect2(at.x - l / 2.0, at.y - h + 2, l, h - 1), BODY)


## Eggs and larvae lying where they were put (carried ones are drawn with
## their nurse).
func _draw_young() -> void:
	for y: Colony.Young in farm.colony.young:
		if y.carried:
			continue
		var at := _lying_at(y.pos)
		if y.stage == &"egg":
			_item(&"egg", at)
		else:
			_item(&"larva_fed" if y.fed else &"larva", at)


## Top-left art pixel for something lying at cell-centre position p: on the
## soil line for the surface row, else in its cell.
func _lying_at(p: Vector2) -> Vector2:
	if p.y < 0.0:
		return Vector2(SOIL_AT.x + floorf(p.x), SOIL_AT.y - 1)
	return Vector2(SOIL_AT) + p.floor()


## Draws a small item from items.png with its bottom row on the art pixel
## `at`, centred on it.
func _item(kind: StringName, at: Vector2) -> void:
	var frame: int = ITEM[kind][0]
	var size: Vector2i = ITEM[kind][1]
	var src := Rect2(frame * ITEM_FRAME, 0, size.x, size.y)
	var dst := Rect2(at - Vector2(floorf(size.x / 2.0), size.y - 1), Vector2(size))
	draw_texture_rect_region(ITEMS_ART, dst, src)


func _pixel(at: Vector2, c: Color) -> void:
	draw_rect(Rect2(at, Vector2.ONE), c)


# --- ants ------------------------------------------------------------------

## Placeholder ant: abdomen, thorax and head blocks at true size, facing one of
## four directions. On the surface it stands on the soil line.
func _draw_ant(a: Ant, f: float) -> void:
	var p := a.prev_pos.lerp(a.pos, f)
	var face: Vector2i = _facing.get(a, Vector2i.RIGHT)
	var d := a.pos - a.prev_pos
	if d.length_squared() > 1e-6:
		if absf(d.x) >= absf(d.y):
			face = Vector2i(1 if d.x > 0.0 else -1, 0)
		else:
			face = Vector2i(0, 1 if d.y > 0.0 else -1)
		_facing[a] = face
	var t := farm.tuning
	var length := t.worker_width
	var thick := t.worker_height
	if a.kind == &"queen":
		length = t.queen_width
		thick = t.queen_height
	elif a.kind == &"drone":
		length = t.drone_width
		thick = t.drone_height
	var flat := face.y == 0
	var box := Vector2(length, thick) if flat else Vector2(thick, length)
	var centre := Vector2(SOIL_AT) + p
	if p.y < 0.0:  # surface: feet on the soil line; in the air (drones) above it
		centre.y = minf(SOIL_AT.y - box.y / 2.0, SOIL_AT.y + p.y)
	var at := centre - box / 2.0
	var col := WORKER
	if a.kind == &"queen":
		col = QUEEN
	elif a.kind == &"drone":
		col = DRONE
	if show_jobs and a.job == &"dig":
		col = JOB_DIG
	elif show_jobs and a.job == &"refill":
		col = JOB_REFILL
	# Along the body from the back: abdomen half, thorax a quarter, head the rest.
	var abd := ceili(length * 0.5)
	var tho := maxi(1, int(length * 0.25))
	var head := length - abd - tho
	var parts := [[0, abd, thick], [abd, tho, maxi(1, thick - 2)], [abd + tho, head, maxi(1, thick - 1)]]
	var forward := face.x > 0 or face.y > 0
	for part in parts:
		var along: float = part[0] if forward else length - part[0] - part[1]
		var across: float = floorf((thick - part[2]) / 2.0)
		_body_rect(at, flat, along, part[1], across, part[2], col)
	if a.kind == &"drone":  # two wing pixels on the thorax's back
		var wing_at: float = abd - 1 if forward else length - abd - 1
		_body_rect(at, flat, wing_at, 2, -1, 1, WING)
	# Whatever it carries, held just in front of the head.
	var held := _held(a)
	if held.is_empty():
		return
	var hl: int = held[0]
	var hw: int = held[1]
	var tip: float = length if forward else -hl
	_body_rect(at, flat, tip, hl, floorf((thick - hw) / 2.0), hw, held[2])


## [length, width, colour] of what `a` carries, or [] for nothing.
func _held(a: Ant) -> Array:
	if a.carrying > 0:
		return [2, 2, PELLET]
	match a.load:
		&"crumb":
			return [1, 1, CRUMB]
		&"scrap":
			return [1, 1, SCRAP]
		&"egg":
			return [1, 1, EGG]
		&"larva":
			return [2, 1, LARVA]
		&"body":
			return [4, 2, BODY]
	return []


## A rect given along/across the body, turned to the ant's axis.
func _body_rect(at: Vector2, flat: bool, along: float, l: float, across: float, w: float, c: Color) -> void:
	if flat:
		draw_rect(Rect2(at + Vector2(along, across), Vector2(l, w)), c)
	else:
		draw_rect(Rect2(at + Vector2(across, along), Vector2(w, l)), c)
