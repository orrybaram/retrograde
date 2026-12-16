extends Node2D

## Root scene controller. Owns the MainGameState enum (MENU / PLAYING / GAME_OVER)
## and orchestrates transitions between StartMenu, active gameplay, PauseMenu,
## and the relaunch after a game over. Connects signals
## and EventBus events.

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

## What UNIT-7 radios once the next clone is up, per game-over reason. Nothing to
## confirm: the relaunch has already happened (and RobotRadio drops it before Act 1 ends).
const GAME_OVER_MESSAGES := {
	"Ship Destroyed": RobotRadio.MSG_SHIP_DESTROYED,
	"Consumed": RobotRadio.MSG_VOID_CONSUMED,
}
## The dark takes a moment to finish closing before the next clone comes up.
const CONSUMED_SILENCE := 2.4
## Waking up: the screen holds dark for a beat before
## the world comes up, so a run opens on silence instead of a cut.
const WAKE_BLACK_HOLD := 0.8
const WAKE_FADE_TIME := 1.8
## The world fades out over this long once the ship is on its way home.
const TOW_FADE := 1.2

var current_game_state: MainGameState = MainGameState.MENU
var last_game_over_reason: String = ""
## Waking up runs on a real playthrough, but not under the playtest driver: it would
## darken every scenario's opening frames and push back its first key press.
## playtests/intro.play sets this to cover the sequence itself.
var force_wake_sequence := false
## The story's stage (Progress.Stage) New Game opens on: the prologue's first day. A
## scenario about the post-storm opening (SRV-7 wrecked, the ship adrift) sets POST_STORM
## (3) before it presses Enter.
var new_game_stage := Progress.Stage.DAY_1
## The manual diagnostic (BootLog) locks the controls, so scenarios run without it unless
## they ask: playtests/boot_log.play sets this.
var force_boot_log := false
## The crew's morning lines and delivery reactions (CrewChatter) would join every prologue
## scenario's crew channel, so scenarios run without them unless they ask:
## playtests/roll_call.play sets this.
var force_crew_chatter := false
## A first sighting's reveal (DiscoveryReveal) pulls the camera out, so scenarios run
## without it unless they ask: playtests/discovery_reveal.play sets this.
var force_discovery_reveal := false
## The ride home (RideHome) and its slip take some fifteen seconds, so a scenario that gets
## towed goes straight to the berth unless it asks: playtests/tow.play sets this.
var force_ride_home := false
## Black sheet above every layer, used for the wake-up fade. Built in code so it
## sits outside CanvasLayer (Playtest.visible_ui() only scans that one).
var _fade_rect: ColorRect = null
## `DAY NNN`, typed on an empty terminal while a rest turns the day (ui/DayBeat.gd).
var _day_beat: Control = null
## The glimpses of the ride home after the reserve runs out (ui/RideHome.gd).
var _ride: RideHome = null
## Whether the last spawn ran the boot terminal (only a powered station boots).
var booted_last_spawn := false

func _ready() -> void:
	add_to_group("main")
	# The game's Progress ledger and radio tips write through to the save file; every other
	# GameState and radio (tests, labs) keeps them in memory.
	fly_as(maxi(Pilots.last_flown(), 1))
	_build_fade_overlay()
	# The chart fills in as the ship reaches each body's gravity ring
	var sightings := Sightings.new()
	sightings.name = "Sightings"
	add_child(sightings)
	# ...and each first sighting is an event
	var reveal := DiscoveryReveal.new()
	reveal.name = "DiscoveryReveal"
	add_child(reveal)
	sightings.body_sighted.connect(reveal.on_body_sighted)
	# The sky's stings: neither signal fires on a load or a new game
	EventBus.storm_hit.connect(_on_storm_hit)
	# The crew's talk through the prologue's days
	var chatter := CrewChatter.new()
	chatter.name = "CrewChatter"
	add_child(chatter)
	# The TALLOW job: Sweep's unknown signal, the storm over the channel, and the robot's wake
	var odd_return := OddReturn.new()
	odd_return.name = "OddReturn"
	add_child(odd_return)
	# Out of the derelict after the storm: SRV-7 a wreck, the shower passing
	var aftermath := StormAftermath.new()
	aftermath.name = "StormAftermath"
	add_child(aftermath)
	# Connect menu signals
	if start_menu:
		start_menu.start_game.connect(_on_start_game)
		start_menu.load_game.connect(_on_load_game)
	RobotRadio.line_started.connect(_on_radio_line_started)
	if ship:
		ship.tow_called.connect(_on_tow_called)
	if pause_menu:
		pause_menu.quit_to_menu.connect(_on_quit_to_menu)
	
	# The Void ran its clock out
	VoidZone.consumed.connect(_on_void_consumed)
	
	# Start with menu visible and game paused
	if start_menu:
		start_menu.show_menu()
	get_tree().paused = true
	
	# Hide ship initially - it will be spawned when game starts
	if ship and ship.ship_polygon:
		ship.ship_polygon.visible = false

