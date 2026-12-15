shader_type canvas_item;

// The marks on MOSS's copy of the manual (ManualPen): its ink under the unlock's holographic
// film, turned down and slowed. What is drawn black stays black: it blanks the print under it.

#include "res://ui/holo.gdshaderinc"

uniform float film = 0.95;
uniform float pace = 0.4;

varying vec2 on_screen;

void vertex() {
	on_screen = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	float light = max(COLOR.r, max(COLOR.g, COLOR.b));
	COLOR.rgb = mix(COLOR.rgb, holo(on_screen, light, TIME * pace), film);
}
