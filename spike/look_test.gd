extends Node
## THROWAWAY Phase 0 look test (design §4 "Grain and ant size: look test first").
## Shows design options A, B and C at true size: sandy soil, two tunnels, two chambers,
## soil mounds, 12 walking workers, the queen and a flying drone. Ants are rough
## (made by code here), but their sizes are real.
##
## Keys (click the farm first): 1 / 2 / 3 = option A / B / C, S / M / L = size, Esc = quit.
## Drag the frame to move it.
## Run from the repo root:
##   C:\games\GODOT\Godot_v4.6.2-stable_win64_console.exe --path . res://spike/look_test.tscn

const BASE := Vector2i(256, 176)  # option A/B drawn size; C is drawn at twice this
const NOTCH := 12
const NOTCH_H := 10
const GLASS := Rect2i(12, 10, 232, 144)
const SKY_H := 48  # soil starts this far below the top of the glass

const OPTIONS := {
	KEY_1: {"name": "A", "k": 1, "worker": Vector2i(8, 4), "queen": Vector2i(14, 6),
		"drone": Vector2i(9, 4), "tunnel": 5, "chamber": Vector2i(22, 10),
		"text": "A: starting sizes   grain 4 px, worker about 32 px (on Large)"},
	KEY_2: {"name": "B", "k": 1, "worker": Vector2i(6, 3), "queen": Vector2i(11, 5),
		"drone": Vector2i(7, 3), "tunnel": 4, "chamber": Vector2i(20, 9),
		"text": "B: same grain, smaller ants   grain 4 px, worker about 24 px (on Large)"},
	KEY_3: {"name": "C", "k": 2, "worker": Vector2i(10, 4), "queen": Vector2i(17, 7),
		"drone": Vector2i(11, 5), "tunnel": 7, "chamber": Vector2i(40, 16),
		"text": "C: finer grain, smaller ants   grain 2 px, worker about 20 px (on Large)"},
}
# Window size = BASE times this, the same for every option. C is drawn at twice the
# detail, so it's shown at half of this (Medium = 1.5x: uneven on purpose, to judge).
const SIZES := {KEY_S: ["Small", 2.0], KEY_M: ["Medium", 3.0], KEY_L: ["Large", 4.0]}

# Tunnel routes in option-A soil cells (x right, y down from the soil top; y < 0 =
# walking on the surface). Each ends in a chamber. Six workers walk each one.
const ROUTES := [
	[Vector2(16, -1), Vector2(70, -1), Vector2(70, 30), Vector2(150, 30), Vector2(150, 48), Vector2(168, 48)],
	[Vector2(40, -1), Vector2(70, -1), Vector2(70, 30), Vector2(38, 30), Vector2(38, 70), Vector2(60, 70)],
]
const MOUNDS := [[96.0, 18.0, 8.0], [128.0, 8.0, 3.0]]  # centre x, half width, height (option A cells)

const SOIL := [Color("d9b77c"), Color("d2ae72"), Color("dfc089"), Color("c9a46a")]
const SPECK := Color("b08a55")
const TUNNEL := [Color("6f5435"), Color("684f31"), Color("765a3a")]
const PELLET := [Color("c19a62"), Color("b48d57"), Color("ba935c")]

var farm: Window
var view: FarmView
var top_label: Label
var bottom_label: Label
var opt_key := KEY_1
var size_key := KEY_M
var _dragging := false
var _grab := Vector2i.ZERO


## Frame and sky, in the option's art pixels (A/B: 256x176, C: 512x352).
class FarmView extends Node2D:
	var k := 1
	var soil: Sprite2D
	var ants: AntLayer

	func _draw() -> void:
		var frame := Color("2f8f4e")
		var w := BASE.x * k
		var h := BASE.y * k
		draw_rect(Rect2(NOTCH * k, 0, w - NOTCH * k * 2, h), frame)
		draw_rect(Rect2(0, NOTCH_H * k, w, h - NOTCH_H * k * 2), frame)
		draw_rect(Rect2(GLASS.position * k, GLASS.size * k), Color("bfe3f2"))
		# Placeholder hills, so the sky isn't empty.
		for i in 5:
			var cx := (GLASS.position.x + 20 + i * 50) * k
			var base_y := (GLASS.position.y + SKY_H) * k
			for dx in range(-26 * k, 26 * k):
				if cx + dx < GLASS.position.x * k or cx + dx >= GLASS.end.x * k:
					continue  # stay inside the glass
				var hh := int((14.0 - 14.0 * pow(float(dx) / (26.0 * k), 2)) * k * (0.6 + 0.1 * (i % 3)))
				if hh > 0:
					draw_rect(Rect2(cx + dx, base_y - hh, 1, hh), Color("a8d5a0"))


