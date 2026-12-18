class_name FarmView
extends Node2D
## Draws a Farm (design §4) in art pixels: 256x176, shown at exactly 2x, 3x or
## 4x by scaling this node. Placeholder frame and ants until Phase 3.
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

const FRAME := Color("2f8f4e")
const FRAME_DARK := Color("1f6336")
const FRAME_LIGHT := Color("5fbf7c")
const SKY := Color("bfe3f2")
const SOIL := [Color("d9b77c"), Color("d4b075"), Color("dfbf86"), Color("cfaa6e")]
const OPEN := [Color("6b4a2b"), Color("664628")]
const MOUND := [Color("c9a066"), Color("c39a60"), Color("cea76d")]
const WORKER := Color("7a3018")
const QUEEN := Color("4a1c0e")
const PELLET := Color("e6c690")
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


## Shows `f`. Call again for a new farm.
func show_farm(f: Farm) -> void:
	if farm != null and farm.soil.changed.is_connected(_on_soil_changed):
		farm.soil.changed.disconnect(_on_soil_changed)
	farm = f
	_facing.clear()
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
	if show_plan:
		_plan_frames -= 1
		if _plan_frames <= 0:
			_plan_frames = PLAN_EVERY
			_update_plan()
	queue_redraw()


func _on_soil_changed(cells: Array[Vector2i]) -> void:
	for c in cells:
		_paint_cell(c)
	_soil_dirty = true


## A fixed shade per cell, so the grain doesn't flicker when cells change.
func _paint_cell(c: Vector2i) -> void:
	var pal: Array = OPEN if farm.soil.is_open(c) else SOIL
	_soil_img.set_pixelv(c, pal[_grain(c.x, c.y) % pal.size()])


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
			if k < h:
				col = MOUND[_grain(x, k + 1000) % MOUND.size()]
			_mound_img.set_pixel(x, top - 1 - k, col)
	if changed:
		_mound_tex.update(_mound_img)


func _draw() -> void:
	if farm == null:
		return
	_draw_frame()
	draw_rect(Rect2(GLASS), SKY)
	draw_texture(_soil_tex, Vector2(SOIL_AT))
	draw_texture(_mound_tex, Vector2(SOIL_AT.x, SOIL_AT.y - farm.soil.max_mound))
	if show_plan:
		draw_texture(_plan_tex, Vector2(SOIL_AT))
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


func _draw_frame() -> void:
	# Full width in the middle, narrower at the top and bottom (the notches).
	draw_rect(Rect2(NOTCH, 0, ART.x - NOTCH * 2, ART.y), FRAME)
	draw_rect(Rect2(0, NOTCH_H, ART.x, ART.y - NOTCH_H * 2), FRAME)
	draw_rect(Rect2(NOTCH, 0, ART.x - NOTCH * 2, 1), FRAME_LIGHT)
	draw_rect(Rect2(0, NOTCH_H, 1, ART.y - NOTCH_H * 2), FRAME_LIGHT)
	draw_rect(Rect2(NOTCH, ART.y - 1, ART.x - NOTCH * 2, 1), FRAME_DARK)
	draw_rect(Rect2(ART.x - 1, NOTCH_H, 1, ART.y - NOTCH_H * 2), FRAME_DARK)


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
	var length := t.queen_width if a.kind == &"queen" else t.worker_width
	var thick := t.queen_height if a.kind == &"queen" else t.worker_height
	var flat := face.y == 0
	var box := Vector2(length, thick) if flat else Vector2(thick, length)
	var centre := Vector2(SOIL_AT) + p
	if p.y < 0.0:  # surface: feet on the soil line
		centre.y = SOIL_AT.y - box.y / 2.0
	var at := centre - box / 2.0
	var col := QUEEN if a.kind == &"queen" else WORKER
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
	if a.carrying > 0:  # a pellet held just in front of the head
		var tip: float = length if forward else -2.0
		_body_rect(at, flat, tip, 2, floorf((thick - 2) / 2.0), 2, PELLET)


## A rect given along/across the body, turned to the ant's axis.
func _body_rect(at: Vector2, flat: bool, along: float, l: float, across: float, w: float, c: Color) -> void:
	if flat:
		draw_rect(Rect2(at + Vector2(along, across), Vector2(l, w)), c)
	else:
		draw_rect(Rect2(at + Vector2(across, along), Vector2(w, l)), c)
