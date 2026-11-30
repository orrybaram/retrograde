extends GdUnitTestSuite

## Boarding a derelict freezes the world outside (WorldFreeze): every world node stops and
## hides, and coming out puts back exactly the process mode and visibility each one had.

var _root: Node2D

func before_test() -> void:
	_root = auto_free(Node2D.new())
	add_child(_root)

func _add(node: Node, node_name: String) -> Node:
	node.name = node_name
	_root.add_child(node)
	return node


func test_the_world_nodes_are_the_canvas_items_and_the_sky() -> void:
	var system := _add(Node2D.new(), "HomeSystem")
	var host := _add(Node2D.new(), "InteriorHost")
	var state := _add(Node.new(), "GameState")
	var stars := _add(CanvasLayer.new(), "StarField") as CanvasLayer
	stars.layer = -100
	var ui := _add(CanvasLayer.new(), "CanvasLayer") as CanvasLayer
	ui.layer = 2
	var nodes := WorldFreeze.world_nodes(_root, host)
	assert_bool(nodes.has(system)).is_true()
	assert_bool(nodes.has(stars)).is_true()
	assert_bool(nodes.has(host)).is_false()
	assert_bool(nodes.has(state)).is_false()
	assert_bool(nodes.has(ui)).is_false()


func test_frozen_nodes_stop_and_hide() -> void:
	var system := _add(Node2D.new(), "HomeSystem") as Node2D
	var stars := _add(CanvasLayer.new(), "StarField") as CanvasLayer
	var f := WorldFreeze.new()
	f.freeze([system, stars])
	assert_bool(f.is_frozen()).is_true()
	assert_int(system.process_mode).is_equal(Node.PROCESS_MODE_DISABLED)
	assert_bool(system.can_process()).is_false()
	assert_bool(system.visible).is_false()
	assert_bool(stars.visible).is_false()


func test_thaw_puts_back_exactly_what_each_had() -> void:
	var a := _add(Node2D.new(), "A") as Node2D
	var b := _add(Node2D.new(), "B") as Node2D
	b.visible = false
	b.process_mode = Node.PROCESS_MODE_PAUSABLE
	var c := _add(Node.new(), "C")
	c.process_mode = Node.PROCESS_MODE_ALWAYS
	var f := WorldFreeze.new()
	f.freeze([a, b, c])
	assert_int(f.count()).is_equal(3)
	f.thaw()
	assert_bool(f.is_frozen()).is_false()
	assert_int(a.process_mode).is_equal(Node.PROCESS_MODE_INHERIT)
	assert_bool(a.visible).is_true()
	assert_int(b.process_mode).is_equal(Node.PROCESS_MODE_PAUSABLE)
	assert_bool(b.visible).is_false()
	assert_int(c.process_mode).is_equal(Node.PROCESS_MODE_ALWAYS)


func test_a_node_freed_meanwhile_is_skipped() -> void:
	var a := _add(Node2D.new(), "A") as Node2D
	var b := _add(Node2D.new(), "B") as Node2D
	var f := WorldFreeze.new()
	f.freeze([a, b])
	a.free()
	f.thaw()
	assert_bool(b.visible).is_true()


func test_hidden_world_surfaces_drop_out_of_the_rings() -> void:
	var system := _add(Node2D.new(), "HomeSystem") as Node2D
	var s := SonarSurface.new()
	system.add_child(s)
	s.set_polygons([PackedVector2Array([Vector2(0, 0), Vector2(10, 0), Vector2(10, 10)])] as Array[PackedVector2Array])
	assert_bool(s.is_in_group(SonarSurface.GROUP)).is_true()
	var f := WorldFreeze.new()
	f.freeze([system])
	assert_bool(s.is_in_group(SonarSurface.GROUP)).is_false()
	f.thaw()
	assert_bool(s.is_in_group(SonarSurface.GROUP)).is_true()
