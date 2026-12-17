extends Node2D

enum MainGameState {
	MENU,
	PLAYING,
	GAME_OVER
}

@onready var ship := $Ship
@onready var start_menu: StartMenu = %StartMenu
@onready var loading_screen: LoadingScreen = %LoadingScreen
@onready var intro_screen: IntroScreen = %IntroScreen
@onready var log_ui: LogUI = %LogUI
@onready var ship_spawner: ShipSpawner = $ShipSpawner
@onready var pause_menu: PauseMenu = %PauseMenu
@onready var hud: Control = %HUD

const GAME_OVER_MESSAGES := {
	"Ship Destroyed": RobotRadio.MSG_SHIP_DESTROYED,
	"Consumed": RobotRadio.MSG_VOID_CONSUMED,
}
const CONSUMED_SILENCE := 2.4
const WAKE_BLACK_HOLD := 0.8
const WAKE_FADE_TIME := 1.8
const TOW_FADE := 1.2

var current_game_state: MainGameState = MainGameState.MENU
var last_game_over_reason: String = ""
var force_wake_sequence := false
var new_game_stage := Progress.Stage.DAY_1
var force_boot_log := false
var force_crew_chatter := false
var force_discovery_reveal := false
var force_ride_home := false
var _fade_rect: ColorRect = null
var _day_beat: Control = null
var _ride: RideHome = null
var booted_last_spawn := false

func _ready() -> void:
	add_to_group("main")
	fly_as(maxi(Pilots.last_flown(), 1))
	_build_fade_overlay()
	var sightings := Sightings.new()
	sightings.name = "Sightings"
	add_child(sightings)
	var reveal := DiscoveryReveal.new()
	reveal.name = "DiscoveryReveal"
	add_child(reveal)
	sightings.body_sighted.connect(reveal.on_body_sighted)
	EventBus.storm_hit.connect(_on_storm_hit)
	var chatter := CrewChatter.new()
	chatter.name = "CrewChatter"
	add_child(chatter)
	var odd_return := OddReturn.new()
	odd_return.name = "OddReturn"
	add_child(odd_return)
	var aftermath := StormAftermath.new()
	aftermath.name = "StormAftermath"
	add_child(aftermath)
	if start_menu:
		start_menu.start_game.connect(_on_start_game)
		start_menu.load_game.connect(_on_load_game)
	RobotRadio.line_started.connect(_on_radio_line_started)
	if ship:
		ship.tow_called.connect(_on_tow_called)
	if pause_menu:
		pause_menu.quit_to_menu.connect(_on_quit_to_menu)

	VoidZone.consumed.connect(_on_void_consumed)

	if start_menu:
		start_menu.show_menu()
	get_tree().paused = true

	if ship and ship.ship_polygon:
		ship.ship_polygon.visible = false

var game_over_pending: bool = false
var _waking := false
var _adrift := false
var _dark_run := 0

func _process(_delta: float) -> void:
	if current_game_state == MainGameState.PLAYING and ship and not game_over_pending:
		if ship.is_destroyed():
			game_over_pending = true
			_show_game_over_delayed("Ship Destroyed")
		elif _cell_depleted() and ship.can_be_towed() and not _waking:
			go_dark()

func _input(event: InputEvent) -> void:
	if current_game_state != MainGameState.PLAYING:
		return
	var dev_panel := get_tree().get_first_node_in_group("dev_panel") as DevPanel
	if dev_panel and dev_panel.visible:
		return

	if event.is_action_pressed(&"open_log") and _can_open_log():
		log_ui.open_log()
	elif event.is_action_pressed(&"open_map") and _can_open_log():
		log_ui.open_map()

# Close menus for a pausing line: they hide the radio panel, so nothing could end the pause.
func _on_radio_line_started(_line: RadioLine, conversation: RadioConversation) -> void:
	if conversation == null or not conversation.pause_game:
		return
	if log_ui and log_ui.visible:
		log_ui.close_log()

