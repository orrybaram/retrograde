shader_type canvas_item;

// The UI's own look, on the CanvasGroup that holds every panel (UIGlow.gd): the screen
// texture here is just the UI drawn onto transparent, with no world to bleed in. Bloom
// is read off the group's premultiplied buffer, so empty space adds nothing and thin
// text blooms softer than a solid bar.
//
// Uniforms without defaults are pushed by UIGlow.gd.

#include "res://scenes/bloom.gdshaderinc"
#include "res://ui/tube.gdshaderinc"

uniform sampler2D screen_tex: hint_screen_texture, repeat_disable, filter_linear_mipmap;

uniform float strength;
uniform float threshold = 0.2;          // how bright before it blooms
uniform int levels;                     // mip levels summed: more reaches further

// The flight display (no terminal up) is light thrown on the canopy, and its letters are so
// thin they all but vanish once blurred. So its halo has a steep gain and a low ceiling: a
// line of text reaches HUD_HALO as surely as a solid bar does, and a bar goes no further.
// The curve starts slow, so faint lines (the scope's rings) don't fog.
uniform float hud_strength;             // of HUD_HALO
// The dial is a ring of solid light round more rings, so their halos pile up into a fog over
// the whole scope. It glows by its own amount inside this circle.
uniform float scope_strength;           // of HUD_HALO
uniform vec2 scope_center;              // viewport px
uniform float scope_radius = 0.0;       // viewport px; 0 with no dial up
const float SCOPE_FEATHER = 24.0;
const float HUD_HALO = 0.4;
const float HUD_GAIN = 4.0;

// The boot screen's rolling band, on every UI surface: a faint strip of light creeping
// down the glass. Only where the UI drew, so the world under it doesn't get one, and
// only on surfaces: the dim behind a modal doesn't, the modal's panel does.
uniform vec3 band_color;                // Colors.PRIMARY
uniform float band_alpha = 0.012;
uniform float band_height = 90.0;       // viewport px
uniform float band_speed = 140.0;       // viewport px a second
uniform float view_height;
uniform float band_min_alpha;           // just over Colors.MODAL_DIM's

// A tired tube: now and then a thin strip of rows slips sideways for a moment, its red
// and blue pulling apart. Rises steeply: 0.2 is a couple of small tears a second, 1 is
// dozens of wide ones, the set close to dying.
uniform float glitch: hint_range(0.0, 1.0);
const float GLITCH_HZ = 12.0;           // how often the dice are rolled
const float GLITCH_SLOTS = 4.0;         // tears that can be live at once

// The glass of a full-screen terminal (TerminalScreen), 0 with none up and 1 with one: the
// picture bows, ends at a dark edge, and shows its scanlines. UIGlow.gd fades it in.
uniform float tube: hint_range(0.0, 1.0) = 0.0;
uniform float bend: hint_range(0.0, 1.0) = 1.0;    // how much of the bow the glass has: 0 is flat
// The dock's terminal is light on a glass the world still shows through (AmberView), so at 1
// the black behind the text covers nothing: only what is lit does.
uniform float through: hint_range(0.0, 1.0) = 0.0;
uniform vec3 phosphor;                  // Colors.TERM: the faint light of an empty screen
uniform float tube_scanlines = 0.3;
uniform float tube_line = 4.0;          // viewport px a line: two rows of the font at 40 px
const float RASTER = 0.028;
const float TUBE_GLOW = 0.3;            // of `strength`: so much solid light needs less

// A holographic film over what is lit: pink, cyan and lemon turning slowly, a fine grid
// printed in it. UnlockShow says where (UIGlow.film); 0 and it costs nothing.
uniform float film = 0.0;               // how much of the light takes its colour
uniform float film_time = 0.0;
uniform vec4 film_spots[32];            // left, top, right, bottom, viewport px
uniform float film_heat[32];            // of `film`, in each
uniform vec4 film_sweeps[2];            // x, y, how far its edge has got, how much behind it
uniform vec4 film_name;                 // the page's name, which takes it at full strength...
uniform float film_title = 0.0;         // ...this much of it...
uniform float film_dim = 0.0;           // ...and the rest of the screen steps back

vec3 holo(vec2 px, float light) {
	vec2 p = px / 210.0;
	float t = film_time * 1.6;
	float a = sin(p.x * 1.7 + t * 0.9 + sin(p.y * 2.1 - t * 0.6) * 1.3);
	float b = sin(p.y * 2.6 - t * 0.7 + a * 1.5);
	float s = (a + b + sin((p.x + p.y) * 1.3 + t * 0.5 + b * 1.2)) / 6.0 + 0.5;
	vec3 k = mix(vec3(1.0, 0.5, 0.86), vec3(0.42, 0.95, 1.0), smoothstep(0.25, 0.75, s));
	k = mix(k, vec3(1.0, 0.95, 0.55), pow(0.5 + 0.5 * sin(px.x * 0.012 - px.y * 0.02 + film_time * 1.4), 3.0));
	float grid = max(step(0.86, fract((px.x + px.y * 0.35) / 14.0)), step(0.86, fract((px.y - px.x * 0.2) / 14.0)));
	return k * light * (1.05 + grid * 0.6);
}

// How far `px` is outside `box`, 0 within it.
float outside(vec2 px, vec4 box) {
	return length(max(max(box.xy - px, px - box.zw), vec2(0.0)));
}

