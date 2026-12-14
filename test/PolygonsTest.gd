extends GdUnitTestSuite

## Measuring polygons (utils/Polygons.gd).


func test_the_area_is_the_same_whichever_way_it_is_wound() -> void:
	var triangle := PackedVector2Array([Vector2(10, 10), Vector2(40, 10), Vector2(10, 30)])
	var back := triangle.duplicate()
	back.reverse()
	assert_bool(Geometry2D.is_polygon_clockwise(triangle)) \
		.is_not_equal(Geometry2D.is_polygon_clockwise(back))
	assert_float(Polygons.unsigned_area(triangle)).is_equal_approx(300.0, 0.001)
	assert_float(Polygons.unsigned_area(back)).is_equal_approx(300.0, 0.001)


func test_nothing_to_measure_is_no_area() -> void:
	assert_float(Polygons.unsigned_area(PackedVector2Array())).is_equal(0.0)
	assert_float(Polygons.unsigned_area(PackedVector2Array([Vector2(1, 2), Vector2(3, 4)]))).is_equal(0.0)
