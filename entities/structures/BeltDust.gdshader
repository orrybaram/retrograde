shader_type canvas_item;

// The belt's dust: a clear pocket round the ship that shrinks with depth.
uniform vec2 centre;
uniform vec2 ship;
uniform float inner = 195000.0;
uniform float outer = 211000.0;
uniform float clock = 0.0;
uniform vec4 dark : source_color;
uniform vec4 pale : source_color;

const float CELL = 4.0;
const float STEPS = 7.0;
const vec2 POCKET = vec2(760.0, 210.0);

varying vec2 local;

float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1030));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)), f.x), f.y);
}

float cloud(vec2 p) {
	return noise(p) * 0.5 + noise(p * 2.1 + 7.0) * 0.3 + noise(p * 4.3 + 3.0) * 0.2;
}

void vertex() {
	local = VERTEX;
}

void fragment() {
	vec2 at = floor((centre + local) / CELL) * CELL + CELL * 0.5;
	float depth = (outer - length(at)) / (outer - inner);
	float thick = smoothstep(0.0, 0.42, depth) * (1.0 - smoothstep(0.58, 1.0, depth));
	vec2 drift = at * 0.0026 + vec2(clock * 0.012, clock * 0.004);
	float shape = cloud(drift);
	float pocket = mix(POCKET.x, POCKET.y, smoothstep(0.0, 0.9, thick));
	float far = distance(at, ship) + (shape - 0.5) * pocket * 0.9;
	float a = smoothstep(pocket * 0.55, pocket * 1.5, far) * smoothstep(0.0, 0.3, thick) * 0.97
		+ smoothstep(0.5, 0.7, shape) * thick * 0.18;
	a = floor(clamp(a, 0.0, 1.0) * STEPS + 0.5) / STEPS;
	float tone = floor(cloud(drift * 1.9 + 4.0) * 5.0) / 4.0;
	COLOR = vec4(mix(dark.rgb, pale.rgb, tone), a * 0.98);
}
