extends GutTest
## Custom frame colors (Phase 5, art/SPEC.md §3.2): five shades from one color,
## the same ones tools/art/pixel.py ramp() gives.

## Base color -> its ramp, from pixel.py.
const RAMPS := {
	"#2f9a4e": ["#0c4126", "#1b6e3c", "#2f9a4e", "#6ec47e", "#badbbc"],
	"#7a3018": ["#340504", "#58160b", "#7a3018", "#c77446", "#dabfa8"],
	"#ff69b4": ["#890061", "#f50094", "#ff69b4", "#f5a6c5", "#f5d6df"],
	"#00ffff": ["#004d61", "#009bad", "#00ffff", "#68eee0", "#baeee3"],
	"#ffff00": ["#614d00", "#ad9b00", "#ffff00", "#eee168", "#eee8ba"],
	"#010203": ["#000101", "#010102", "#010203", "#355f7b", "#8fb4c3"],
	"#000000": ["#000000", "#000000", "#000000", "#575757", "#a8a8a8"],
	"#808080": ["#313131", "#575757", "#808080", "#ababab", "#d4d4d4"],
	"#ffffff": ["#616161", "#adadad", "#ffffff", "#ffffff", "#ffffff"],
}


func _hexes(colors: PackedColorArray) -> Array:
	return Array(colors).map(func(c: Color) -> String: return "#" + c.to_html(false))


func test_the_shades_match_the_art_script() -> void:
	for base: String in RAMPS:
		assert_eq(_hexes(Shades.from_base(Color(base))), RAMPS[base], base)


func test_a_code_works_where_a_ramp_name_does() -> void:
	assert_eq(_hexes(Shades.ramp(&"frame", &"#ff69b4")), RAMPS["#ff69b4"])
	assert_eq(_hexes(Shades.ramp(&"frame", &"green")), RAMPS["#2f9a4e"], "names still work")
