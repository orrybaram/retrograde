// The curved glass of a full-screen terminal, shared by the UI's shader and the world behind
// the dock's terminal, so both bend the same.

// Where on the flat picture the glass at `p` shows, both -1..1 from the centre. `amount` 0 is flat.
vec2 tube_bow(vec2 p, float amount) {
	return mix(p, vec2(p.x * (1.03 + 0.018 * p.y * p.y), p.y * (1.04 + 0.03 * p.x * p.x)), amount);
}
