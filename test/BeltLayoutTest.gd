extends GdUnitTestSuite

const CELL := 20.0
const HULL := 14.0

var _layout := BeltLayout.new()


func _fill(from: float, to: float) -> float:
	var rock := 0.0
	var space := 0.0
	for i in _layout.lanes.size():
		var lane := _layout.lanes[i]
		if lane.depth < from or lane.depth > to:
			continue
		space += 20.0 * lane.step * lane.mid * lane.height
		for c in 20:
			for data in _layout.chunk(i, c):
				rock += PI * data.reach * data.reach
	return rock / space


func test_the_rocks_thicken_toward_the_middle_and_thin_out_again() -> void:
	var middle := _fill(0.4, 0.6)
	assert_float(middle).is_greater(_fill(0.1, 0.25) * 1.15)
	assert_float(_fill(0.1, 0.25)).is_greater(_fill(0.0, 0.1) * 1.15)
	assert_float(middle).is_greater(_fill(0.9, 1.0) * 1.8)


func test_the_lanes_fill_the_belt_and_neighbours_slide_opposite_ways() -> void:
	var total := 0.0
	for i in _layout.lanes.size():
		total += _layout.lanes[i].height
		if i > 0:
			assert_float(signf(_layout.lanes[i].slide)).is_equal(-signf(_layout.lanes[i - 1].slide))
	assert_float(total).is_equal_approx(BeltLayout.OUTER - BeltLayout.INNER, 0.5)


func test_the_same_rocks_are_there_every_time() -> void:
	var at := Vector2.from_angle(2.0) * 203000.0
	assert_array(BeltLayout.new().near(at, 1500.0, 40.0)).is_equal(_layout.near(at, 1500.0, 40.0))


func test_nothing_overlaps_even_after_the_bands_have_slid() -> void:
	for clock: float in [0.0, 977.0]:
		var rocks := _layout.near(Vector2.from_angle(1.0) * 203000.0, 1700.0, clock)
		assert_int(rocks.size()).is_greater(20)
		for i in rocks.size():
			for j in i:
				var apart := _layout.pose(rocks[i], clock).origin.distance_to(_layout.pose(rocks[j], clock).origin)
				assert_float(apart).is_greater(rocks[i].reach + rocks[j].reach + BeltLayout.LANE_GAP * 0.9)


func test_near_finds_rocks_across_the_seam_where_the_angle_wraps() -> void:
	for angle: float in [PI - 0.0001, -PI + 0.0001, 0.0]:
		assert_int(_layout.near(Vector2.from_angle(angle) * 203000.0, 1500.0, 500.0).size()).is_greater(20)


func test_the_ring_clears_croms_gate_and_the_tallow() -> void:
	var home := auto_free(load("res://scenes/HomeSystem.tscn").instantiate()) as Node
	var crom := home.get_node("Sun/Crom")
	var veld := home.get_node("Sun/Veld")
	assert_float(BeltLayout.INNER).is_greater(crom.orbital_distance + 14400.0 + 5000.0)
	assert_float(BeltLayout.OUTER).is_less(veld.orbital_distance - home.get_node("Sun/Veld/BigDerelict").orbital_distance - 5000.0)


# Floods the open space from Veld's side: a creeping ship always has a way to Crom's
func test_a_patient_pilot_can_cross() -> void:
	for bearing: float in [0.4, 2.9, -1.7]:
		assert_bool(_crosses(bearing)).override_failure_message("no way across at %s" % bearing).is_true()


func _crosses(bearing: float) -> bool:
	var wide := 120
	var deep := int((BeltLayout.OUTER - BeltLayout.INNER) / CELL)
	var frame := Transform2D(bearing + PI, Vector2.from_angle(bearing) * BeltLayout.OUTER).affine_inverse()
	var blocked := PackedByteArray()
	blocked.resize(wide * deep)
	var seen := {}
	for stop in range(0, 17):
		for rock in _layout.near(Vector2.from_angle(bearing) * (BeltLayout.OUTER - stop * 1000.0), 1500.0, 0.0):
			if seen.has(rock.key):
				continue
			seen[rock.key] = true
			var grown := Geometry2D.offset_polygon(BeltLayout.arts()[rock.art].outline, HULL)[0]
			var body := frame * _layout.pose(rock, 0.0) * grown
			var box := Rect2(body[0], Vector2.ZERO)
			for p in body:
				box = box.expand(p)
			for x in range(maxi(0, int(box.position.x / CELL)), mini(deep, int(box.end.x / CELL) + 1)):
				for y in range(maxi(0, int(box.position.y / CELL) + wide / 2), mini(wide, int(box.end.y / CELL) + wide / 2 + 1)):
					if Geometry2D.is_point_in_polygon(Vector2(x, y - wide / 2) * CELL, body):
						blocked[x * wide + y] = 1
	var open: Array[int] = []
	for y in wide:
		if not blocked[y]:
			blocked[y] = 1
			open.append(y)
	while not open.is_empty():
		var at: int = open.pop_back()
		if at / wide == deep - 1:
			return true
		for next: int in [at + wide, at - wide, at + 1 if at % wide < wide - 1 else -1, at - 1 if at % wide > 0 else -1]:
			if next >= 0 and next < blocked.size() and not blocked[next]:
				blocked[next] = 1
				open.append(next)
	return false
