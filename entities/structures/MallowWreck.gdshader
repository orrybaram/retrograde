// Shades the wreck like the ground under it, and draws only its half of the picture: the part over
// Rook's disc, or the part standing out past the edge.
shader_type canvas_item;
uniform vec4 space_color : source_color;
uniform vec2 centre;
uniform float radius = 1600.0;
uniform vec2 light_dir = vec2(1.0, 0.0);
uniform float terminator_curve = 0.25;
uniform float shadow_strength = 0.55;
uniform float haze = 0.0;
uniform bool over_disc = true;
// Rook's outline straddles the edge. Both halves draw under it, or the glow shows through as a line
uniform float edge = 1.0;
varying vec2 world;
void vertex() { world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy; }
void fragment() {
	vec4 col = COLOR;
	vec2 d = (world - centre) / radius;
	float r = length(d);
	if (over_disc ? r > edge : r < 1.0) {
		discard;
	}
	col.rgb = mix(col.rgb, space_color.rgb, haze);
	vec2 away = -normalize(light_dir);
	float sd = dot(d, vec2(away.y, -away.x));
	if (dot(d, away) > terminator_curve * sqrt(max(0.0, 1.0 - sd * sd))) {
		col.rgb = mix(col.rgb, space_color.rgb, shadow_strength);
	}
	COLOR = col;
}