func _can_open_log() -> bool:
	return log_ui != null and not (game_over_pending or is_dark() or Session.is_launching())

func _on_start_game(pilot: int) -> void:
	fly_as(pilot)
	if intro_screen and _wake_enabled():
		if start_menu:
			start_menu.visible = false
		await intro_screen.play()
	await start_game(new_game_stage)

func _on_load_game(pilot: int) -> void:
	fly_as(pilot)
	await load_game()

func fly_as(pilot: int) -> void:
	Pilots.current = pilot
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	if gs:
		gs.progress = Progress.new(Progress.FileStore.new(Pilots.save_path()))
	RobotRadio.save_path = Pilots.save_path()

func is_dark() -> bool:
	return _fade_rect != null and _fade_rect.visible

func is_game_over() -> bool:
	return current_game_state == MainGameState.GAME_OVER

func is_waking() -> bool:
	return _waking

func is_playing() -> bool:
	return current_game_state == MainGameState.PLAYING

func _on_void_consumed() -> void:
	if current_game_state != MainGameState.PLAYING or game_over_pending:
		return
	game_over_pending = true
	if ship:
		ship.surrender_to_void()
	await get_tree().create_timer(CONSUMED_SILENCE).timeout
	show_game_over("Consumed")

func _wake_enabled() -> bool:
	return force_wake_sequence or not Playtest.active

func _build_fade_overlay() -> void:
	var layer := CanvasLayer.new()
	layer.name = "FadeLayer"
	layer.layer = 45
	add_child(layer)
	_fade_rect = ColorRect.new()
	_fade_rect.name = "FadeRect"
	_fade_rect.color = Color(Colors.SPACE_BG, 0.0)
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.process_mode = Node.PROCESS_MODE_ALWAYS
	_fade_rect.visible = false
	layer.add_child(_fade_rect)
	_day_beat = preload("res://ui/DayBeat.gd").new()
	_day_beat.name = "DayBeat"
	_day_beat.add_to_group("day_beat")
	intro_screen.add_sibling(_day_beat)
	_ride = RideHome.new()
	intro_screen.add_sibling(_ride)

func _cover_spawn(powered: bool) -> bool:
	booted_last_spawn = powered and loading_screen != null
	if booted_last_spawn:
		loading_screen.show_loading()
		if _fade_rect:
			_fade_rect.visible = false
		return true
	_black_out()
	return false

# Order matters: going dark before the terminal is done hides it behind the fade sheet.
func _uncover_spawn(booting: bool, wake: bool) -> void:
	if booting:
		await loading_screen.hide_loading(wake)
	if wake:
		_black_out()
	elif _fade_rect:
		_fade_rect.visible = false

func _black_out() -> void:
	if _fade_rect == null:
		return
	_fade_rect.color.a = 1.0
	_fade_rect.visible = true

func _fade_to_black(duration: float) -> void:
	if _fade_rect == null:
		return
	_fade_rect.visible = true
	var tween := _fade_rect.create_tween()
	tween.tween_property(_fade_rect, "color:a", 1.0, duration)
	await tween.finished

func _on_storm_hit() -> void:
	Sfx.play(&"storm")

func play_day_beat(day: int) -> void:
	if _day_beat == null:
		return
	_fade_rect.color.a = 0.0
	await _day_beat.play(day)
	_black_out()

func _wake_from_black() -> void:
	if _fade_rect == null:
		return
	_waking = true
	_black_out()
	await get_tree().create_timer(WAKE_BLACK_HOLD, true, false, true).timeout
	var tween := _fade_rect.create_tween()
	tween.tween_property(_fade_rect, "color:a", 0.0, WAKE_FADE_TIME)
	await tween.finished
	_fade_rect.visible = false
	_waking = false

