// Shade map (art/SPEC.md §3.1): art is drawn in five exact grays, and this
// swaps gray n for shade n of the ramp it's given (the frame color, or the
// colony's ant color). Any pixel that isn't one of the five grays is drawn as
// it is. Ramps come from art/ramps.json (view/shades.gd).
shader_type canvas_item;

uniform vec3 shade0;
uniform vec3 shade1;
uniform vec3 shade2;
uniform vec3 shade3;
uniform vec3 shade4;

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	if (c.a > 0.0 && abs(c.r - c.g) < 0.004 && abs(c.g - c.b) < 0.004) {
		// The grays are 0x20, 0x50, 0x80, 0xb0, 0xe0: 32 + 48 n.
		float f = (c.r * 255.0 - 32.0) / 48.0;
		float n = round(f);
		if (abs(f - n) < 0.15) {
			if (n == 0.0) {
				c.rgb = shade0;
			} else if (n == 1.0) {
				c.rgb = shade1;
			} else if (n == 2.0) {
				c.rgb = shade2;
			} else if (n == 3.0) {
				c.rgb = shade3;
			} else if (n == 4.0) {
				c.rgb = shade4;
			}
		}
	}
	COLOR = c;
}
