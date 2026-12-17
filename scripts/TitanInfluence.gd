class_name TitanInfluence

const MODULES := 5

const MAX_BASELINE_GLITCH := 0.3

const BLINK_SEC := 0.2
const BLINK_TEAR_PX := 5.0
const BLINK_FLICKER_MIN := 0.2
const BLINK_ROT := 0.4

const BLINK_GAP_FIRST := 12.0
const BLINK_GAP_FULL := 2.5

const BLINK_GAP_SPREAD := 0.4

const FACE_MIN_INFLUENCE := 3

const FACE_FLASH_CHANCE := 0.5

const FACE_FLASH_SEC := 0.05

static func baseline_glitch(influence: int) -> float:
	return MAX_BASELINE_GLITCH * clampf(float(influence) / float(MODULES), 0.0, 1.0)

static func blink_gap(influence: int) -> float:
	if influence <= 0:
		return INF
	var t := clampf(float(influence - 1) / float(MODULES - 1), 0.0, 1.0)
	return lerpf(BLINK_GAP_FIRST, BLINK_GAP_FULL, t)

static func bleeds_into_the_guide(influence: int) -> bool:
	return influence >= FACE_MIN_INFLUENCE

static func flashes_titan_face(influence: int, rng: RandomNumberGenerator) -> bool:
	return bleeds_into_the_guide(influence) and rng.randf() < FACE_FLASH_CHANCE