var game_over_pending: bool = false
## A launch's wake is still fading the world in (_wake_from_black): no tow fades over it.
var _waking := false
## The power is gone and the ship adrift; and which such run this is, so a sequence waiting on a
## timer can tell it is over.
var _adrift := false
var _dark_run := 0

func _process(_delta: float) -> void:
	# Check if ship is destroyed
	if current_game_state == MainGameState.PLAYING and ship and not game_over_pending:
		if ship.is_destroyed():
			game_over_pending = true
			_show_game_over_delayed("Ship Destroyed")
		elif _cell_depleted() and ship.can_be_towed() and not _waking:
			# Polled, not on Cell.depleted: a reserve that ran out while docked (a hit on
			# the way in, a load, the dev panel) goes dark the moment the ship is out
			# flying again, never in a berth - and never over a wake still fading in
			go_dark()

func _input(event: InputEvent) -> void:
	if current_game_state != MainGameState.PLAYING:
		return
	# The dev panel owns every key while it is up, the Log and chart shortcuts included.
	var dev_panel := get_tree().get_first_node_in_group("dev_panel") as DevPanel
	if dev_panel and dev_panel.visible:
		return

	# The Log pauses the game, and this with it: it closes itself (LogUI)
	if event.is_action_pressed(&"open_log") and _can_open_log():
		log_ui.open_log()
	# Straight to the Log's star chart tab
	elif event.is_action_pressed(&"open_map") and _can_open_log():
		log_ui.open_map()

## A transmission that pauses the game has to be answered, and the radio panel
## steps aside for any open menu. So the menus go instead: otherwise the pause
## holds with nothing on screen able to clear it.
func _on_radio_line_started(_line: RadioLine, conversation: RadioConversation) -> void:
	if conversation == null or not conversation.pause_game:
		return
	if log_ui and log_ui.visible:
		log_ui.close_log()

## Whether the Log may come up, which pauses the game: not over anything running on its own clock
## (a launch, a rest, a transit, a ship just lost).
func _can_open_log() -> bool:
	return log_ui != null and not (game_over_pending or is_dark() or Session.is_launching())

func _on_start_game(pilot: int) -> void:
	fly_as(pilot)
	# Only New Game opens on the intro: a continue or a relaunch skips straight past it.
	if intro_screen and _wake_enabled():
		if start_menu:
			start_menu.visible = false
		await intro_screen.play()
	await start_game(new_game_stage)

func _on_load_game(pilot: int) -> void:
	fly_as(pilot)
	await load_game()

## Everything kept as it happens goes to `pilot`'s file from here on. Nothing is loaded and
## nothing is written: a new game or a load comes next.
func fly_as(pilot: int) -> void:
	Pilots.current = pilot
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	if gs:
		gs.progress = Progress.new(Progress.FileStore.new(Pilots.save_path()))
	RobotRadio.save_path = Pilots.save_path()

## The sheet is over the world: a launch's dark and its wake, a rest, a transit, a tow.
func is_dark() -> bool:
	return _fade_rect != null and _fade_rect.visible

func is_game_over() -> bool:
	return current_game_state == MainGameState.GAME_OVER

## A launch's wake is still fading the world in.
func is_waking() -> bool:
	return _waking

## Flying, with no game-over call up: the only time the dev panel will open.
func is_playing() -> bool:
	return current_game_state == MainGameState.PLAYING

## Thirty seconds past the last orbit and the dark has the ship. Nothing explodes
## and nothing is left behind, so there's no wreck to salvage — just a beat of
## silence before the next clone comes up and the robot works out what happened.
func _on_void_consumed() -> void:
	if current_game_state != MainGameState.PLAYING or game_over_pending:
		return
	game_over_pending = true
	if ship:
		ship.surrender_to_void()
	await get_tree().create_timer(CONSUMED_SILENCE).timeout
	show_game_over("Consumed")

## Checked when a game starts, not at init: Playtest.active is still false while the
## main scene is being built, so reading it any earlier is a race.
func _wake_enabled() -> bool:
	return force_wake_sequence or not Playtest.active

