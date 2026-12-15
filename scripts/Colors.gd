extends Node
## Global color palette ("Violet Signal") for consistent theming across the project.
## Access colors as Colors.PRIMARY, Colors.SPACE_BG, etc. Never hardcode color values.
##
## Palette rules:
## - The menus are one amber terminal (TERM). Faded mustard (PRIMARY) is its color out in
##   the world. The flight display shares the terminal's font but not its amber: each thing
##   on it has a color of its own (HUD_*, SCOPE_*).
## - The world is warm: olive-black space, khaki/umber hulls, dusty orange planets.
## - BLUE is navigation (minimap, waypoints, orbits), and the ship's running lights (CELL).
## - PURPLE is reserved for the Titan and Artifacts. Don't use it as decoration.

# =============================================================================
# BASE COLOR DEFINITIONS
# =============================================================================
const MUSTARD = Color(0.910, 0.757, 0.439, 1.0)          # #E8C170
const MUSTARD_FADED = Color(0.910, 0.757, 0.439, 0.4)
const MUSTARD_MEDIUM = Color(0.910, 0.757, 0.439, 0.3)
const MUSTARD_SUBTLE = Color(0.910, 0.757, 0.439, 0.15)
const MUSTARD_DIM = Color(0.910, 0.757, 0.439, 0.1)
const MUSTARD_DARK = Color(0.420, 0.353, 0.204, 1.0)     # #6B5A34
const MUSTARD_PALE = Color(0.722, 0.647, 0.478, 1.0)     # #B8A57A

const SPACE = Color(0.078, 0.075, 0.059, 1.0)            # #14130F olive-black
const SPACE_90 = Color(0.078, 0.075, 0.059, 0.9)
const SPACE_80 = Color(0.078, 0.075, 0.059, 0.8)
const NEBULA_HAZE = Color(0.180, 0.165, 0.125, 1.0)      # #2E2A20
const CREAM = Color(0.949, 0.910, 0.824, 1.0)            # #F2E8D2
const CREAM_SOFT = Color(0.800, 0.765, 0.690, 1.0)       # #CCC3B0

const HULL_DARK = Color(0.184, 0.173, 0.145, 1.0)        # #2F2C25
const HULL_MID = Color(0.290, 0.275, 0.231, 1.0)         # #4A463B
const HULL_LIGHT = Color(0.580, 0.545, 0.451, 1.0)       # #948B73

const ORANGE = Color(0.788, 0.455, 0.227, 1.0)           # #C9743A dusty orange
const SAGE = Color(0.604, 0.682, 0.478, 1.0)             # #9AAE7A
const RUST_RED = Color(0.859, 0.353, 0.235, 1.0)         # #DB5A3C
const SIGNAL_GREEN = Color(0.494, 0.812, 0.455, 1.0)     # #7ECF74 a lamp gone to "go"
const BLUE = Color(0.435, 0.722, 0.824, 1.0)             # #6FB8D2
const BLUE_DARK = Color(0.173, 0.290, 0.333, 1.0)        # #2C4A55
const PURPLE = Color(0.710, 0.541, 0.878, 1.0)           # #B58AE0

# Legacy names kept so older code keeps working. Prefer semantic names below.
const BLACK = SPACE
const BLACK_90 = SPACE_90
const BLACK_80 = SPACE_80
const YELLOW = Color(0.960, 0.867, 0.620, 1.0)           # #F5DD9E warm sun
const CYAN = BLUE
const SKY_BLUE = Color(0.435, 0.722, 0.824, 0.5)
const WHITE_FADED = Color(0.949, 0.910, 0.824, 0.25)

# =============================================================================
# SEMANTIC COLOR ASSIGNMENTS
# =============================================================================

# --- UI Theme Colors ---
const PRIMARY = MUSTARD
const PRIMARY_FADED = MUSTARD_FADED
const PRIMARY_MEDIUM = MUSTARD_MEDIUM
const PRIMARY_SUBTLE = MUSTARD_SUBTLE
const PRIMARY_DIM = MUSTARD_DARK       # Unavailable rows, empty bar segments
const PRIMARY_GHOST = MUSTARD_DIM

const UI_BACKGROUND = SPACE_90
const UI_BACKGROUND_LIGHT = SPACE_80
const UI_BACKGROUND_SOLID = SPACE
const UI_BORDER = MUSTARD
## The dim behind a modal. No backdrop goes more opaque: UIGlow's rolling band keys off
## this to land on a modal's panel and not on the dim around it.
const MODAL_DIM = Color(SPACE, 0.75)

# --- Terminal menus (TerminalScreen and the panels in its font) ---
## One phosphor at four strengths, and two colors more in a talk (TERM_SCENE, TERM_KEY). The
## menus only: the world keeps PRIMARY.
const TERM = Color(1.0, 0.659, 0.129, 1.0)             # #FFA821 running text
const TERM_HIGH = Color(1.0, 0.867, 0.522, 1.0)        # #FFDD85 what to read first
const TERM_DIM = Color(0.663, 0.408, 0.059, 1.0)       # #A9680F labels, keys, out of reach
const TERM_FAINT = Color(0.302, 0.188, 0.039, 1.0)     # #4D300A empty gauge, work not begun
const TERM_GRID = Color(0.071, 0.047, 0.012, 1.0)      # #120C03 the grid behind a drawing, only just there
const TERM_BAR = Color(1.0, 0.714, 0.220, 1.0)         # #FFB638 a solid bar
const TERM_BAR_PANEL = Color(0.851, 0.608, 0.188, 1.0)   # #D99B30 the same, on a panel over the game: no glass, so more glow
const TERM_INK = Color(0.059, 0.047, 0.024, 1.0)       # #0F0C06 text on a bar, and a panel's ground
const TERM_SCENE = Color(0.478, 0.467, 0.439, 1.0)     # #7A7770 the scene round a talk: dim gray, so the words said stand out
const TERM_KEY = Color(0.400, 0.690, 1.0, 1.0)         # #66B0FF a word that matters in a talk, in bold
const TERM_GLASS = Color(0.0, 0.0, 0.0, 1.0)

