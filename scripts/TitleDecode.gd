extends RefCounted
class_name TitleDecode

## How a title card's words come up, `t` seconds after the card starts (RevealCard): the kind
## line, then the name decoding a letter at a time out of scrambled glyphs, then the line
## under it typing in. Shared by the discovery reveal (DiscoveryReveal) and the first sight of
## a derelict (DerelictApproach). It names no other class, so either can use it without a
## class_name cycle.

## The kind line ("PLANET", "DERELICT") comes up this far in.
const KIND_DELAY := 0.25
## The name starts decoding this far in, one letter every 1/NAME_RATE seconds, each one
## cycling random glyphs for SCRAMBLE_TIME before it settles.
const NAME_DELAY := 0.45
const NAME_RATE := 14.0
const SCRAMBLE_TIME := 0.3
## How often a scrambling letter changes glyph.
const SCRAMBLE_ROLL := 0.05
const SCRAMBLE_GLYPHS := "ABCDEFGHJKLMNPQRSTUVWXYZ0123456789#%&*+=/<>"
## The line under the name types in from here, at TYPE_RATE characters a second.
const CHART_DELAY := 1.6
const TYPE_RATE := 40.0
## The card fades over this long once it is done with.
const FADE_TIME := 0.5


## Letters of the name that have begun to show `t` seconds in (settled or scrambling).
static func name_started(t: float, length: int) -> int:
	if t < NAME_DELAY:
		return 0
	return mini(length, int((t - NAME_DELAY) * NAME_RATE) + 1)


## Letters of the name that have settled `t` seconds in.
static func name_settled(t: float, length: int) -> int:
	return name_started(t - SCRAMBLE_TIME, length)


## The name as it reads `t` seconds in: settled letters, then the scrambling ones drawn
## from `rng`. Spaces settle at once.
static func name_at(text: String, t: float, rng: RandomNumberGenerator) -> String:
	var started := name_started(t, text.length())
	var settled := name_settled(t, text.length())
	var out := text.left(settled)
	for i in range(settled, started):
		var c := text[i]
		out += c if c == " " else SCRAMBLE_GLYPHS[rng.randi_range(0, SCRAMBLE_GLYPHS.length() - 1)]
	return out


## Characters of the line under the name typed `t` seconds in.
static func chart_typed(t: float, length: int) -> int:
	if t < CHART_DELAY:
		return 0
	return mini(length, int((t - CHART_DELAY) * TYPE_RATE))


## A glyph generator for the scramble `t` seconds in: a new draw off `rng` (an effect's own,
## never RNG.rng) every SCRAMBLE_ROLL, so the scramble flickers at a steady pace. `state` is
## the caller's [roll, seed], kept between frames.
static func glyphs(t: float, rng: RandomNumberGenerator, state: Array) -> RandomNumberGenerator:
	var roll := int(t / SCRAMBLE_ROLL)
	if state.size() < 2 or state[0] != roll:
		state.resize(2)
		state[0] = roll
		state[1] = rng.randi()
	var out := RandomNumberGenerator.new()
	out.seed = state[1]
	return out
