class_name FarmView
extends Node2D
## Draws a Farm (design §4) in art pixels: 256x176, shown at exactly 2x, 3x or
## 4x by scaling this node. The frame and scenery are gray art tinted with the
## frame color (art/SPEC.md §3, §5): child sprites, the sky and scenery behind
## what this node draws, the frame in front. Ants and bodies are gray sprites
## from art/ants/ (SPEC §4) drawn on a child layer tinted with the ant color,
## between this node and the frame. Soil, tunnel walls, mounds and food follow
## art/SPEC.md §6; small items are sprites from art/items/items.png.
## The base's buttons (BaseButtons) are sprites on top of the frame: Feed and
## Clean from art/frame/buttons.png, lit when the farm needs them, and INFO from
## art/frame/info_button.png, pressed in while the control panel is open.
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
const BUTTONS_ART := preload("res://art/frame/buttons.png")  # rows: Feed, Clean
const INFO_ART := preload("res://art/frame/info_button.png")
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
## Ant sprite sheets (SPEC §4.5): [side, diag] per kind, and their layout.
const ANT_ART := {
	&"worker": [preload("res://art/ants/worker_side.png"), preload("res://art/ants/worker_diag.png")],
	&"queen": [preload("res://art/ants/queen_side.png"), preload("res://art/ants/queen_diag.png")],
	&"drone": [preload("res://art/ants/drone_side.png"), preload("res://art/ants/drone_diag.png")],
}
const ANT_META_PATH := "res://art/ants/ants.json"
## The 8 facings (index: 0 right, then counter-clockwise on screen: up-right,
## up, up-left, left, down-left, down, down-right) and how each is drawn from
## the two views (SPEC §4.2): [diag view, turn in radians, mirrored].
## Mirroring is applied after the turn, so "diag turned right, mirrored" is a
## turn left of the mirrored sheet.
const FACINGS := [
	[false, 0.0, false], [true, 0.0, false], [false, -PI / 2, false], [true, 0.0, true],
	[false, 0.0, true], [true, -PI / 2, true], [false, PI / 2, false], [true, PI / 2, false],
]
## Stages that show each animation while standing (SPEC §4.4).
const DIG_STAGES := [&"biting", &"filling"]
const WORK_STAGES := [&"taking", &"picking", &"putting", &"dropping", &"storing", &"feeding", &"eating"]
## An ant whose averaged movement is slower than this (cells per second) is
## standing: it keeps its facing.
const MOVING := 0.5
const CRUMB := Color("f0d060")
const CRUMB_SH := Color("c8a040")
const SCRAP := Color("5c5a2a")
const EGG := Color("ffffff")
const LARVA := Color("f2e6c4")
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
## Which button is held down, for the pressed look (set by the farm window).
var buttons: BaseButtons
## Keeps INFO pressed in.
var panel_open := false
var _button_sprites := {}  # name in BaseButtons.RECTS -> Sprite2D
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
## Colony color: a ramp name in art/ramps.json (the Ant color menu).
var ant_color: StringName = &"reddish_brown"
var _ant_mat: ShaderMaterial
var _ant_layer: Node2D
var _ant_meta := {}  # kind -> its entry in ants.json
var _looks := {}  # Ant -> AntLook
var _farm_time := -1.0  # farm seconds at the last ant draw
var _clock := 0.0  # real seconds, for animations that don't depend on walking


## How one ant looks on screen: its facing (steadied) and animation state.
class AntLook:
	var face := 0  # index into FACINGS
	var mirror := false  # last left/right, for side-only animations (fly, dead)
	var want := -1  # a new facing it's been moving toward
	var want_t := 0.0  # for this many farm seconds
	var vel := Vector2.ZERO  # averaged movement, cells per farm second
	var at := Vector2.INF  # where it was drawn last frame
	var odo := 0.0  # cells walked, drives walk/carry/fly frames
	var phase := 0.0  # frame offset, so a crowd doesn't move in step
var _plan_img: Image
var _plan_tex: ImageTexture
var _plan_frames := 0
## Food chamber id -> its floor cells, crumbs fill them in this order.
var _floors := {}


