extends Node

const MUSTARD = Color(0.910, 0.757, 0.439, 1.0)
const MUSTARD_FADED = Color(0.910, 0.757, 0.439, 0.4)
const MUSTARD_MEDIUM = Color(0.910, 0.757, 0.439, 0.3)
const MUSTARD_SUBTLE = Color(0.910, 0.757, 0.439, 0.15)
const MUSTARD_DIM = Color(0.910, 0.757, 0.439, 0.1)
const MUSTARD_DARK = Color(0.420, 0.353, 0.204, 1.0)
const MUSTARD_PALE = Color(0.722, 0.647, 0.478, 1.0)

const SPACE = Color(0.078, 0.075, 0.059, 1.0)
const SPACE_90 = Color(0.078, 0.075, 0.059, 0.9)
const SPACE_80 = Color(0.078, 0.075, 0.059, 0.8)
const NEBULA_HAZE = Color(0.180, 0.165, 0.125, 1.0)
const CREAM = Color(0.949, 0.910, 0.824, 1.0)
const CREAM_SOFT = Color(0.800, 0.765, 0.690, 1.0)

const HULL_DARK = Color(0.184, 0.173, 0.145, 1.0)
const HULL_MID = Color(0.290, 0.275, 0.231, 1.0)
const HULL_LIGHT = Color(0.580, 0.545, 0.451, 1.0)

const ORANGE = Color(0.788, 0.455, 0.227, 1.0)
const SAGE = Color(0.604, 0.682, 0.478, 1.0)
const RUST_RED = Color(0.859, 0.353, 0.235, 1.0)
const SIGNAL_GREEN = Color(0.494, 0.812, 0.455, 1.0)
const BLUE = Color(0.435, 0.722, 0.824, 1.0)
const BLUE_DARK = Color(0.173, 0.290, 0.333, 1.0)
const PURPLE = Color(0.710, 0.541, 0.878, 1.0)

const BLACK = SPACE
const BLACK_90 = SPACE_90
const BLACK_80 = SPACE_80
const YELLOW = Color(0.960, 0.867, 0.620, 1.0)
const CYAN = BLUE
const SKY_BLUE = Color(0.435, 0.722, 0.824, 0.5)
const WHITE_FADED = Color(0.949, 0.910, 0.824, 0.25)

const PRIMARY = MUSTARD
const PRIMARY_FADED = MUSTARD_FADED
const PRIMARY_MEDIUM = MUSTARD_MEDIUM
const PRIMARY_SUBTLE = MUSTARD_SUBTLE
const PRIMARY_DIM = MUSTARD_DARK
const PRIMARY_GHOST = MUSTARD_DIM

const UI_BACKGROUND = SPACE_90
const UI_BACKGROUND_LIGHT = SPACE_80
const UI_BACKGROUND_SOLID = SPACE
const UI_BORDER = MUSTARD
const MODAL_DIM = Color(SPACE, 0.75)

const TERM = Color(1.0, 0.659, 0.129, 1.0)
const TERM_HIGH = Color(1.0, 0.867, 0.522, 1.0)
const TERM_DIM = Color(0.663, 0.408, 0.059, 1.0)
const TERM_FAINT = Color(0.302, 0.188, 0.039, 1.0)
const TERM_GRID = Color(0.071, 0.047, 0.012, 1.0)
const TERM_BAR = Color(1.0, 0.714, 0.220, 1.0)
const TERM_BAR_PANEL = Color(0.851, 0.608, 0.188, 1.0)
const TERM_INK = Color(0.059, 0.047, 0.024, 1.0)
const TERM_SCENE = Color(0.478, 0.467, 0.439, 1.0)
const TERM_KEY = Color(0.400, 0.690, 1.0, 1.0)
const TERM_GLASS = Color(0.0, 0.0, 0.0, 1.0)

const HUD_RIM = Color(SPACE, 0.4)
const HUD_TEXT = YELLOW
const HUD_LABEL = Color(0.847, 0.706, 0.400, 1.0)
const HUD_NAME = Color(0.604, 0.478, 0.259, 1.0)
const HUD_TALK = Color(0.847, 0.788, 0.643, 1.0)
const HUD_CREDITS = MUSTARD
const HUD_EMPTY = Color(0.263, 0.208, 0.110, 0.8)
const HUD_FRAME = Color(0.522, 0.388, 0.196, 1.0)
const HUD_KEY = Color(0.161, 0.125, 0.063, 1.0)
const HUD_KEY_LIP = Color(0.322, 0.251, 0.122, 1.0)
const HUD_ZONE = Color(0.376, 0.451, 0.286, 1.0)
const HUD_ZONE_BEST = Color(0.733, 0.835, 0.557, 1.0)
const GAUGE_BATTERY = SAGE
const GAUGE_BOOST = Color(0.824, 0.478, 0.235, 1.0)
const GAUGE_ENGINE = HUD_LABEL

const SCOPE_RING = Color(HUD_FRAME, 0.22)
const SCOPE_RIM = Color(HUD_FRAME, 0.8)
const SCOPE_BEAM = YELLOW
const SCOPE_ECHO = MUSTARD
const SCOPE_FLASH = HUD_TEXT
const SCOPE_BODY = YELLOW
const SCOPE_HOME = HUD_TEXT

const TEXT = CREAM
const TEXT_SECONDARY = CREAM_SOFT
const TEXT_MUTED = HULL_LIGHT

const SUCCESS = SAGE
const DANGER = RUST_RED
const NAV = BLUE
const FRIENDLY = SAGE
const CARGO_ECHO = BLUE
const CELL = BLUE
const SOLAR_CELL = Color(0.179, 0.226, 0.230, 1.0)
const TITAN = PURPLE

const SPACE_BG = SPACE
const NEBULA = NEBULA_HAZE
const STAR = CREAM
const SUN = YELLOW
const MOON_ORBIT = MUSTARD_SUBTLE
const ORBIT = Color(0.435, 0.722, 0.824, 0.3)
const INDICATOR = BLUE
const PLANET_DEFAULT = ORANGE
const OUTLINE = WHITE_FADED
const EXPLOSION = ORANGE
const DEBRIS = HULL_MID

const ORE_ROCK = HULL_DARK
const ORE_ROCK_EDGE = HULL_MID
const ORE_ROCK_FACET = HULL_LIGHT
const ORE_FLECK = MUSTARD_PALE

const GEM_SHARD = MUSTARD_PALE
const GEM_GEM = MUSTARD
const GEM_CRYSTAL = CREAM
const GEM_ARTIFACT = PURPLE


static func hex(c: Color) -> String:
	return c.to_html(false)


static func bb(text: String, c: Color) -> String:
	return "[color=#%s]%s[/color]" % [c.to_html(false), text]

static func mix(base: Color, tint: Color, amount: float) -> Color:
	var c := base.lerp(tint, clampf(amount, 0.0, 1.0))
	c.a = base.a
	return c
