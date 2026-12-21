shader_type canvas_item;

// Lights an atlas from tools/bake_asteroid.mjs: a flat night side like Rook's, no air glow.
uniform sampler2D atlas : filter_nearest;
uniform vec4 space_color : source_color;
uniform vec2 light_dir = vec2(-0.707, -0.707);
uniform float texels = 272.0;
uniform vec4 glow_color : source_color;
// Centre (0..1 across the rock), radius, strength.
uniform vec4 glow = vec4(0.0);

const float NIGHT = -0.62;

vec4 page(vec2 uv, float n) {
	vec2 cell = clamp(floor(uv * texels), vec2(0.0), vec2(texels - 1.0));
	return texelFetch(atlas, ivec2(cell + vec2(0.0, n * texels)), 0);
}

int kind_of(vec4 d) {
	return int(round(d.b * 255.0 / 60.0));
}

void fragment() {
	vec2 uv = UV;
	vec4 base = page(uv, 0.0);
	if (base.a < 0.5) {
		discard;
	}
	vec3 col = base.rgb;
	vec4 d = page(uv, 2.0);
	int kind = kind_of(d);
	float facing = dot(d.rg * 2.0 - 1.0, light_dir);
	if (kind == 1) {
		col = facing > 0.0 ? mix(col, vec3(1.0), 0.2) : col * 0.73;
	} else if (kind == 2) {
		float v = facing * 1.3;
		col = v > 0.25 ? mix(col, vec3(1.0), 0.2) : (v > -0.3 ? mix(col, vec3(1.0), 0.07) : col * 0.7);
	} else if (kind_of(page(uv + light_dir * 2.0 / texels, 2.0)) == 2) {
		col *= 0.9;
	}
	vec2 slope = (page(uv, 1.0).rg * 2.0 - 1.0) * 4.0;
	if (dot(slope, light_dir) < NIGHT) {
		col = mix(col, space_color.rgb, 0.55);
	}
	if (kind == 3 && facing > 0.0) {
		col = mix(col, vec3(1.0), 0.28);
	}
	float near = 1.0 - clamp(distance(uv, glow.xy) / max(glow.z, 0.0001), 0.0, 1.0);
	col = mix(col, glow_color.rgb, glow.w * near);
	COLOR = vec4(col, 1.0);
}
