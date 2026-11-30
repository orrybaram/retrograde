shader_type canvas_item;

// The inside of a derelict is all but black (Interior): its art is drawn at `ambient`, lit a
// little within `lamp_radius` of the ship (`lamp_pos`, global px) up to `lamp_strength`.
// Nothing else lights it: the Sweep's rings, the console's screen and the lock lights are
// drawn over it at full strength.

uniform vec2 lamp_pos = vec2(-1.0e6, -1.0e6);
uniform float lamp_radius = 60.0;
uniform float lamp_strength = 0.45;
uniform float ambient = 0.08;

varying vec2 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	float d = distance(world_pos, lamp_pos);
	float lamp = (1.0 - smoothstep(lamp_radius * 0.2, lamp_radius, d)) * lamp_strength;
	COLOR.rgb *= max(ambient, lamp);
}
