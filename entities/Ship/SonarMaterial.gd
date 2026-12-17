extends Resource
class_name SonarMaterial

@export var density := 0.0
@export var speed := 1.0
@export var echo := false
@export var reactive := false
@export var discoverable := false

static var PLATE := make(INF, 1.0, true)
static var ROCK := make(3.0, 0.8, true)
static var PLANET := make(INF, 1.0, true)
static var BULKHEAD := make(INF, 1.0, false)

const GRATE_DENSITY := 2.0
static var GRATE := make(GRATE_DENSITY, 1.0, false, true)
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

func cost() -> float:
	if is_solid():
		return 1.0
	return 1.0 / maxf(speed, 0.01) + density
