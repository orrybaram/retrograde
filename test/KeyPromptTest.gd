extends GdUnitTestSuite

## On-screen prompts read the word, then its key on the line below.

func _key(action: String) -> String:
	return Controls.label(action)

func test_prompt_is_the_word_over_its_key() -> void:
	assert_str(EventBus.action_prompt("DOCK")).is_equal("DOCK\n[%s]" % _key("action"))

func test_inline_prompt_stays_on_one_line() -> void:
	assert_str(EventBus.inline_key_prompt("action", "SKIP")).is_equal("[%s] SKIP" % _key("action"))

func test_prompts_side_by_side_each_keep_their_key() -> void:
	var row := EventBus.prompt_row(["LIFT OFF\n[UP]", "TERMINAL\n[SPACE]"])
	var prompts := KeyPrompt.parse(row)
	assert_int(prompts.size()).is_equal(2)
	assert_array(Array(prompts[0])).is_equal(["LIFT OFF", "UP"])
	assert_array(Array(prompts[1])).is_equal(["TERMINAL", "SPACE"])

func test_a_line_with_no_key_has_none() -> void:
	assert_array(Array(KeyPrompt.parse("TOO FAST TO LAND")[0])).is_equal(["TOO FAST TO LAND", ""])
	assert_array(KeyPrompt.parse("")).is_empty()

func test_the_action_is_larger_than_its_key_and_stands_over_it() -> void:
	var prompt := auto_free(KeyPrompt.new()) as KeyPrompt
	add_child(prompt)
	prompt.set_text(EventBus.action_prompt("DOCK"))
	await await_idle_frame()
	var action: Label = prompt._columns[0]["action"]
	var key: Control = prompt._columns[0]["key"]
	assert_str(action.text).is_equal("DOCK")
	assert_int(KeyPrompt.ACTION_SIZE).is_greater(KeyPrompt.KEY_SIZE)
	assert_float(key.position.y).is_greater_equal(action.get_rect().end.y)
	assert_float(key.get_rect().get_center().x).is_equal_approx(action.get_rect().get_center().x, 1.0)

func test_the_key_comes_up_once_the_action_has_typed() -> void:
	var prompt := auto_free(KeyPrompt.new()) as KeyPrompt
	add_child(prompt)
	prompt.set_text("DOCK\n[SPACE]")
	prompt.type(2)
	assert_int((prompt._columns[0]["action"] as Label).visible_characters).is_equal(2)
	assert_float((prompt._columns[0]["key"] as Control).modulate.a).is_equal(0.0)
	prompt.type(KeyPrompt.length_of("DOCK\n[SPACE]"))
	assert_float((prompt._columns[0]["key"] as Control).modulate.a).is_equal(1.0)