## The colony: workers walk the routes back and forth, the queen sits in her
## chamber, the drone loops in the sky.
class AntLayer extends Node2D:
	var opt: Dictionary
	var origin := Vector2.ZERO  # soil top-left in art px
	var routes: Array[PackedVector2Array] = []
	var lengths: Array[float] = []
	var workers: Array[Dictionary] = []
	var tex := {}  # kind -> [frame 0, frame 1]
	var queen_at := Vector2.ZERO
	var t := 0.0

	func _process(delta: float) -> void:
		t += delta
		queue_redraw()

	func _draw() -> void:
		var k: int = opt.k
		for wk in workers:
			var r: int = wk.route
			var d := pingpong(wk.offset + t * wk.speed * k, lengths[r])
			var at := _point_on(routes[r], d)
			var dir: Vector2 = at[1]
			if fmod(wk.offset + t * wk.speed * k, lengths[r] * 2.0) > lengths[r]:
				dir = -dir
			_draw_ant(tex.worker[(int(t * 8.0) + wk.phase) % 2], at[0], dir)
		_draw_ant(tex.queen[int(t / 1.5) % 2], queen_at, Vector2.RIGHT)
		var sky := origin + Vector2(176, -30) * k
		var a := t * 0.7
		var drone := sky + Vector2(cos(a) * 34.0, sin(a * 2.0) * 7.0) * k
		_draw_ant(tex.drone[int(t * 10.0) % 2], drone, Vector2(-sin(a), 0).normalized())

	## Pixel-perfect only: right, left (mirrored), up or down (quarter turns).
	func _draw_ant(tx: Texture2D, at: Vector2, dir: Vector2) -> void:
		var rot := 0.0
		var flip := Vector2.ONE
		if absf(dir.x) >= absf(dir.y):
			if dir.x < 0:
				flip = Vector2(-1, 1)
		else:
			rot = PI / 2.0 if dir.y > 0 else -PI / 2.0
		draw_set_transform(at.floor(), rot, flip)
		draw_texture(tx, -Vector2(floorf(tx.get_width() / 2.0), floorf(tx.get_height() / 2.0)))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	## [position, direction] at distance d along a route.
	func _point_on(pts: PackedVector2Array, d: float) -> Array:
		for i in pts.size() - 1:
			var seg := pts[i].distance_to(pts[i + 1])
			if d <= seg or i == pts.size() - 2:
				var dir := (pts[i + 1] - pts[i]).normalized()
				return [pts[i] + dir * minf(d, seg), dir]
			d -= seg
		return [pts[0], Vector2.RIGHT]


func _ready() -> void:
	Engine.max_fps = 30
	farm = Window.new()
	farm.title = "Mierenhoop look test"
	farm.borderless = true
	farm.transparent = true
	farm.transparent_bg = true
	farm.unresizable = true
	farm.always_on_top = false
	farm.initial_position = Window.WINDOW_INITIAL_POSITION_ABSOLUTE
	var area := DisplayServer.screen_get_usable_rect(DisplayServer.get_primary_screen())
	farm.size = Vector2i(Vector2(BASE) * 3.0)
	farm.position = area.position + (area.size - farm.size) / 2
	farm.window_input.connect(_on_farm_input)
	farm.close_requested.connect(get_tree().quit)
	add_child(farm)
	var layer := CanvasLayer.new()
	farm.add_child(layer)
	top_label = _make_label(layer)
	bottom_label = _make_label(layer)
	_build()
	var root := get_window()
	root.mouse_passthrough = true
	root.size = Vector2i(1, 1)
	root.position = area.position
	farm.grab_focus.call_deferred()


func _make_label(layer: CanvasLayer) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", 13)
	l.add_theme_color_override("font_color", Color.WHITE)
	l.add_theme_color_override("font_outline_color", Color("123d20"))
	l.add_theme_constant_override("outline_size", 4)
	layer.add_child(l)
	return l


