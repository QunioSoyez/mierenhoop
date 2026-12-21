class_name PanelView
extends Node2D
## Draws the control panel (design §6.1, art/SPEC.md §9) in art pixels, scaled
## like FarmView. The empty panel and its buttons are gray sprites tinted with
## the frame color. This node draws the text and the bars between them, without
## that material: the shade map ignores draw colors, and the font is white so
## it can be colored here.
## The farm is read again every REFRESH seconds; the buttons follow at once.

const SIZE := Vector2i(124, 154)
const PANEL_ART := preload("res://art/panel/panel.png")  # opening right, opening left
const BUTTONS_ART := preload("res://art/panel/buttons.png")
const FONT_ART := preload("res://art/panel/font.png")
const REFRESH := 0.25  # seconds

## The font: 5x7 cells in this order, 4 wide unless listed.
const LETTERS := "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789/"
const CELL := Vector2i(5, 7)
const WIDTHS := {"I": 3, "1": 3, "M": 5, "T": 5, "V": 5, "W": 5, "Y": 5, " ": 2}

## The card's text columns: the left one's numbers end at MID_R, the right one
## starts at MID_X. The status line is centred on the whole card.
const LEFT := 9
const MID_R := 58
const MID_X := 65
const RIGHT := 114
const CARD_X := 6
const CARD_W := 112
const FOOD_Y := 51
const DEAD_Y := 61
## The bars' inside.
const BAR_X := 36
const BAR_W := 58
const BAR_H := 5

const INK := Color("57391f")
const RED := Color("b42a1c")
const STORED := Color("c8a040")
const PILED := Color("f0d060")
const BODIES := Color("5c5a2a")

var farm: Farm
var actions: FarmActions
var buttons: PanelButtons
var facts: PanelFacts
## Frame color: a ramp name in art/ramps.json.
var frame_color: StringName = &"green"
var _mat: ShaderMaterial
var _body: Sprite2D
var _button_sprites := {}  # name -> Sprite2D
var _left := false
var _wait := 0.0  # seconds until the farm is read again


func _ready() -> void:
	_mat = Shades.material(Shades.ramp(&"frame", frame_color))
	_body = _art_sprite(PANEL_ART, Vector2.ZERO)
	_body.show_behind_parent = true
	set_left(_left)
	for name: StringName in PanelButtons.RECTS:
		_button_sprites[name] = _art_sprite(BUTTONS_ART, Vector2(PanelButtons.RECTS[name].position))


func _art_sprite(tex: Texture2D, at: Vector2) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = tex
	s.centered = false
	s.region_enabled = true
	s.position = at
	s.material = _mat
	add_child(s)
	return s


## Shows `f`. Call again for a new farm.
func show_farm(f: Farm) -> void:
	farm = f
	refresh()


## Reads the farm again now.
func refresh() -> void:
	facts = PanelFacts.of(farm)
	_wait = REFRESH
	queue_redraw()


func set_frame_color(name: StringName) -> void:
	frame_color = name
	if _mat != null:
		Shades.set_ramp(_mat, Shades.ramp(&"frame", name))


## The version for the farm's left side (its rounded corners and seam swap).
func set_left(on: bool) -> void:
	_left = on
	if _body != null:
		_body.region_rect = Rect2(SIZE.x if on else 0, 0, SIZE.x, SIZE.y)


func _process(delta: float) -> void:
	if farm != null:
		_wait -= delta
		if _wait <= 0.0:
			refresh()
	if facts != null:
		for name: StringName in _button_sprites:
			_button_sprites[name].region_rect = Rect2(button_src(name))


