shader_type canvas_item;

// The world behind the dock's terminal (AmberView.gd): the frame so far, in the terminal's
// amber, on the same bent glass with the same scanlines (tube.gdshaderinc, shared with UIGlow).
//
// Uniforms have no defaults: AmberView.gd pushes every one.

#include "res://ui/tube.gdshaderinc"

uniform sampler2D screen_tex: hint_screen_texture, repeat_disable, filter_linear;

uniform float amount: hint_range(0.0, 1.0);    // 0 the world as it is, 1 all phosphor
uniform float light: hint_range(0.0, 1.0);     // how bright the phosphor world is
uniform float bend: hint_range(0.0, 1.0);
uniform vec3 phosphor;                          // Colors.TERM
uniform float view_height;

const float LINES = 0.3;
const float LINE = 4.0;                         // viewport px, as UIGlow's tube_line

// How bright a color reads on a screen with one color of light, the darks lifted a little.
vec3 amber(vec3 c) {
	float lum = pow(dot(c, vec3(0.35, 0.5, 0.15)) * 1.5, 1.15);
	return phosphor * lum * 1.15 + vec3(0.25, 0.22, 0.1) * lum * lum;
}

void fragment() {
	vec2 p = tube_bow(SCREEN_UV * 2.0 - 1.0, amount * bend);
	vec2 at = p * 0.5 + 0.5;
	vec3 world = textureLod(screen_tex, at, 0.0).rgb;
	vec2 edge = (1.0 - abs(p)) * 0.5 * vec2(view_height * SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, view_height);
	float inside = smoothstep(0.0, 2.0, min(edge.x, edge.y));
	float wave = 0.5 - 0.5 * cos(6.28318 * at.y * view_height / LINE);
	vec3 ghost = amber(world) * light * inside * mix(1.0, wave * 1.35, LINES);
	COLOR = vec4(mix(world, min(ghost, vec3(1.0)), amount), 1.0);
}