func _ready() -> void:
	_frame_mat = Shades.material(Shades.ramp(&"frame", frame_color))
	_ant_mat = Shades.material(Shades.ramp(&"ants", ant_color))
	_ant_meta = _load_ant_meta()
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
	# Ants and bodies: a child drawn after this node and before the frame.
	_ant_layer = Node2D.new()
	_ant_layer.material = _ant_mat
	_ant_layer.draw.connect(_draw_ant_layer)
	add_child(_ant_layer)
	_frame = _art_sprite(FRAME_ART, Vector2.ZERO)
	for name: StringName in BaseButtons.RECTS:
		var b := _art_sprite(INFO_ART if name == &"info" else BUTTONS_ART,
				Vector2(BaseButtons.RECTS[name].position))
		b.region_enabled = true
		_button_sprites[name] = b
	_update_buttons()


## Picks the frame and scenery color by its ramp name.
func set_frame_color(name: StringName) -> void:
	frame_color = name
	if _frame_mat != null:
		Shades.set_ramp(_frame_mat, Shades.ramp(&"frame", name))


## Picks the colony's color by its ramp name.
func set_ant_color(name: StringName) -> void:
	ant_color = name
	if _ant_mat != null:
		Shades.set_ramp(_ant_mat, Shades.ramp(&"ants", name))


func _load_ant_meta() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(ANT_META_PATH))
	if not parsed is Dictionary:
		push_error("FarmView: can't read %s" % ANT_META_PATH)
		return {}
	var out := {}
	for kind: String in parsed:
		out[StringName(kind)] = parsed[kind]
	return out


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
	_looks.clear()
	_farm_time = -1.0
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


func _process(delta: float) -> void:
	if farm == null:
		return
	_clock += delta
	if _soil_dirty:
		_soil_tex.update(_soil_img)
		_soil_dirty = false
	_update_mounds()
	_sky.color = SKY.lerp(TROUBLE_SKY, TROUBLE_TINT) if farm.in_trouble() else SKY
	_update_buttons()
	if show_plan:
		_plan_frames -= 1
		if _plan_frames <= 0:
			_plan_frames = PLAN_EVERY
			_update_plan()
	queue_redraw()
	_ant_layer.queue_redraw()


## Shows each button lit or off, pressed or not.
func _update_buttons() -> void:
	for name: StringName in _button_sprites:
		var f := _button_frame(name)
		var sz: Vector2i = BaseButtons.RECTS[name].size
		var row := 1 if name == &"clean" else 0
		_button_sprites[name].region_rect = Rect2(f * sz.x, row * sz.y, sz.x, sz.y)


func _button_frame(name: StringName) -> int:
	var is_pressed := buttons != null and buttons.pressed == name
	if name == &"info":
		return 1 if is_pressed or panel_open else 0
	var is_lit := farm != null and BaseButtons.lit(farm, name)
	return BaseButtons.frame(is_lit, is_pressed)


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
			_draw_job_mark(a, f)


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


## Debug: a dot over a digger (orange) or refiller (magenta).
func _draw_job_mark(a: Ant, f: float) -> void:
	if a.job != &"dig" and a.job != &"refill":
		return
	var p := Vector2(SOIL_AT) + a.prev_pos.lerp(a.pos, f)
	draw_rect(Rect2(p.x - 1, p.y - 7, 2, 2), JOB_DIG if a.job == &"dig" else JOB_REFILL)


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


## Scraps lying around or in the waste corner. Bodies are drawn on the ant
## layer (_draw_bodies), since they use the tinted dead sprite.
func _draw_items() -> void:
	for list in [farm.colony.scraps, farm.colony.bodies, farm.colony.waste]:
		for it: Colony.Item in list:
			if it.kind == &"scrap":
				_item(&"scrap", _lying_at(it.pos))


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
	var size: Vector2i = ITEM[kind][1]
	_item_at(self, kind, Rect2(at - Vector2(floorf(size.x / 2.0), size.y - 1), Vector2(size)))


## Draws a small item from items.png into `dst` on canvas item `on`.
func _item_at(on: CanvasItem, kind: StringName, dst: Rect2) -> void:
	var frame: int = ITEM[kind][0]
	var size: Vector2i = ITEM[kind][1]
	on.draw_texture_rect_region(ITEMS_ART, dst, Rect2(frame * ITEM_FRAME, 0, size.x, size.y))


func _pixel(at: Vector2, c: Color) -> void:
	draw_rect(Rect2(at, Vector2.ONE), c)


# --- ants (art/SPEC.md §4) -----------------------------------------------------

## Draws every ant and body on the ant layer, which is tinted with the ant
## color. Untinted things (carried crumbs, eggs, pellets) keep their colors,
## since the shader only changes the five grays.
func _draw_ant_layer() -> void:
	if farm == null or _ant_meta.is_empty():
		return
	_draw_bodies()
	var f := farm.step_fraction()
	for a in _update_looks():
		_draw_ant(a, _looks[a], a.prev_pos.lerp(a.pos, f))
	_ant_layer.draw_set_transform_matrix(Transform2D.IDENTITY)


