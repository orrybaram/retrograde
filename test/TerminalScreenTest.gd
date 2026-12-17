extends GdUnitTestSuite

## The menus' terminal (TerminalScreen) and what types on it: the font covers what the menus
## say, four sizes and no others, the glass over the picture only while a terminal is up, the
## speed each machine types at, and ENTER held or tapped (TextHurry) never picking a reply.

## Characters the font has to have beyond ASCII: what the game's lines and menus write.
const EXTRA := "’‘“”–—…·█"


func before_test() -> void:
	TerminalLog.forget()


func after_test() -> void:
	Input.action_release(&"menu_accept")
	TerminalLog.forget()
	await get_tree().process_frame  # lines let go during the test go at the frame's end


func _screen() -> TerminalScreen:
	var view := auto_free(Control.new()) as Control
	view.size = Vector2(1280, 720)
	add_child(view)
	var s := TerminalScreen.new("HERE", "KEYS")
	view.add_child(s)
	return s


func _talk() -> TalkLog:
	var talk := TalkLog.new()
	_screen().body.add_child(talk)
	return talk


func _enter(echo := false) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = KEY_ENTER
	ev.physical_keycode = KEY_ENTER
	ev.pressed = true
	ev.echo = echo
	return ev


func test_the_font_has_every_character_the_menus_write() -> void:
	var font: FontFile = TerminalScreen.FONT
	for code in range(32, 127):
		assert_bool(font.has_char(code)).override_failure_message(char(code)).is_true()
	for c in EXTRA:
		assert_bool(font.has_char(c.unicode_at(0))).override_failure_message(c).is_true()


## Every line anyone says, every record and every thing for sale, against the font.
func test_the_font_has_every_character_the_game_says() -> void:
	var said: Array[String] = []
	for source in [CrewTalk, MossTalk, CrewLines, TraderStock, Records, CoreTerminal, GateTerminal, DerelictTerminal]:
		_strings((source as Script).get_script_constant_map(), said)
	assert_int(said.size()).is_greater(100)
	for line in said:
		for i in line.length():
			assert_bool(TerminalScreen.FONT.has_char(line.unicode_at(i)) or line[i] in "\n\t") \
				.override_failure_message("'%s' in: %s" % [line[i], line]).is_true()


func _strings(v: Variant, into: Array[String]) -> void:
	if v is String or v is StringName:
		into.append(Loc.t(v))
	elif v is Array or v is PackedStringArray:
		for x in v:
			_strings(x, into)
	elif v is Dictionary:
		for k in v:
			_strings(v[k], into)


func test_a_character_is_a_cell_wide_and_tall_at_every_size() -> void:
	for size: int in [TerminalScreen.SMALL, TerminalScreen.READ, TerminalScreen.LARGE, TerminalScreen.DOUBLE]:
		var box := TerminalScreen.FONT.get_string_size("MMMM", HORIZONTAL_ALIGNMENT_LEFT, -1, size)
		assert_vector(box).is_equal(Vector2(size * 2.0, size))


func test_the_bar_and_foot_say_what_they_are_told() -> void:
	var s := _screen()
	s.set_message("READY")
	assert_str(s.place()).is_equal("HERE")
	assert_str(s.message()).is_equal("READY")
	assert_str(s.hint()).is_equal("KEYS")


## The keys read the same size on every screen, however few there are.
func test_the_keys_are_always_in_the_small_type() -> void:
	var s := _screen()
	for keys: String in ["ESC BACK", "ESC BACK   ".repeat(12)]:
		s.set_hint(keys)
		assert_int(s._hint.get_theme_font_size("font_size")).is_equal(TerminalScreen.SMALL)


func test_the_talk_keeps_to_its_column() -> void:
	var talk := _talk()
	await get_tree().process_frame
	assert_int(talk.columns()).is_equal(int(TerminalScreen.READ_WIDTH / TalkLog.CELL.x))
	talk.write(TalkLog.Kind.PROSE, "Words enough to wrap it onto a second row of the column, and then some.")
	talk.offer([{"text": "One"}] as Array[Dictionary])
	talk.skip()
	await get_tree().process_frame
	assert_float(talk._lines.size.x).is_equal(TerminalScreen.READ_WIDTH)
	assert_float((talk._lines.get_child(0) as Control).size.y).is_equal(TalkLog.CELL.y * 2.0)
	assert_float(talk._choices.size.x).is_less(TerminalScreen.READ_WIDTH + TerminalScreen.CELL.x * 2.0)


