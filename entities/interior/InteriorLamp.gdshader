shader_type canvas_item;

// The inside of a derelict is all but black (Interior): its art is drawn at `ambient`, lit a
// little within `lamp_radius` of the ship (`lamp_pos`, global px) up to `lamp_strength`.
// Lights (EmergencyLight, the artifact can) throw pools of their own colour (`lights`,
// `light_colors`). Nothing else lights it:
// the Sweep's rings, the console's screen and the lock lights are drawn over it at full
// strength.

uniform vec2 lamp_pos = vec2(-1.0e6, -1.0e6);
uniform float lamp_radius = 60.0;
uniform float lamp_strength = 0.45;
uniform float ambient = 0.08;
// Lights: xy global px, z radius, w how bright (unused ones are 0), and each one's colour.
uniform vec4 lights[12];
uniform vec3 light_colors[12];

varying vec2 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	float d = distance(world_pos, lamp_pos);
	float lamp = (1.0 - smoothstep(lamp_radius * 0.2, lamp_radius, d)) * lamp_strength;
	vec3 lit = vec3(max(ambient, lamp));
	for (int i = 0; i < 12; i++) {
		if (lights[i].w > 0.0) {
			float pool = 1.0 - smoothstep(lights[i].z * 0.15, lights[i].z, distance(world_pos, lights[i].xy));
			lit = max(lit, light_colors[i] * pool * lights[i].w);
		}
	}
	COLOR.rgb *= lit;
}