## Steers every ant's look for this frame (facing, distance walked) and
## returns the ants in drawing order. Looks of ants that have died are dropped.
func _update_looks() -> Array[Ant]:
	var f := farm.step_fraction()
	var now := (farm.steps + f) * Farm.STEP_SECONDS
	var dt := 0.0 if _farm_time < 0.0 else maxf(0.0, now - _farm_time)
	_farm_time = now
	var looks := {}
	for a in farm.ants:
		var look: AntLook = _looks.get(a)
		if look == null:
			look = AntLook.new()
			# Object ids can be negative, so posmod keeps the offset (and the
			# frame number) from going below zero.
			look.phase = float(posmod(a.get_instance_id(), 997))
			var d := a.pos - a.prev_pos
			if d.length_squared() > 1e-6:
				look.face = _dir8(d)
				look.mirror = _is_left(look.face)
		looks[a] = look
		_steer(look, a.prev_pos.lerp(a.pos, f), dt)
	_looks = looks
	return farm.ants


## Updates the ant's averaged movement and, after turn_seconds of moving a new
## way, its facing (SPEC §4.2, decided Dec 19, 2026: steadier facing).
func _steer(look: AntLook, p: Vector2, dt: float) -> void:
	if look.at == Vector2.INF:
		look.at = p
	var moved := p - look.at
	look.at = p
	look.odo += moved.length()
	if dt <= 0.0:
		return
	var t := farm.tuning
	var k := 1.0 - exp(-dt / maxf(t.turn_smooth_seconds, 0.001))
	look.vel = look.vel.lerp(moved / dt, k)
	if look.vel.length() < MOVING:
		look.want = -1
		return
	var dir := _dir8(look.vel)
	if dir == look.face:
		look.want = -1
	elif dir == look.want:
		look.want_t += dt
		if look.want_t >= t.turn_seconds:
			look.face = dir
			look.want = -1
	else:
		look.want = dir
		look.want_t = dt
	if look.face != 2 and look.face != 6:
		look.mirror = _is_left(look.face)


## One of 8 facings for a movement (y grows down on screen).
static func _dir8(v: Vector2) -> int:
	var a := atan2(-v.y, v.x)  # 0 = right, counter-clockwise
	return posmod(roundi(a / (PI / 4.0)), 8)


static func _is_left(face: int) -> bool:
	return face >= 3 and face <= 5


func _draw_ant(a: Ant, look: AntLook, p: Vector2) -> void:
	var m: Dictionary = _ant_meta.get(a.kind, {})
	if m.is_empty():
		return
	var anim := _anim_of(a, m)
	var form: Array = FACINGS[look.face]
	var diag: bool = form[0]
	var angle: float = form[1]
	var mirror: bool = form[2]
	if anim == &"fly" or not (m["diag"] as Array).has(String(anim)):
		diag = false  # side-only animations face left or right
		angle = 0.0
		mirror = look.mirror
	var n: int = m["frame"]
	var centre := Vector2(SOIL_AT) + p
	# On the surface, an ant seen from the side stands with its feet row on the
	# last sky row; in the air (a flying drone) it's drawn where it is.
	if p.y < 0.0 and not diag and angle == 0.0:
		var feet: int = m["feet"]
		centre.y = minf(centre.y, SOIL_AT.y - 1 - feet + n / 2.0)
	var frame := _frame_of(a, look, m, anim)
	_sprite(a.kind, diag, anim, frame, centre, angle, mirror)
	_draw_held(a, m, diag, angle, mirror, centre)


## Which animation an ant shows (SPEC §4.4), and the still frame when idle.
func _anim_of(a: Ant, m: Dictionary) -> StringName:
	var anims: Dictionary = m["anims"]
	var holds := a.carrying > 0 or a.load != &""
	if a.flying and anims.has("fly"):
		return &"fly"
	# A small act (Ant.act) wins over walking: a greeting ant still has a route.
	if a.act == &"greeting" and anims.has("greet"):
		return &"greet"
	if a.is_walking():
		return &"carry" if holds and anims.has("carry") else &"walk"
	var want := &"idle"
	if a.stage in DIG_STAGES:
		want = &"dig"
	elif a.stage in WORK_STAGES:
		want = &"work"
	elif a.act == &"cleaning":
		want = &"clean"
	elif holds:
		want = &"carry"  # standing still with a load: first carry frame
	if not anims.has(String(want)):
		want = &"work" if want == &"dig" and anims.has("work") else &"idle"
	return want


