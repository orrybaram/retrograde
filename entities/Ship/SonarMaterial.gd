extends Resource
class_name SonarMaterial

## What a Sweep ring does inside something (SonarSurface): how much of its reach it loses
## there, how fast it goes, and how the surface answers. A ring is a set of rays
## (SonarPulse); each pays for every px it crosses in "effective distance", and dies when
## that runs out. Open space costs 1 per px.

## Extra reach lost per px crossed, on top of the 1/speed it costs to cross it. INF is a
## solid: the ray's amplitude drops to 0 inside, though the ray keeps going (so the shadow
## behind can fill back in from its open neighbours).
@export var density := 0.0
## How fast the ring moves inside, as a share of open space (finite materials only).
@export var speed := 1.0
## Whether a hard hit throws a faint reflected arc back.
@export var echo := false
## Whether the outline wants to know where rings touched it (SonarSurface.touched).
@export var reactive := false
## Whether a touch is answered with the found trace.
@export var discoverable := false

## Solid hull plate: the station, wrecks.
static var PLATE := make(INF, 1.0, true)
## Rock: drains reach, so only a strong ring gets through. (Nothing in the world carries
## it yet: debris is too small to shape a ring.)
static var ROCK := make(3.0, 0.8, true)
## A Body's ground: solid.
static var PLANET := make(INF, 1.0, true)
## A derelict's inner walls (Interior): solid plate that glows where a ring touches it
## (SonarGlow), since inside the dark that is all the drone sees of them. No reflected arcs:
## in a corridor they would cross the walls opposite.
static var BULKHEAD := make(INF, 1.0, false, true)

## A grate in a derelict's wall (Interior): a ring goes through, but every px of it costs
## GRATE_DENSITY more of the ring's reach (5.5 px of reach per px crossed in all). From the
## prototype's rule (a grate tile takes 0.3 of a ring's amplitude, divided by its strength, and
## a lock needs 0.3 left after the fade over the last 30 % of reach): a tile taking 0.3 of a
## tap's reach is 3.5, and the hearing margin on top makes it 4.5. So a tap gets through one
## tile (Interior.TILE) from the corridor in front of it and dies in three; through three, a
## ring of strength 1.3 to 1.5 (by how far back in the corridor) gets there. Nothing spreads
## sideways inside it (SonarRing._diffuse). Solid to the drone (its body is on the interior
## layer); no reflected arcs; it glows where a ring crosses it (Interior: in mustard). A grate
## takes reach, not amplitude: what gets through is heard (SonarRing.FIND) wherever it reaches.
const GRATE_DENSITY := 4.5
static var GRATE := make(GRATE_DENSITY, 1.0, false, true)
## A lock behind a grate (GrateLock): solid, and it shows where a ring touched it.
static var LOCK := make(INF, 1.0, false, true)

static func make(density_value: float, speed_value: float, echoes: bool, reacts := false) -> SonarMaterial:
	var m := SonarMaterial.new()
	m.density = density_value
	m.speed = speed_value
	m.echo = echoes
	m.reactive = reacts
	return m

func is_solid() -> bool:
	return is_inf(density)

## Effective distance a ray pays per px crossed inside.
func cost() -> float:
	if is_solid():
		return 1.0
	return 1.0 / maxf(speed, 0.01) + density
