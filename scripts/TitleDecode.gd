extends RefCounted
# Must not name any other class (class cycle).
class_name TitleDecode

const KIND_DELAY := 0.25
const NAME_DELAY := 0.45
const NAME_RATE := 14.0
const SCRAMBLE_TIME := 0.3
const SCRAMBLE_ROLL := 0.05
const SCRAMBLE_GLYPHS := "ABCDEFGHJKLMNPQRSTUVWXYZ0123456789#%&*+=/<>"
const CHART_DELAY := 1.6
const TYPE_RATE := 40.0
const FADE_TIME := 0.5


static func name_started(t: float, length: int) -> int:
	if t < NAME_DELAY:
		return 0
	return mini(length, int((t - NAME_DELAY) * NAME_RATE) + 1)


static func name_settled(t: float, length: int) -> int:
	return name_started(t - SCRAMBLE_TIME, length)


static func name_at(text: String, t: float, rng: RandomNumberGenerator) -> String:
	var started := name_started(t, text.length())
	var settled := name_settled(t, text.length())
	var out := text.left(settled)
	for i in range(settled, started):
		var c := text[i]
		out += c if c == " " else SCRAMBLE_GLYPHS[rng.randi_range(0, SCRAMBLE_GLYPHS.length() - 1)]
	return out


static func chart_typed(t: float, length: int) -> int:
	if t < CHART_DELAY:
		return 0
	return mini(length, int((t - CHART_DELAY) * TYPE_RATE))


static func glyphs(t: float, rng: RandomNumberGenerator, state: Array) -> RandomNumberGenerator:
	var roll := int(t / SCRAMBLE_ROLL)
	if state.size() < 2 or state[0] != roll:
		state.resize(2)
		state[0] = roll
		state[1] = rng.randi()
	var out := RandomNumberGenerator.new()
	out.seed = state[1]
	return out