func _frame_of(a: Ant, look: AntLook, m: Dictionary, anim: StringName) -> int:
	var spec: Array = m["anims"][String(anim)]
	var count: int = spec[0]
	var fps: float = spec[1]
	if fps <= 0.0 or count <= 1:
		return 0
	if anim == &"carry" and not a.is_walking():
		return 0
	if anim == &"walk" or anim == &"carry" or anim == &"fly":
		# Legs and wings keep pace with how far it really moved: the listed fps
		# is at its normal speed.
		var t := farm.tuning
		var normal := t.queen_speed if a.kind == &"queen" else t.worker_speed
		if anim == &"fly":
			normal = t.fly_speed
		return posmod(int(look.odo * fps / maxf(normal, 0.1) + look.phase), count)
	return posmod(int(_clock * fps + look.phase), count)


## Draws one frame of a sheet centred on `centre`, turned and mirrored.
func _sprite(kind: StringName, diag: bool, anim: StringName, frame: int, centre: Vector2,
		angle: float, mirror: bool) -> void:
	var m: Dictionary = _ant_meta[kind]
	var n: int = m["frame"]
	var rows: Array = m["diag"] if diag else m["anims"].keys()
	var row := rows.find(String(anim))
	if row < 0:
		return
	var tex: Texture2D = ANT_ART[kind][1 if diag else 0]
	_ant_layer.draw_set_transform(centre, angle, Vector2(-1.0 if mirror else 1.0, 1.0))
	_ant_layer.draw_texture_rect_region(tex, Rect2(-n / 2.0, -n / 2.0, n, n),
			Rect2(frame * n, row * n, n, n))
	_ant_layer.draw_set_transform_matrix(Transform2D.IDENTITY)


## Whatever `a` carries, drawn at its mouth (SPEC §4.4): the item's bottom row
## on the mouth pixel, reaching forward (back toward the ant when it faces
## left, and hanging below when it faces down).
func _draw_held(a: Ant, m: Dictionary, diag: bool, angle: float, mirror: bool, centre: Vector2) -> void:
	var kind := &""
	if a.carrying > 0:
		kind = &"pellet"
	elif a.load in [&"crumb", &"scrap", &"egg", &"larva"]:
		kind = a.load
	elif a.load != &"body":
		return
	var n: int = m["frame"]
	var mp: Array = m["mouth_diag"] if diag else m["mouth"]
	var local := Vector2(mp[0] + 0.5 - n / 2.0, mp[1] + 0.5 - n / 2.0)
	var xf := Transform2D(angle, Vector2(-1.0 if mirror else 1.0, 1.0), 0.0, centre)
	var mouth := (xf * local - Vector2(0.5, 0.5)).round()  # top-left of the mouth pixel
	var left := mouth.x < centre.x - 1.0
	var down := mouth.y > centre.y + 1.0
	if kind == &"":  # a body: the dead sprite, lying the way the carrier faces
		var of: StringName = a.task.of if a.task is Colony.Item else &"worker"
		var dm: Dictionary = _ant_meta.get(of, {})
		if dm.is_empty():
			return
		var dn: int = dm["frame"]
		var dfeet: int = dm["feet"]
		var x := mouth.x - dn + 2.0 if left else mouth.x - 1.0
		_sprite(of, false, &"dead", 0, Vector2(x + dn / 2.0, mouth.y - dfeet + dn / 2.0), 0.0, left)
		return
	var size: Vector2i = ITEM[kind][1]
	var tl := mouth - Vector2(size.x - 1 if left else 0, 0 if down else size.y - 1)
	_item_at(_ant_layer, kind, Rect2(tl, Vector2(size)))


## Bodies lying around or in the waste corner: the dead sprite, on its back,
## with its lowest row where an item would lie (SPEC §6).
func _draw_bodies() -> void:
	for list in [farm.colony.bodies, farm.colony.waste]:
		for it: Colony.Item in list:
			if it.kind != &"body":
				continue
			var m: Dictionary = _ant_meta.get(it.of, {})
			if m.is_empty():
				continue
			var n: int = m["frame"]
			var feet: int = m["feet"]
			var at := _lying_at(it.pos)
			var flip := _grain(floori(it.pos.x * 2.0), floori(it.pos.y * 2.0)) % 2 == 0
			_sprite(it.of, false, &"dead", 0, Vector2(at.x, at.y - feet + n / 2.0), 0.0, flip)