float film_at(vec2 px) {
	float amount = 0.0;
	for (int i = 0; i < 32; i++) {
		if (film_heat[i] > 0.0) {
			amount = max(amount, film_heat[i] * (1.0 - smoothstep(0.0, 6.0, outside(px, film_spots[i]))));
		}
	}
	for (int i = 0; i < 2; i++) {
		if (film_sweeps[i].z > 0.0) {
			amount = max(amount, film_sweeps[i].w * (1.0 - smoothstep(-30.0, 30.0, distance(px, film_sweeps[i].xy) - film_sweeps[i].z)));
		}
	}
	return amount * film;
}

float hash(float n) {
	return fract(sin(n * 12.9898) * 43758.5453);
}

// How far this row slips this tick, in viewport px; 0 for a clean row.
float tear(float y) {
	float shift = 0.0;
	for (float s = 0.0; s < GLITCH_SLOTS; s++) {
		float t = floor(TIME * GLITCH_HZ) * GLITCH_SLOTS + s;
		if (hash(t) < 0.9 * glitch * glitch) {
			float top = hash(t + 0.31) * view_height;
			float height = 2.0 + hash(t + 0.57) * (8.0 + glitch * 24.0);
			if (y >= top && y < top + height) {
				shift = (hash(t + 0.83) - 0.5) * 2.0 * (2.0 + glitch * 14.0);
			}
		}
	}
	return shift;
}

void fragment() {
	vec2 texel = SCREEN_PIXEL_SIZE;
	// Viewport px to UV across: the width in viewport px is the height times the aspect.
	float px_x = texel.x / (view_height * texel.y);
	vec2 p = tube_bow(SCREEN_UV * 2.0 - 1.0, tube * bend);
	vec2 at = p * 0.5 + 0.5;
	float shift = tear(at.y * view_height);
	vec2 uv = at + vec2(shift * px_x, 0.0);
	vec4 c = textureLod(screen_tex, uv, 0.0);
	if (shift != 0.0) {
		vec2 split = vec2((1.0 + glitch * 2.0) * px_x, 0.0);
		c.r = textureLod(screen_tex, uv + split, 0.0).r;
		c.b = textureLod(screen_tex, uv - split, 0.0).b;
	}

	// Inside the glass, with a soft edge two pixels wide.
	vec2 edge = (1.0 - abs(p)) * 0.5 * vec2(1.0 / px_x, view_height);
	float inside = mix(1.0, smoothstep(0.0, 2.0, min(edge.x, edge.y)), tube);
	c *= inside;

	vec3 g = mip_bloom(screen_tex, at, texel, levels, mix(0.0, threshold, tube)) / 2.0;
	float light = max(g.r, max(g.g, g.b));
	vec2 from_scope = SCREEN_UV * vec2(1.0 / px_x, view_height) - scope_center;
	float on_scope = 1.0 - smoothstep(scope_radius, scope_radius + SCOPE_FEATHER, length(from_scope));
	on_scope *= step(0.5, scope_radius);
	vec3 halo = g / max(light, 0.0001) * HUD_HALO * mix(hud_strength, scope_strength, on_scope) * (1.0 - exp(-pow(light * HUD_GAIN, 1.5)));
	halo *= 1.0 - 0.85 * max(c.r, max(c.g, c.b));  // round the light, not on it: the dial stays dim
	g = mix(halo, g * strength * TUBE_GLOW, tube);

	if (film > 0.0) {
		vec2 px = at * vec2(1.0 / px_x, view_height);
		float off_name = smoothstep(0.0, 14.0, outside(px, film_name));
		float on = max(film_at(px), film_title * (1.0 - off_name));
		float lit = max(c.r, max(c.g, c.b));
		c.rgb = mix(c.rgb, holo(px, lit), on);
		g = mix(g, holo(px, max(g.r, max(g.g, g.b))), on) * (1.0 + 1.6 * on);
		float back = 1.0 - film_dim * off_name;
		c.rgb *= back;
		g *= back;
	}

	if (tube > 0.0) {
		// The glow dies off quickly past the edge of the picture.
		vec2 past = max(abs(p) - 1.0, 0.0);
		g *= mix(1.0, exp(-60.0 * max(past.x, past.y)), tube);
		float lum = max(c.r, max(c.g, c.b));
		float wave = 0.5 - 0.5 * cos(6.28318 * at.y * view_height / tube_line);
		c.rgb += phosphor * RASTER * inside * tube;
		c.rgb *= mix(1.0, wave * 1.35, tube_scanlines * (1.0 - 0.35 * lum) * tube);
		c.rgb *= 1.0 - 0.22 * tube * bend * smoothstep(0.6, 1.5, dot(p, p) * 0.75);
		c.a = max(c.a, tube);
		c.a = mix(c.a, clamp(max(c.r, max(c.g, c.b)), 0.0, 1.0), through);
	}

	// Glow lands on the text and spills past it into empty space, where it brings its
	// own coverage. Back out of premultiplied for COLOR.
	vec3 rgb = c.rgb + g;
	float a = clamp(c.a + max(g.r, max(g.g, g.b)) * (1.0 - c.a), 0.0, 1.0);
	rgb = min(rgb / max(a, 0.0001), vec3(1.0));

	float y = SCREEN_UV.y * view_height;
	float roll = mod(TIME * band_speed, view_height + band_height) - band_height;
	if (y >= roll && y < roll + band_height) {
		float surface = (1.0 - tube) * smoothstep(band_min_alpha - 0.02, band_min_alpha, c.a);
		rgb = mix(rgb, band_color, band_alpha * surface);
	}
	COLOR = vec4(rgb, a);
}