## (Re)builds the farm for the current option and size.
func _build() -> void:
	var opt: Dictionary = OPTIONS[opt_key]
	var k: int = opt.k
	var screen: float = SIZES[size_key][1]
	if view != null:
		view.queue_free()
	view = FarmView.new()
	view.k = k
	view.scale = Vector2.ONE * screen / k
	farm.add_child(view)
	farm.move_child(view, 0)  # under the labels

	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var origin := Vector2(GLASS.position.x, GLASS.position.y + SKY_H) * k  # soil top-left
	var routes: Array[PackedVector2Array] = []
	for r in ROUTES:
		var pts := PackedVector2Array()
		for p: Vector2 in r:
			var c := p * k
			if p.y < 0:
				c.y = -opt.worker.y / 2.0  # walking on the surface
			pts.append(c)
		routes.append(pts)

	view.soil = Sprite2D.new()
	view.soil.centered = false
	view.soil.position = Vector2(GLASS.position) * k
	view.soil.texture = ImageTexture.create_from_image(_make_soil(opt, routes, rng))
	view.add_child(view.soil)

	view.ants = AntLayer.new()
	view.ants.opt = opt
	view.ants.origin = origin
	for kind in ["worker", "queen", "drone"]:
		view.ants.tex[kind] = [_ant_tex(opt[kind], kind, 0), _ant_tex(opt[kind], kind, 1)]
	for r in routes.size():
		var pts := PackedVector2Array()
		var total := 0.0
		for i in routes[r].size():
			pts.append(routes[r][i] + origin)
			if i > 0:
				total += routes[r][i].distance_to(routes[r][i - 1])
		view.ants.routes.append(pts)
		view.ants.lengths.append(total)
		for i in 6:
			view.ants.workers.append({"route": r, "offset": total * 2.0 * i / 6.0 + rng.randf() * 10.0,
				"speed": rng.randf_range(5.0, 8.0), "phase": i % 2})
	var queen_room: Vector2 = routes[0][routes[0].size() - 1]
	view.ants.queen_at = origin + queen_room + Vector2(4 * k, opt.chamber.y / 2.0 - opt.queen.y / 2.0 - 1)
	view.add_child(view.ants)

	var w := Vector2(BASE) * screen
	farm.size = Vector2i(w)
	var outline := PackedVector2Array([
		Vector2(NOTCH, 0), Vector2(BASE.x - NOTCH, 0), Vector2(BASE.x - NOTCH, NOTCH_H), Vector2(BASE.x, NOTCH_H),
		Vector2(BASE.x, BASE.y - NOTCH_H), Vector2(BASE.x - NOTCH, BASE.y - NOTCH_H), Vector2(BASE.x - NOTCH, BASE.y),
		Vector2(NOTCH, BASE.y), Vector2(NOTCH, BASE.y - NOTCH_H), Vector2(0, BASE.y - NOTCH_H), Vector2(0, NOTCH_H),
		Vector2(NOTCH, NOTCH_H)])
	for i in outline.size():
		outline[i] *= screen
	farm.mouse_passthrough_polygon = outline
	var bar := NOTCH_H * screen
	top_label.text = opt.text
	top_label.position = Vector2(NOTCH * screen + 4, (bar - 18) / 2.0)
	var uneven := "   (1.5x: uneven on purpose)" if k == 2 and size_key == KEY_M else ""
	bottom_label.text = "%s, %d x %d%s      Keys: 1 2 3 = option   S M L = size   Esc = quit" % [
		SIZES[size_key][0], int(w.x), int(w.y), uneven]
	bottom_label.position = Vector2(NOTCH * screen + 4, w.y - 22 * screen / 2.0 - 9)
	print("Option %s, %s (window %d x %d, drawn at %s)" % [opt.name, SIZES[size_key][0],
		int(w.x), int(w.y), "%.1fx" % (screen / k)])


## Glass area image: transparent sky with soil mounds, then grainy soil with
## ragged tunnels and chambers. One image pixel = one soil grain.
func _make_soil(opt: Dictionary, routes: Array[PackedVector2Array], rng: RandomNumberGenerator) -> Image:
	var k: int = opt.k
	var w := GLASS.size.x * k
	var h := GLASS.size.y * k
	var top := SKY_H * k
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	for y in range(top, h):
		for x in w:
			var r := rng.randf()
			var c: Color = SOIL[0] if r < 0.45 else SOIL[1] if r < 0.75 else SOIL[2] if r < 0.93 else SOIL[3]
			if rng.randf() < 0.02:
				c = SPECK
			img.set_pixel(x, y, c)
	var open := {}
	var radius: float = opt.tunnel / 2.0
	for pts in routes:
		for i in pts.size() - 1:
			var seg := pts[i].distance_to(pts[i + 1])
			var steps := int(seg * 2.0)
			var wobble := 0.0
			for s in steps + 1:
				if s % 3 == 0:
					wobble = rng.randf_range(-0.6, 0.6)
				var p := pts[i].lerp(pts[i + 1], float(s) / maxf(1.0, steps))
				_open_oval(open, p, Vector2.ONE * (radius + wobble), w, h - top)
		var end := pts[pts.size() - 1]
		var room: Vector2 = Vector2(opt.chamber) / 2.0
		for j in 6:  # a few overlapping ovals: rounded but not perfect
			var jit := Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-0.5, 0.5)) * k
			_open_oval(open, end + Vector2(4 * k, 0) + jit, room - Vector2(1.0, 0.5) * k, w, h - top)
	for c: Vector2i in open:
		img.set_pixel(c.x, c.y + top, TUNNEL[rng.randi() % TUNNEL.size()])
	for m in MOUNDS:
		var cx: float = m[0] * k
		var hw: float = m[1] * k
		var mh: float = m[2] * k
		for x in range(int(cx - hw), int(cx + hw) + 1):
			var f := (x - cx) / hw
			var hh := int(roundf(mh * (1.0 - f * f) + rng.randf_range(-0.6, 0.6)))
			for y in hh:
				img.set_pixel(x, top - 1 - y, PELLET[rng.randi() % PELLET.size()])
	return img


