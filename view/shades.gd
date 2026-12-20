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


## The five colors of a preset ramp, e.g. ramp(&"frame", &"green").
static func ramp(group: StringName, name: StringName) -> PackedColorArray:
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