func _on_quit_to_menu() -> void:
	current_game_state = MainGameState.MENU
	_stand_down()
	Rest.clear()
	clear_screen_effects()
	RobotRadio.silence()
	if start_menu:
		start_menu.show_menu()
	get_tree().paused = true

func clear_screen_effects() -> void:
	VoidZone.clear_now()
	get_tree().call_group("screen_effects", "clear_now")

func start_game(stage := Progress.Stage.DAY_1, diagnose := true) -> void:
	_stand_down()
	clear_screen_effects()
	var diagnostic := diagnose and (force_boot_log or not Playtest.active)
	get_tree().call_group("boot_log", "forget")
	if diagnostic:
		get_tree().call_group("boot_log", "prepare", stage != Progress.Stage.POST_STORM)
	if start_menu:
		start_menu.visible = false
	var session := _session()
	await session.run(session.new_game(stage))
	if diagnostic:
		get_tree().call_group("boot_log", "begin")

func load_game() -> void:
	_stand_down()
	clear_screen_effects()
	# Load the ledger first, or a fact marked this frame overwrites the save's.
	var ledger := get_tree().get_first_node_in_group("game_state") as GameState
	if ledger:
		ledger.progress = ledger.progress.resumed()
	var saved := Save.snapshot()
	var diagnostic := saved.diagnostic_owed() and (force_boot_log or not Playtest.active)
	get_tree().call_group("boot_log", "forget")
	if diagnostic:
		var in_prologue := ledger != null and ledger.progress.in_prologue()
		get_tree().call_group("boot_log", "prepare", in_prologue)
	if start_menu:
		start_menu.visible = false
	var session := _session()
	await session.run(session.resume(saved))
	if diagnostic:
		get_tree().call_group("boot_log", "begin")


func go_dark() -> void:
	if game_over_pending or ship == null:
		return
	game_over_pending = true
	_adrift = true
	_dark_run += 1
	RobotRadio.silence()
	RobotRadio.dead_air = true
	get_tree().call_group("hud", "lights_out")
	ship.lose_power()
	Sfx.play(&"cough")
	var run := _dark_run
	await _beat(0.25)
	if run != _dark_run:
		return
	Sfx.play(&"burn_dry")
	await _beat(0.45)
	if run == _dark_run:
		Sfx.play(&"tow")

func is_adrift() -> bool:
	return _adrift

func _on_tow_called() -> void:
	if _adrift:
		_answer_call()

func _answer_call() -> void:
	var run := _dark_run
	Sfx.play(&"static")
	if _crew_about():
		await _beat(0.5)
		if run != _dark_run:
			return
		_ride.say("DALLA", "I hear you, sprout. Hold still.", 2.7)
		await _beat(2.6)
	else:
		for dots in [". ", ". . ", ". . .", "", ". ", ". . ", ". . ."]:
			EventBus.action_message_changed.emit(dots.strip_edges())
			await _beat(0.55)
			if run != _dark_run:
				return
			if dots == "":
				Sfx.play(&"static")
		EventBus.action_message_changed.emit("")
		if RobotRadio.guide_awake:
			for line in ["There's nobody left to hear that, pilot.", "I have a little charge of my own. Sit tight."]:
				_ride.say(Names.GUIDE, line, 2.6)
				await _beat(2.5)
				if run != _dark_run:
					return
	if run == _dark_run:
		tow_home()

func _beat(seconds: float) -> void:
	await get_tree().create_timer(seconds, false).timeout

func _stand_down() -> void:
	_dark_run += 1
	RobotRadio.dead_air = false
	if not _adrift:
		return
	_adrift = false
	game_over_pending = false
	_ride.hush()
	if ship:
		ship.tow_done()