# --- Flight display ---
## Station paint: gold words in a bronze frame, so the dial and the amber menus read as one
## machine. Green is the ship's own (battery), orange its boost, yellow the scope's sweep and its
## planets, blue is places.
const HUD_RIM = Color(SPACE, 0.4)                      # round text thrown on the canopy: a shade, not a cut-out
const HUD_TEXT = YELLOW                                # what to do now: prompts
const HUD_LABEL = Color(0.847, 0.706, 0.400, 1.0)      # #D8B466 the day, keys, meter names
const HUD_NAME = Color(0.604, 0.478, 0.259, 1.0)       # #9A7A42 a gauge's name, a faint mark
const HUD_TALK = Color(0.847, 0.788, 0.643, 1.0)       # #D8C9A4 crew talk
const HUD_CREDITS = MUSTARD
const HUD_EMPTY = Color(0.263, 0.208, 0.110, 0.8)      # #43351C an unlit block, a meter's track
const HUD_FRAME = Color(0.522, 0.388, 0.196, 1.0)      # #856332 round a meter and the dial
const HUD_KEY = Color(0.161, 0.125, 0.063, 1.0)        # #292010 the block a key sits on
const HUD_KEY_LIP = Color(0.322, 0.251, 0.122, 1.0)    # #52401F and its lip
const HUD_ZONE = Color(0.376, 0.451, 0.286, 1.0)       # #607349 sage, dark: where a timed release counts
const HUD_ZONE_BEST = Color(0.733, 0.835, 0.557, 1.0)  # #BBD58E and where it counts most
const GAUGE_BATTERY = SAGE
const GAUGE_BOOST = Color(0.824, 0.478, 0.235, 1.0)    # #D27A3C orange, short of DANGER's red
const GAUGE_ENGINE = HUD_LABEL

# --- The scope (Minimap) ---
const SCOPE_RING = Color(HUD_FRAME, 0.22)
const SCOPE_RIM = Color(HUD_FRAME, 0.8)
const SCOPE_BEAM = YELLOW                              # the sweep and its trail
const SCOPE_ECHO = MUSTARD                             # scrap, debris, anything unnamed
const SCOPE_FLASH = HUD_TEXT                           # an echo as the beam crosses it
const SCOPE_BODY = YELLOW                              # a planet, drawn as the chart draws it
const SCOPE_HOME = HUD_TEXT                            # the station, and the ship itself

const TEXT = CREAM
const TEXT_SECONDARY = CREAM_SOFT
const TEXT_MUTED = HULL_LIGHT

const SUCCESS = SAGE
const DANGER = RUST_RED
const NAV = BLUE
## Friendly ships (SRV-7's crew) on the scope.
const FRIENDLY = SAGE
## Loose cargo and important finds (SRV-7's Sections) on the scope: they stand out from
## the mustard junk, so the pilot can pick what to fly to.
const CARGO_ECHO = BLUE
## The Aux cell's gauge (CellGauge): lit blocks, and the empty ones and the resting bolt.
const CELL = BLUE
## A solar panel's cells, on SRV-7 and TALLOW alike: hull dark gone a little toward BLUE_DARK.
const SOLAR_CELL = Color(0.179, 0.226, 0.230, 1.0)     # #2E3A3B
const TITAN = PURPLE

# --- World Colors ---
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

# --- Ore seams (rock buried in the crust, broken apart to find gems) ---
## These are the neutral tones of rock; a seam mixes them with the color of the crust it
## sits in (see OreDeposit.crust_tone) so it reads as part of its own planet.
const ORE_ROCK = HULL_DARK        # the body of a buried chunk
const ORE_ROCK_EDGE = HULL_MID    # its rim
const ORE_ROCK_FACET = HULL_LIGHT # cleave lines across a chunk
const ORE_FLECK = MUSTARD_PALE    # mineral speckle, the hint of gems inside

# --- Gem tiers (currency) ---
const GEM_SHARD = MUSTARD_PALE
const GEM_GEM = MUSTARD
const GEM_CRYSTAL = CREAM
const GEM_ARTIFACT = PURPLE


## Hex string for BBCode, e.g. "[color=#%s]" % Colors.hex(Colors.PRIMARY)
static func hex(c: Color) -> String:
	return c.to_html(false)


## Wraps text in a BBCode color tag.
static func bb(text: String, c: Color) -> String:
	return "[color=#%s]%s[/color]" % [c.to_html(false), text]

## Mixes `base` toward `tint` by `amount` (0 = untouched, 1 = the tint), keeping
## `base`'s alpha - for shading a palette color with the color of what surrounds it.
static func mix(base: Color, tint: Color, amount: float) -> Color:
	var c := base.lerp(tint, clampf(amount, 0.0, 1.0))
	c.a = base.a
	return c
