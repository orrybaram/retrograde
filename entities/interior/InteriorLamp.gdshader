shader_type canvas_item;

// The inside of a derelict is dark: its art is drawn at `ambient`, and lit up toward full
// within `lamp_radius` of the drone's lamp (`lamp_pos`, global px), with a warm tint.

uniform vec2 lamp_pos = vec2(0.0, 0.0);
uniform float lamp_radius = 70.0;
uniform float ambient = 0.22;
uniform vec4 lamp_tint : source_color = vec4(1.0, 0.93, 0.78, 1.0);

varying vec2 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	float d = distance(world_pos, lamp_pos);
	float lit = 1.0 - smoothstep(lamp_radius * 0.3, lamp_radius, d);
	vec3 dark = COLOR.rgb * ambient;
	vec3 bright = COLOR.rgb * lamp_tint.rgb;
	COLOR.rgb = mix(dark, bright, lit);
}
