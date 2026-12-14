shader_type canvas_item;

// A hit, drawn over everything: the rim floods rust for a moment and a hard scanline
// tear crosses the picture on the frame you take it. Additive-ish alpha only — the world underneath keeps its color.

uniform float hit: hint_range(0.0, 1.0, 0.01) = 0.0;    // the decaying kick from the last wound
uniform float tearing = 1.0;                             // 0 with soft flashes: no torn scanlines
uniform vec2 half_extent = vec2(0.5, 0.5);  // (0.5 * aspect, 0.5), so the flood stays round
uniform vec4 alarm_color: source_color = vec4(0.65, 0.22, 0.18, 1.0);
uniform vec4 hit_color: source_color = vec4(0.91, 0.76, 0.44, 1.0);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	// 0 at the middle of the screen, 1 at the corners.
	float d = length((UV - 0.5) * half_extent * 2.0) / length(half_extent);

	// A hit floods the rim harder and further in for the moment it lasts, but never
	// closes over the middle — the player is still flying through it.
	float flood = smoothstep(mix(0.95, 0.45, hit), 1.15, d) * hit;

	// Torn scanlines while the hit rings: a few bands of the picture knocked bright.
	float band = step(0.9, hash(vec2(floor(UV.y * 90.0), floor(TIME * 40.0))));
	float tear = band * hit * 0.28 * tearing;

	// Grain, so the flood has some texture to it rather than reading as a red filter.
	float grain = (hash(UV * 700.0 + fract(TIME) * 31.0) - 0.5) * hit * 0.09;

	// Only part-way to the highlight: a hit should read as the hull's own rust going
	// bright, not as the screen being flashed white.
	vec3 col = mix(alarm_color.rgb, hit_color.rgb, clamp(hit, 0.0, 1.0) * 0.5);
	float a = clamp(flood * mix(0.16, 0.38, tearing) + tear + grain, 0.0, 1.0);
	COLOR = vec4(col, a);
}