func tow_home() -> void:
	if game_over_pending and not _adrift:
		return
	game_over_pending = true
	var reach := TowReach.from_home(get_tree(), ship.global_position) if ship else TowReach.Reach.MID
	var crew := _crew_about()
	current_game_state = MainGameState.GAME_OVER
	RobotRadio.silence()
	get_tree().paused = true
	await _fade_to_black(TOW_FADE)
	_dark_run += 1
	_adrift = false
	RobotRadio.dead_air = false
	_ride.hush()
	clear_screen_effects()
	get_tree().call_group("boot_log", "arm")
	get_tree().call_group("crew_chatter", "on_towed", reach)
	var screen := TowScreen.new(self)
	var session := _session(screen)
	screen.ride = func() -> void: await _ride_home(session, crew)
	await session.run(session.tow(crew))
	if ship:
		ship.tow_done()
	game_over_pending = false
	get_tree().call_group("boot_log", "begin")
	if not crew:
		RobotRadio.request(RobotRadio.towed_message(reach))

func _ride_home(session: Session, crew: bool) -> void:
	if not (_wake_enabled() or force_ride_home):
		return
	var station := get_tree().get_first_node_in_group("space_stations") as Node2D
	_fade_rect.color.a = 0.0
	await _ride.play(ship, station, crew, RobotRadio.guide_awake)
	await _day_beat.play_slip(Calendar.day, tow_slip(session, crew))
	_black_out()

func tow_slip(session: Session, crew: bool) -> Array:
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	var rows := []
	if crew:
		rows.append([Loc.t(&"SLIP_TOWED_HOME")])
		rows.append([Loc.t(&"SLIP_TOW"), Loc.t(&"SLIP_TOW_COST") % session.tow_cost, Colors.DANGER])
	else:
		rows.append([Loc.t(&"SLIP_BROUGHT_HOME")])
		if RobotRadio.guide_awake:
			rows.append([Names.GUIDE_SHOWN, Loc.t(&"SLIP_CHARGE_LOW"), Colors.DANGER])
	if gs:
		rows.append([Loc.t(&"COMMON_BATTERY"), "%d%%" % roundi(gs.cell.ratio() * 100.0), Colors.GAUGE_BATTERY])
	return rows

func _crew_about() -> bool:
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	return gs == null or gs.progress.crew_about()

func _cell_depleted() -> bool:
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	return gs != null and gs.cell.is_depleted()

func _show_game_over_delayed(reason: String) -> void:
	await get_tree().create_timer(3.2).timeout
	show_game_over(reason)

func show_game_over(reason: String) -> void:
	last_game_over_reason = reason
	var gs = get_tree().get_first_node_in_group("game_state") as GameState
	if gs:
		gs.death_count += 1

	current_game_state = MainGameState.GAME_OVER
	game_over_pending = false
	RobotRadio.silence()
	await reset_game()
	RobotRadio.request(GAME_OVER_MESSAGES.get(reason, RobotRadio.MSG_SHIP_DESTROYED))

func reset_game() -> void:
	game_over_pending = false
	last_game_over_reason = ""
	clear_screen_effects()
	get_tree().call_group("boot_log", "arm")
	var session := _session()
	session.live.connect(func() -> void: Sfx.play(&"respawn"))
	await session.run(session.relaunch())
	get_tree().call_group("boot_log", "begin")

func _session(screen: MainScreen = null) -> Session:
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	var session := Session.new(get_tree(), ship, ship_spawner, gs, screen if screen else MainScreen.new(self))
	session.live.connect(func() -> void: current_game_state = MainGameState.PLAYING)
	return session

class MainScreen extends Session.Screen:
	var _main: Node

	func _init(main: Node) -> void:
		_main = main

	func cover(boots: bool) -> bool:
		return _main._cover_spawn(boots)

	func uncover(booting: bool, wake: bool) -> void:
		await _main._uncover_spawn(booting, wake)

	func wakes() -> bool:
		return _main._wake_enabled()

	func wake_up() -> void:
		await _main._wake_from_black()

class TowScreen extends MainScreen:
	var ride := Callable()

	func uncover(booting: bool, wake: bool) -> void:
		if ride.is_valid():
			await ride.call()
		await super(booting, wake)