func _open_oval(open: Dictionary, c: Vector2, r: Vector2, w: int, h: int) -> void:
	for y in range(int(c.y - r.y) - 1, int(c.y + r.y) + 2):
		for x in range(int(c.x - r.x) - 1, int(c.x + r.x) + 2):
			if x < 1 or x >= w - 1 or y < 0 or y >= h - 1:
				continue  # never into the glass edges
			var d := Vector2((x + 0.5 - c.x) / r.x, (y + 0.5 - c.y) / r.y)
			if d.length_squared() <= 1.0:
				open[Vector2i(x, y)] = true


## Rough ant facing right: abdomen, waist, thorax, head, antenna on the top row,
## legs on the bottom row (step 0/1 = walk frames). Drones get wings, the queen a
## long rear.
func _ant_tex(size: Vector2i, kind: String, step: int) -> ImageTexture:
	var img := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	var dark := Color("5a2010")
	var mid := Color("a8401e")
	var hi := Color("cc6233")
	if kind == "drone":
		dark = Color("1e1410")
		mid = Color("3a2a22")
		hi = Color("5c483c")
	var L := size.x
	var top := 1
	var bot := size.y - 2
	var mid_y := (top + bot) / 2
	var a_end := int(roundf(L * (0.5 if kind == "queen" else 0.4)))
	var t_end := a_end + 1 + maxi(1, int(roundf(L * 0.22)))
	for x in L:
		for y in range(top, bot + 1):
			var part := Rect2i()
			if x < a_end:
				part = Rect2i(0, top, a_end, bot - top + 1)
			elif x == a_end:
				if y == mid_y:
					img.set_pixel(x, y, dark)
				continue
			elif x < t_end:
				part = Rect2i(a_end + 1, top, t_end - a_end - 1, bot - top + 1)
			else:
				part = Rect2i(t_end, top, L - t_end, bot - top + 1)
			if _in_oval(x, y, part):
				img.set_pixel(x, y, hi if y == top and x < a_end else mid)
	img.set_pixel(L - 1, 0, dark)  # antenna
	for j in 3:
		var lx := a_end - 1 + j * 2 + step
		if lx >= 0 and lx < L:
			img.set_pixel(lx, size.y - 1, dark)
	if kind == "drone":
		var wing := Color(0.9, 0.95, 1.0, 0.85)
		var span := 3 if step == 0 else 2
		for x in range(a_end - span + 1, a_end + 2):
			if x >= 0 and x < L:
				img.set_pixel(x, 0, wing)
	return ImageTexture.create_from_image(img)


func _in_oval(x: int, y: int, r: Rect2i) -> bool:
	if r.size.x <= 2 or r.size.y <= 2:
		return true
	var d := Vector2((x + 0.5 - r.position.x - r.size.x / 2.0) / (r.size.x / 2.0),
		(y + 0.5 - r.position.y - r.size.y / 2.0) / (r.size.y / 2.0))
	return d.length_squared() <= 1.15


func _on_farm_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo:
		if key.keycode in OPTIONS:
			opt_key = key.keycode
			_build()
		elif key.keycode in SIZES:
			size_key = key.keycode
			_build()
		elif key.keycode == KEY_ESCAPE:
			get_tree().quit()
		return
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		var screen: float = SIZES[size_key][1]
		if not Rect2(Vector2(GLASS.position) * screen, Vector2(GLASS.size) * screen).has_point(mb.position):
			_dragging = true
			_grab = DisplayServer.mouse_get_position() - farm.position


func _process(_delta: float) -> void:
	if _dragging:
		if DisplayServer.mouse_get_button_state() & MOUSE_BUTTON_MASK_LEFT:
			farm.position = DisplayServer.mouse_get_position() - _grab
		else:
			_dragging = false