## Where a button's look right now is on BUTTONS_ART (SPEC §9). The chosen
## speed and Auto-care ON look pressed in.
func button_src(name: StringName) -> Rect2i:
	var r: Rect2i = PanelButtons.RECTS[name]
	var held := buttons.pressed == name
	var cell := Vector2i.ZERO  # in buttons of this size
	match name:
		&"feed":
			cell = Vector2i(BaseButtons.frame(facts.needs_feed, held), 2)
		&"clean":
			cell = Vector2i(BaseButtons.frame(facts.needs_clean, held), 3)
		&"auto_care":
			cell = Vector2i(1, 4) if actions.auto_care else Vector2i(0, 5 if held else 4)
		_:
			# Packed side by side on the sheet; 2 px apart on the panel.
			var i := PanelButtons.SPEED.keys().find(name)
			var down := held or actions.speed == PanelButtons.SPEED[name]
			return Rect2i(r.position.x - CARD_X - 2 * i, r.size.y if down else 0, r.size.x, r.size.y)
	return Rect2i(cell * r.size, r.size)


func _draw() -> void:
	if facts == null:
		return
	for t in texts(facts):
		_text(Vector2i(t.x, t.y), t.text, RED if t.red else INK)
	var f := facts
	var stored := bar_px(f.stored, f.food_full)
	_bar(FOOD_Y, 0, stored, STORED)
	_bar(FOOD_Y, stored, bar_px(f.stored + f.piled, f.food_full), PILED)
	_mark(FOOD_Y, bar_px(f.food_mark, f.food_full))
	_bar(DEAD_Y, 0, bar_px(f.bodies, f.dirt_full), RED if f.dirty else BODIES)
	_mark(DEAD_Y, bar_px(f.dirt_mark, f.dirt_full))


## Every text on the card: {x, y, text, red}, x and y its top-left.
static func texts(f: PanelFacts) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var line := func(x: int, right: int, y: int, label: String, value: String, red := false) -> void:
		out.append({x = x, y = y, text = label, red = red})
		out.append({x = right - text_width(value) + 1, y = y, text = value, red = false})
	line.call(LEFT, RIGHT, 9, "FARM AGE", f.age)
	line.call(LEFT, RIGHT, 19, "COLONY", "%d/%d" % [f.colony, f.colony_max])
	line.call(LEFT, MID_R, 29, "WORKERS", str(f.workers))
	line.call(MID_X, RIGHT, 29, "DRONES", str(f.drones))
	line.call(LEFT, MID_R, 39, "EGGS", str(f.eggs))
	line.call(MID_X, RIGHT, 39, "LARVAE", str(f.larvae))
	line.call(LEFT, RIGHT, FOOD_Y, "FOOD", str(f.stored + f.piled), f.needs_feed)
	line.call(LEFT, RIGHT, DEAD_Y, "DEAD", str(f.bodies), f.needs_clean)
	out.append({x = CARD_X + (CARD_W - text_width(f.status)) / 2, y = 71, text = f.status, red = f.alert})
	var names := ["DIGGING", "NURSING", "FORAGING", "CLEANING", "EATING", "RESTING"]  # PanelFacts.Group
	for i in names.size():
		line.call(LEFT if i < 3 else MID_X, MID_R if i < 3 else RIGHT, 83 + i % 3 * 9,
				names[i], str(f.jobs[i]))
	return out


## Art pixels from the first letter's left edge to the last one's right edge.
static func text_width(s: String) -> int:
	var w := -1
	for ch in s:
		w += WIDTHS.get(ch, 4) + 1
	return w


## How far along a bar `n` is when `full` fills it.
static func bar_px(n: int, full: int) -> int:
	return clampi(roundi(n * BAR_W / float(maxi(full, 1))), 0, BAR_W)


func _text(at: Vector2i, s: String, c: Color) -> void:
	for ch in s:
		var i := LETTERS.find(ch)
		if i >= 0:
			draw_texture_rect_region(FONT_ART, Rect2(at, CELL), Rect2(i * CELL.x, 0, CELL.x, CELL.y), c)
		at.x += WIDTHS.get(ch, 4) + 1


func _bar(y: int, from: int, to: int, c: Color) -> void:
	if to > from:
		draw_rect(Rect2(BAR_X + from, y + 1, to - from, BAR_H), c)


## Dots where the lamp lights up.
func _mark(y: int, at: int) -> void:
	for i in 3:
		draw_rect(Rect2(BAR_X + mini(at, BAR_W - 1), y + 1 + i * 2, 1, 1), INK)
