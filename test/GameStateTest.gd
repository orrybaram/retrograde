extends GdUnitTestSuite

## Finding the GameState from a node (GameState.of).


func test_a_node_in_the_tree_finds_it() -> void:
	assert_object(GameState.of(self)).is_null()
	var gs := auto_free(GameState.new()) as GameState
	gs.set_process(false)
	add_child(gs)
	assert_object(GameState.of(self)).is_same(gs)


func test_a_node_out_of_the_tree_or_none_at_all_finds_nothing() -> void:
	var gs := auto_free(GameState.new()) as GameState
	gs.set_process(false)
	add_child(gs)
	assert_object(GameState.of(auto_free(Node.new()) as Node)).is_null()
	assert_object(GameState.of(null)).is_null()
