shader_type canvas_item;

// The inside of a derelict is all but black: its art is drawn at `ambient`, lit a little
// within `lamp_radius` of the ship (`lamp_pos`, global px) up to `lamp_strength`, and lit
// full wherever a Sweep ring has just passed (SonarReveal; the deck only, `use_reveal`):
// `reveal` holds, per CELL of the interior, the time it was last lit, and it fades out over
// `reveal_fade` s after `reveal_hold` s, against `now`.

uniform vec2 lamp_pos = vec2(0.0, 0.0);
uniform float lamp_radius = 60.0;
uniform float lamp_strength = 0.45;
uniform float ambient = 0.08;
uniform sampler2D reveal : filter_linear, repeat_disable;
// The reveal grid's top-left (global px) and its size in px.
uniform vec2 reveal_origin = vec2(0.0, 0.0);
uniform vec2 reveal_size = vec2(1.0, 1.0);
uniform float now = 0.0;
uniform float reveal_hold = 0.15;
uniform float reveal_fade = 1.5;
// Off for the walls: a ring lights the deck, never the bulkheads themselves.
uniform bool use_reveal = true;

varying vec2 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	float d = distance(world_pos, lamp_pos);
	float lamp = (1.0 - smoothstep(lamp_radius * 0.2, lamp_radius, d)) * lamp_strength;
	vec2 uv = (world_pos - reveal_origin) / reveal_size;
	float seen = 0.0;
	if (use_reveal && uv.x >= 0.0 && uv.y >= 0.0 && uv.x <= 1.0 && uv.y <= 1.0) {
		float since = now - texture(reveal, uv).r;
		seen = 1.0 - clamp((since - reveal_hold) / reveal_fade, 0.0, 1.0);
	}
	float lit = max(ambient, max(lamp, seen));
	COLOR.rgb *= lit;
}
