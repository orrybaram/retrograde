shader_type canvas_item;

// The artifact can tearing like a bad signal (ArtifactTear): what is already on screen under
// this rect, cut into thin horizontal bands, some of them shoved sideways. `amount` 0 shows
// nothing; `seed` changes which bands go and how far.

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform float amount = 0.0;
uniform float seed = 0.0;
// The furthest a band moves (screen px) at full amount.
uniform float reach = 12.0;

float rand(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	// Bands 2 to 6 px tall: a coarse row picks its own height
	float coarse = floor(FRAGCOORD.y / 6.0);
	float tall = 2.0 + floor(rand(vec2(coarse, seed)) * 5.0);
	float band = floor(FRAGCOORD.y / tall) + coarse * 7.0;
	float pick = rand(vec2(band, seed + 1.7));
	if (amount <= 0.0 || pick > 0.3) {
		discard;
	}
	float push = (rand(vec2(band, seed + 3.1)) * 2.0 - 1.0) * reach * amount;
	COLOR = texture(screen_tex, SCREEN_UV + vec2(round(push) * SCREEN_PIXEL_SIZE.x, 0.0));
}
