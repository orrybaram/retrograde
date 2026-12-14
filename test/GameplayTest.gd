extends GdUnitTestSuite

## Whether a game is on (utils/Gameplay.gd): Main's word for it, and what each caller gets
## when there is no Main.


class _Main extends Node:
	var playing := false
	func is_playing() -> bool:
		return playing


func test_it_is_mains_answer_whatever_the_caller_wants_without_one() -> void:
	var main := auto_free(_Main.new()) as _Main
	main.add_to_group("main")
	add_child(main)
	assert_bool(Gameplay.is_playing(self)).is_false()
	assert_bool(Gameplay.is_playing(self, false)).is_false()
	main.playing = true
	assert_bool(Gameplay.is_playing(self)).is_true()
	assert_bool(Gameplay.is_playing(self, false)).is_true()


func test_without_a_main_it_is_the_callers_answer() -> void:
	assert_bool(Gameplay.is_playing(self)).is_true()
	assert_bool(Gameplay.is_playing(self, false)).is_false()
