// The holographic film, `light` strong at `px` (viewport px): pink, cyan and lemon turning slowly,
// a fine grid printed in it. On the UI's glass (UIGlow) and the manual's pen marks (ManualPen).
vec3 holo(vec2 px, float light, float time) {
	vec2 p = px / 210.0;
	float t = time * 1.6;
	float a = sin(p.x * 1.7 + t * 0.9 + sin(p.y * 2.1 - t * 0.6) * 1.3);
	float b = sin(p.y * 2.6 - t * 0.7 + a * 1.5);
	float s = (a + b + sin((p.x + p.y) * 1.3 + t * 0.5 + b * 1.2)) / 6.0 + 0.5;
	vec3 k = mix(vec3(1.0, 0.5, 0.86), vec3(0.42, 0.95, 1.0), smoothstep(0.25, 0.75, s));
	k = mix(k, vec3(1.0, 0.95, 0.55), pow(0.5 + 0.5 * sin(px.x * 0.012 - px.y * 0.02 + time * 1.4), 3.0));
	float grid = max(step(0.86, fract((px.x + px.y * 0.35) / 14.0)), step(0.86, fract((px.y - px.x * 0.2) / 14.0)));
	return k * light * (1.05 + grid * 0.6);
}
