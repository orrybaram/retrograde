extends Resource
class_name CrewRoute

@export var callsign := ""
@export var berth := Vector2.ZERO
@export var berth_facing := PI / 2.0
@export var exit_distance := 140.0
@export var field := Vector2(3000.0, 0.0)
@export var via: PackedVector2Array = PackedVector2Array()
@export var snap_radius := 900.0
@export var hover_distance := 46.0
@export var speed := 190.0
@export var cut_time := 14.0
@export var dock_time := 10.0
@export var start_delay := 0.0
@export var runs := 0
@export var haul := 0

@export_group("Escort")
@export var escort := false
@export var escort_start_line := ""
@export var escort_arrive_line := ""
@export var sight_lines: Array[StringName] = []
@export var sight_key: StringName = &""
@export var lesson: StringName = &""
@export var escort_lag_line := ""
@export var flank := false


func escort_key() -> StringName:
	var key := "crew_escort_%s" % callsign.to_lower()
	return StringName(key if lesson == &"" or lesson == &"cut" else "%s_%s" % [key, lesson])


static func make(who: String, berth_at: Vector2, facing: float, field_at: Vector2) -> CrewRoute:
	var r := CrewRoute.new()
	r.callsign = who
	r.berth = berth_at
	r.berth_facing = facing
	r.field = field_at
	return r


static func frame_for(station_pos: Vector2, planet_pos: Vector2) -> Transform2D:
	var x := (planet_pos - station_pos)
	var angle := x.angle() if x.length_squared() > 0.01 else 0.0
	return Transform2D(angle, station_pos)