func test_the_glass_is_up_only_with_a_terminal() -> void:
	var glow := auto_free(UIGlow.new()) as UIGlow
	var ui := Control.new()
	ui.name = "UI"
	glow.add_child(ui)
	add_child(glow)
	assert_float(glow.tube()).is_equal(0.0)
	var s := TerminalScreen.new()
	ui.add_child(s)
	await await_millis(300)
	assert_float(glow.tube()).is_equal(1.0)
	s.visible = false
	assert_float(glow.tube()).is_equal(0.0)
	s.visible = true
	await await_millis(300)
	assert_float(glow.tube()).is_equal(1.0)
	ui.remove_child(s)
	s.free()
	await get_tree().process_frame
	assert_float(glow.tube()).is_equal(0.0)


func test_each_machine_types_at_its_own_speed() -> void:
	assert_float(TerminalLog.CHARS_PER_SEC).is_equal(30.0)
	assert_float(TalkLog.CHARS_PER_SEC).is_equal(120.0)
	assert_float(StockList.CHARS_PER_SEC).is_equal(960.0)


func test_held_text_runs_at_least_five_times_faster() -> void:
	var hurry := TextHurry.new()
	for speed: float in [TerminalLog.CHARS_PER_SEC, TalkLog.CHARS_PER_SEC]:
		assert_float(hurry.rate(speed)).is_equal(speed)
	hurry.press()
	for speed: float in [TerminalLog.CHARS_PER_SEC, TalkLog.CHARS_PER_SEC]:
		assert_float(hurry.rate(speed)).is_greater_equal(speed * 5.0)


func test_a_tap_finishes_the_talk() -> void:
	var talk := _talk()
	talk.write(TalkLog.Kind.PROSE, "A line long enough to still be typing a good while after this.")
	talk.offer([{"text": "One"}, {"text": "Two"}] as Array[Dictionary])
	await get_tree().process_frame
	assert_bool(talk.busy()).is_true()
	talk.handle(_enter())
	await get_tree().process_frame
	await get_tree().process_frame
	assert_bool(talk.busy()).is_false()
	assert_array(talk.replies()).has_size(2)


func test_enter_held_past_the_end_picks_nothing() -> void:
	var talk := _talk()
	var took: Array[int] = []
	talk.chosen.connect(func(i: int) -> void: took.append(i))
	talk.write(TalkLog.Kind.PROSE, "Short.")
	talk.offer([{"text": "One"}] as Array[Dictionary])
	await get_tree().process_frame
	Input.action_press(&"menu_accept")
	talk.handle(_enter())
	await await_millis(700)
	assert_bool(talk.busy()).is_false()
	talk.handle(_enter(true))
	assert_array(took).is_empty()
	Input.action_release(&"menu_accept")
	await get_tree().process_frame
	assert_array(took).is_empty()
	talk.handle(_enter())
	assert_array(took).is_equal([0] as Array[int])


func test_too_long_an_exchange_waits_for_more() -> void:
	var talk := _talk()
	await get_tree().process_frame
	for i in 9:
		talk.write(TalkLog.Kind.PROSE, "Line %d. %s" % [i, "Words enough to wrap it onto a second row of the page, and then some."])
	talk.offer([{"text": "One"}] as Array[Dictionary])
	await get_tree().process_frame
	talk.handle(_enter())
	await get_tree().process_frame
	await get_tree().process_frame
	assert_bool(talk.is_paused()).is_true()
	assert_str(talk.message()).is_equal("MORE")
	assert_array(talk.replies()).is_empty()
	talk.handle(_enter())
	assert_bool(talk.is_paused()).is_false()
	talk.skip()
	assert_array(talk.replies()).has_size(1)
	assert_int(talk.transcript().size()).is_equal(9)


## Everything the crew and MOSS say fits the page with its replies, or waits (above): no line
## on its own is taller than what is left over six replies.
func test_no_line_is_too_tall_for_its_page() -> void:
	var said: Array[String] = []
	for source in [CrewTalk, MossTalk]:
		_strings((source as Script).get_script_constant_map(), said)
	for line in said:
		assert_int(TalkLog.rows_of("FOREMAN  " + line, int(TerminalScreen.READ_WIDTH / TalkLog.CELL.x))).override_failure_message(line).is_less_equal(6)


func test_a_log_read_before_comes_up_fast() -> void:
	var log := TerminalLog.new()
	_screen().body.add_child(log)
	var lines: Array[Dictionary] = [{"text": "CORE .... COLD"}]
	log.type(lines, "core")
	assert_float(log.speed()).is_equal(TerminalLog.CHARS_PER_SEC)
	log.finish()
	assert_bool(log.is_typing()).is_false()
	assert_array(log.lines()).is_equal(PackedStringArray(["CORE .... COLD"]))
	log.type(lines, "core")
	assert_float(log.speed()).is_equal(TerminalLog.SEEN_CHARS_PER_SEC)


