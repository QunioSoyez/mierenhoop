class_name Shades
extends RefCounted
## Ramps and the shade-map material (art/SPEC.md §3). Art is drawn in five
## grays; a material made here swaps them for one ramp's five shades.
## Phase 6 gotcha: add *.json to the export filter so art/ramps.json ships.

const SHADER := preload("res://art/shade_map.gdshader")
const RAMPS_PATH := "res://art/ramps.json"
## Used if ramps.json is missing or broken, so the farm still draws.
const FALLBACK := ["#18361f", "#1f6336", "#2f9a4e", "#6fbf7e", "#b2dfa8"]

static var _ramps := {}


## The five colors of a preset ramp, e.g. ramp(&"frame", &"green"), or of a
## custom color, e.g. ramp(&"frame", &"#ff69b4").
static func ramp(group: StringName, name: StringName) -> PackedColorArray:
	if String(name).begins_with("#"):
		return from_base(Color(String(name)))
	if _ramps.is_empty():
		var text := FileAccess.get_file_as_string(RAMPS_PATH)
		var parsed: Variant = JSON.parse_string(text) if text != "" else null
		if parsed is Dictionary:
			_ramps = parsed
		else:
			push_warning("Shades: couldn't read %s; using the fallback ramp" % RAMPS_PATH)
	var hexes: Variant = _ramps.get(String(group), {}).get(String(name))
	if not hexes is Array or (hexes as Array).size() != 5:
		hexes = FALLBACK
	var out := PackedColorArray()
	for h in hexes:
		out.append(Color(String(h)))
	return out


## Five shades from one color, as ramp() in tools/art/pixel.py makes the
## presets: darker shades lean toward blue-purple, lighter ones toward yellow;
## grays just get darker and lighter.
static func from_base(base: Color) -> PackedColorArray:
	const DARK := [0.38, 0.68]  # x lightness
	const LIGHT := [0.34, 0.66]  # part of the way to white
	const HUE_SHIFT := 0.035  # of a full turn, at the far shades
	var hls := _to_hls(base)
	var h := hls[0]
	var l := hls[1]
	var s := hls[2]
	var out := PackedColorArray()
	for i in 5:
		if i < 2:
			out.append(_from_hls(_toward(h, 0.72, HUE_SHIFT * (2 - i) / 2.0, s), l * DARK[i],
					minf(1.0, s * (1.0 + 0.15 * (2 - i)))))
		elif i == 2:
			out.append(base)
		else:
			out.append(_from_hls(_toward(h, 0.15, HUE_SHIFT * (i - 2) / 2.0, s),
					l + (1.0 - l) * LIGHT[i - 3], s * (1.0 - 0.2 * (i - 2))))
	return out


## Moves hue `h` (0..1) toward `target` by at most `amount`, the short way round.
## A gray (almost no saturation `s`) stays as it is.
static func _toward(h: float, target: float, amount: float, s: float) -> float:
	if s <= 0.05:
		return h
	return fposmod(h + clampf(fposmod(target - h + 0.5, 1.0) - 0.5, -amount, amount), 1.0)


## Hue, lightness and saturation, 0..1 (Godot only has hue, saturation, value).
## 64-bit, because Color's own numbers would round some shades differently.
static func _to_hls(c: Color) -> PackedFloat64Array:
	var r := c.r8 / 255.0
	var g := c.g8 / 255.0
	var b := c.b8 / 255.0
	var high := maxf(r, maxf(g, b))
	var low := minf(r, minf(g, b))
	var l := (high + low) / 2.0
	var d := high - low
	if d == 0.0:
		return [0.0, l, 0.0]
	var h := (b - r) / d + 2.0
	if r == high:
		h = (g - b) / d
	elif b == high and g != high:
		h = (r - g) / d + 4.0
	return [fposmod(h / 6.0, 1.0), l, d / (high + low if l <= 0.5 else 2.0 - high - low)]


static func _from_hls(h: float, l: float, s: float) -> Color:
	var top := l * (1.0 + s) if l <= 0.5 else l + s - l * s
	var bottom := 2.0 * l - top
	var rgb: Array[int] = []
	for turn: float in [1.0 / 3.0, 0.0, -1.0 / 3.0]:
		var t := fposmod(h + turn, 1.0)
		var v := bottom
		if t < 1.0 / 6.0:
			v = bottom + (top - bottom) * t * 6.0
		elif t < 0.5:
			v = top
		elif t < 2.0 / 3.0:
			v = bottom + (top - bottom) * (2.0 / 3.0 - t) * 6.0
		rgb.append(roundi(v * 255.0))
	return Color8(rgb[0], rgb[1], rgb[2])


## A material that colors gray art with `colors` (five shades, dark to light).
static func material(colors: PackedColorArray) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	set_ramp(m, colors)
	return m


static func set_ramp(m: ShaderMaterial, colors: PackedColorArray) -> void:
	for i in 5:
		var c := colors[i]
		m.set_shader_parameter("shade%d" % i, Vector3(c.r, c.g, c.b))
