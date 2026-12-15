shader_type canvas_item;

// A manual drawing still under its bars, coming away from the clean one beneath it
// (UnlockShow.FigureCover). Each half opens in cells, from its own middle outwards, the edge
// ragged and a white fleck in each cell as it goes.

uniform vec2 room;          // the drawing's size, px
uniform vec2 middle_top;
uniform vec2 middle_foot;
uniform float split;        // px down to where the second half starts
uniform vec2 since;         // seconds since each half started to open
uniform vec3 lit;           // Colors.TERM_HIGH
const float CELL = 13.0;
const float SPEED = 1100.0; // px a second
const float RAGGED = 0.13;  // seconds
const float FLECK = 0.05;
const float WARN = 0.12;    // the bars brighten for this long before

void fragment() {
	vec2 px = UV * room;
	bool top = px.y < split;
	vec2 middle = top ? middle_top : middle_foot;
	float t = top ? since.x : since.y;
	vec2 cell = floor(px / CELL);
	float dice = fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
	float gone = t - distance(cell * CELL, middle) / SPEED - dice * RAGGED;
	vec4 c = texture(TEXTURE, UV);
	float light = max(c.r, max(c.g, c.b));
	c.rgb = mix(c.rgb, lit, 0.5 * clamp(1.0 + t / WARN, 0.0, 1.0) * step(0.3, light));
	if (gone >= 0.0) {
		vec2 in_cell = px - cell * CELL;
		bool fleck = gone < FLECK && all(greaterThan(in_cell, vec2(3.0))) && all(lessThan(in_cell, vec2(10.0)));
		c = fleck ? vec4(1.0, 0.965, 0.87, 1.0) : vec4(0.0);
	}
	COLOR = c;
}