## Four sizes of one font and no others, on every menu. The robot's
## own script is the exception, as it is nobody's terminal, and so is
## the service lock's hint, which is meant to be read last.
func test_every_menu_keeps_to_the_four_sizes() -> void:
	var gs := auto_free(GameState.new()) as GameState
	add_child(gs)
	var port := auto_free(Control.new()) as Control
	port.size = Vector2(1280, 720)
	add_child(port)
	var start := (load("res://ui/StartMenu.tscn") as PackedScene).instantiate() as Control
	var pause := (load("res://ui/PauseMenu.tscn") as PackedScene).instantiate() as Control
	var boot := (load("res://ui/LoadingScreen.tscn") as PackedScene).instantiate() as Control
	var log_ui := (load("res://ui/log/LogUI.tscn") as PackedScene).instantiate() as Control
	var dock := (load("res://ui/SpacePortDialogue.tscn") as PackedScene).instantiate() as Control
	var radio := RadioPanel.new()
	var screens: Array[Control] = [start, pause, boot, log_ui, dock, radio, IntroScreen.new(),
		CoreTerminal.new(), GateTerminal.new(), DerelictTerminal.new(), preload("res://ui/DayBeat.gd").new()]
	for screen in screens:
		port.add_child(screen)
		assert_array(_sizes_off(screen)).override_failure_message(
			"%s: %s" % [screen.get_script().resource_path, _sizes_off(screen)]).is_empty()
	await get_tree().process_frame


## Every label under `node` in another font than the terminal's, or at another size.
func _sizes_off(node: Node) -> Array[String]:
	var out: Array[String] = []
	var kind := "normal_" if node is RichTextLabel else ""
	if node is Label or node is RichTextLabel:
		var l := node as Control
		var size := l.get_theme_font_size(kind + "font_size")
		var hint: bool = size == ServiceLock.HINT_SIZE and l.get("text") == "HINT: " + Loc.t(Manual.KEY_HINT)
		if not hint and not size in [TerminalScreen.SMALL, TerminalScreen.READ, TerminalScreen.LARGE, TerminalScreen.DOUBLE] \
				or l.get_theme_font(kind + "font") != TerminalScreen.FONT:
			out.append("%s at %d" % [l.get("text"), size])
	for child in node.get_children():
		out.append_array(_sizes_off(child))
	return out


func test_a_speaker_is_named_once_for_lines_in_a_row() -> void:
	var talk := _talk()
	await get_tree().process_frame
	talk.write_all([["BEX", "One."], ["BEX", "Two."], ["", "She waits."], ["BEX", "Three."], ["OLLO", "Four."]])
	talk.skip()
	var shown := talk._lines.get_children().map(func(l: Node) -> String: return (l as RichTextLabel).get_parsed_text())
	assert_array(shown).contains_exactly(["BEX  One.", "Two.", "She waits.", "BEX  Three.", "OLLO  Four."])
	assert_array(Array(talk.transcript())).contains(["BEX: Two."])
	talk.set_old()
	talk.write(TalkLog.Kind.SPEECH, "Five.", "OLLO")
	talk.skip()
	assert_str((talk._lines.get_child(-1) as RichTextLabel).get_parsed_text()).is_equal("OLLO  Five.")


func test_a_marked_word_is_bold_and_blue_and_keeps_the_grid() -> void:
	var talk := _talk()
	await get_tree().process_frame
	talk.write(TalkLog.Kind.PROSE, "The *big cell* [1].")
	talk.skip()
	var l := talk._lines.get_child(0) as RichTextLabel
	assert_str(l.get_parsed_text()).is_equal("The big cell [1].")
	assert_str(l.text).contains("[b]%s[/b]" % TerminalScreen.ink("big cell", Colors.TERM_KEY))
	assert_str(talk.transcript()[0]).is_equal("The big cell [1].")
	var size := TerminalScreen.READ
	assert_float(TerminalScreen.BOLD.get_string_size("big cell", HORIZONTAL_ALIGNMENT_LEFT, -1, size).x) \
		.is_equal(TerminalScreen.FONT.get_string_size("big cell", HORIZONTAL_ALIGNMENT_LEFT, -1, size).x)


## An odd mark would colour the rest of the line.
func test_every_mark_in_the_talk_is_closed() -> void:
	var said: Array[String] = []
	for source in [CrewTalk, MechBay, MossTalk]:
		_strings((source as Script).get_script_constant_map(), said)
	for line in said:
		assert_int(line.count("*") % 2).override_failure_message(line).is_equal(0)