## A full-screen sheet on its own layer, above the HUD and every UI panel.
func _build_fade_overlay() -> void:
	var layer := CanvasLayer.new()
	layer.name = "FadeLayer"
	layer.layer = 45  # above VoidShroud (40), which mustn't show through the dark
	add_child(layer)
	_fade_rect = ColorRect.new()
	_fade_rect.name = "FadeRect"
	_fade_rect.color = Color(Colors.SPACE_BG, 0.0)
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.process_mode = Node.PROCESS_MODE_ALWAYS  # so it tweens while paused
	_fade_rect.visible = false
	layer.add_child(_fade_rect)
	_day_beat = preload("res://ui/DayBeat.gd").new()
	_day_beat.name = "DayBeat"
	_day_beat.add_to_group("day_beat")
	# Beside the intro, under the UI's glow and glass, which this layer is above
	intro_screen.add_sibling(_day_beat)
	_ride = RideHome.new()
	intro_screen.add_sibling(_ride)

## Hide the ship being placed. The boot terminal is the ship's computer coming up on a
## powered station, so it only runs once the core has been
## cold-started; until then the screen just goes dark. Returns whether it booted.
func _cover_spawn(powered: bool) -> bool:
	booted_last_spawn = powered and loading_screen != null
	if booted_last_spawn:
		loading_screen.show_loading()
		if _fade_rect:
			_fade_rect.visible = false  # a tow fades out first: the terminal goes on top
		return true
	_black_out()
	return false

## Take the cover away again. Waking up goes dark either way, so hiding the boot terminal
## reveals black rather than the world: order matters, since the terminal holds for a few
## seconds and blacking out before that would hide it behind the fade sheet. With no
## waking up (the playtest driver), the dark comes straight off.
func _uncover_spawn(booting: bool, wake: bool) -> void:
	if booting:
		await loading_screen.hide_loading(wake)
	if wake:
		_black_out()
	elif _fade_rect:
		_fade_rect.visible = false

## Goes dark immediately.
func _black_out() -> void:
	if _fade_rect == null:
		return
	_fade_rect.color.a = 1.0
	_fade_rect.visible = true

## Fades the world out to the dark over `duration` seconds (a rest, Rest.run).
func _fade_to_black(duration: float) -> void:
	if _fade_rect == null:
		return
	_fade_rect.visible = true
	var tween := _fade_rect.create_tween()
	tween.tween_property(_fade_rect, "color:a", 1.0, duration)
	await tween.finished

func _on_storm_hit() -> void:
	Sfx.play(&"storm")

## Types the new day on its own terminal, holds it, and takes it down (Rest.run). The sheet is
## over that terminal, so it goes clear meanwhile, but stays up: it is still dark (is_dark).
func play_day_beat(day: int) -> void:
	if _day_beat == null:
		return
	_fade_rect.color.a = 0.0
	await _day_beat.play(day)
	_black_out()

## Holds the dark for a beat, then brings the world up. Deliberately does not pause:
## the ship latches onto its dock over the frames right after spawning, and freezing
## the tree here leaves it adrift in FlyingState instead of docked.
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
	Rest.clear()  # quit during roll call: the day doesn't end behind the menu
	clear_screen_effects()
	RobotRadio.silence()
	if start_menu:
		start_menu.show_menu()
	get_tree().paused = true

## Every full-screen effect off at once - the Void's dark and static, the stars it put
## out, the hull alarm, the dashboard glitch - so a relaunch, a load or a new game boots
## onto a clean screen instead of easing out of the last one.
func clear_screen_effects() -> void:
	VoidZone.clear_now()
	get_tree().call_group("screen_effects", "clear_now")

## A new game, through the Session pipeline (Session.new_game), opening the story at
## `stage` (the prologue's first day; the dev panel's warps pick another). Main only wraps
## it: the menu goes, and the ship's manual diagnostic (BootLog) locks the controls from the
## first frame, through the wake, and hands them back once the clone is up. `diagnose`
## false skips the diagnostic (a dev warp). In the prologue Dalla talks the pilot through the
## flight controls instead (FlightCheck), starting with the thrust off the berth: SRV-7 is whole, so the full run's
## CLAMP and INSTALL could never pass.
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
	# The ship checks its own controls, once, on a new game
	if diagnostic:
		get_tree().call_group("boot_log", "begin")

## Continue the save, through the Session pipeline (Session.resume). A game quit before the
## manual diagnostic passed runs it again from the top, locked from the first frame.
func load_game() -> void:
	_stand_down()
	clear_screen_effects()
	# The ledger first: the world runs a frame before the rest is loaded, and a fact marked on an
	# empty one would write over the save's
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

# --- The reserve gone, and the way home ------------------------------------------------------
#
# go_dark -> (the pilot calls, when they like) -> _answer_call -> tow_home
#
# Adrift the game is still being played: the world goes on, and it can be paused, saved and quit.
# Anything that ends the flight some other way (a quit, a load, a new game) goes through
# _stand_down, and the sequence, finding its run over after any wait, lets go.

