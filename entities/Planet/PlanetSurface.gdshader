// A body's painted face (PlanetSurface) on the disc PlanetVisual draws: the map wrapped round a
// sphere turned by `turn`, craters with lit rims, the haze, the flat night side and the inner half
// of the outline. Drawn on a sprite exactly the disc's size, so UV 0..1 spans the disc.
shader_type canvas_item;

uniform vec4 space_color : source_color;
uniform vec4 outline_color : source_color;
uniform vec2 light_dir = vec2(1.0, 0.0);
uniform float terminator_curve = 0.25;
uniform float shadow_strength = 0.55;
uniform float haze = 0.0;
uniform float turn = 0.0;
// Outline width as a share of the radius (only its inner half lands on the disc).
uniform float outline_share = 0.0;
uniform vec4 craters[32];
uniform int crater_count = 0;

void fragment() {
	vec2 d = UV * 2.0 - 1.0;
	float r2 = dot(d, d);
	if (r2 > 1.0) {
		discard;
	}
	float z = sqrt(1.0 - r2);
	float c = cos(turn), s = sin(turn);
	// The surface turns the way PlanetVisual.feature_on_disc turns its craters
	vec3 q = vec3(d.x * c - z * s, d.y, d.x * s + z * c);
	vec2 tuv = vec2((atan(q.x, q.z) + PI) / TAU, (asin(clamp(q.y, -1.0, 1.0)) + PI * 0.5) / PI);
	// Gradients without the jump where longitude wraps, so the seam picks no tiny mip
	vec2 gx = dFdx(tuv), gy = dFdy(tuv);
	gx.x -= round(gx.x);
	gy.x -= round(gy.x);
	vec3 col = textureGrad(TEXTURE, tuv, gx, gy).rgb;

	// Craters: a dark pit, and the rim on the sunward side lit (as PlanetVisual._draw_surface)
	float px = max(length(fwidth(d)), 0.0001);
	float rim_w = max(0.012, px);
	for (int i = 0; i < crater_count; i++) {
		vec4 k = craters[i];
		float dd = dot(q, k.xyz);
		if (dd < cos(k.w)) {
			continue;
		}
		vec2 centre = vec2(k.x * c + k.z * s, k.y);
		bool sunward = dot(d - centre, light_dir) > 0.0;
		if (sunward && dd < cos(max(k.w - rim_w, 0.0))) {
			col = mix(col, mix(col, vec3(1.0), 0.35), 0.5);
		} else {
			col *= 0.73;
		}
	}

	col = mix(col, space_color.rgb, haze);
	// Night side: away from the light past a terminator bowed `terminator_curve` into it
	vec2 away = -normalize(light_dir);
	vec2 side = vec2(away.y, -away.x);
	float sd = dot(d, side);
	if (dot(d, away) > terminator_curve * sqrt(max(0.0, 1.0 - sd * sd))) {
		col = mix(col, space_color.rgb, shadow_strength);
	}
	float inner = 1.0 - outline_share * 0.5;
	if (r2 > inner * inner) {
		col = mix(col, outline_color.rgb, outline_color.a);
	}
	COLOR = vec4(col, 1.0);
}