## The reserve ran out in flight: the power goes. Nothing aboard works, nobody can be heard, and
## the ship drifts until the pilot calls for a tow (AdriftState). The game never calls for them.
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

## Adrift with the power gone, until the tow has the ship.
func is_adrift() -> bool:
	return _adrift

func _on_tow_called() -> void:
	if _adrift:
		_answer_call()

## Somebody hears the call: Dalla, while the crew are there. Once they are gone nobody does, and
## UNIT-7 has to say so; asleep, it says nothing, and gets the ship home all the same.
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

## Waits `seconds` of play: paused, it waits too.
func _beat(seconds: float) -> void:
	await get_tree().create_timer(seconds, false).timeout

## The flight is over some other way than the tow: the power is back for whatever comes next.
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

## The ship is brought home (Session.tow) and it is the next day: by Dalla while the crew are
## there, for Stores, or on UNIT-7's own charge once they are gone. The screen fades, the pilot
## comes round for three glimpses of the ride (RideHome), and the day types up with what it
## cost. The tree is held still through the fade, so nothing can hit the ship, and it takes no
## hits until it is home (Ship.tow_reset). The crew, or UNIT-7, have their say about it once the
## pilot is up, by how far out the ship died (TowReach).
func tow_home() -> void:
	if game_over_pending and not _adrift:
		return
	game_over_pending = true
	var reach := TowReach.from_home(get_tree(), ship.global_position) if ship else TowReach.Reach.MID
	var crew := _crew_about()
	current_game_state = MainGameState.GAME_OVER  # no pause menu, no drain, nothing else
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

## Behind the dark, the ship already in its berth on the new day: the glimpses, then the slip.
## The sheet is over both, so it goes clear meanwhile, but stays up: it is still dark (is_dark).
func _ride_home(session: Session, crew: bool) -> void:
	if not (_wake_enabled() or force_ride_home):
		return
	var station := get_tree().get_first_node_in_group("space_stations") as Node2D
	_fade_rect.color.a = 0.0
	await _ride.play(ship, station, crew, RobotRadio.guide_awake)
	await _day_beat.play_slip(Calendar.day, tow_slip(session, crew))
	_black_out()

## What the slip says under the day (DayBeat.slip_text).
func tow_slip(session: Session, crew: bool) -> Array:
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	var rows := []
	if crew:
		rows.append(["TOWED HOME"])
		rows.append(["TOW", "-%d CR" % session.tow_cost, Colors.DANGER])
	else:
		rows.append(["BROUGHT HOME"])
		if RobotRadio.guide_awake:
			rows.append([Names.GUIDE_SHOWN, "CHARGE LOW", Colors.DANGER])
	if gs:
		rows.append(["BATTERY", "%d%%" % roundi(gs.cell.ratio() * 100.0), Colors.GAUGE_BATTERY])
	return rows

func _crew_about() -> bool:
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	return gs == null or gs.progress.crew_about()

func _cell_depleted() -> bool:
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	return gs != null and gs.cell.is_depleted()

func _show_game_over_delayed(reason: String) -> void:
	# Let the explosion play out before the next clone comes up
	await get_tree().create_timer(3.2).timeout
	show_game_over(reason)

## The ship is lost: count it and relaunch straight away, with nothing to confirm. Once
## the next clone is up, UNIT-7 has its say about what happened.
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

## The next clone comes up at home, through the Session pipeline (Session.relaunch).
func reset_game() -> void:
	game_over_pending = false
	last_game_over_reason = ""  # a relaunch costs no Stores, whatever the reason
	clear_screen_effects()
	# A clone lost mid-diagnostic comes up locked where it left off (BootLog)
	get_tree().call_group("boot_log", "arm")
	var session := _session()
	session.live.connect(func() -> void: Sfx.play(&"respawn"))
	await session.run(session.relaunch())
	get_tree().call_group("boot_log", "begin")

## The pipeline that brings a clone up, around this scene's ship, spawner and screen.
func _session(screen: MainScreen = null) -> Session:
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	var session := Session.new(get_tree(), ship, ship_spawner, gs, screen if screen else MainScreen.new(self))
	session.live.connect(func() -> void: current_game_state = MainGameState.PLAYING)
	return session

## The spawn's cover as the player sees it: the boot terminal or the dark, then waking up.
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

## A tow's: the dark, and the ride home in it before anything comes up.
class TowScreen extends MainScreen:
	var ride := Callable()

	func uncover(booting: bool, wake: bool) -> void:
		if ride.is_valid():
			await ride.call()
		await super(booting, wake)
