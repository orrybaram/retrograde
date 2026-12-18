extends "res://scripts/Staging.gd"

const DEFAULT_PORT := 7777
# Per run: user:// is shared by every worktree, so parallel runs would clobber saves.
const SAVE_DIR := "user://playtest"

var active := false
var out_dir := ""
var failures: Array[String] = []
var staged: ScrapNode = null
var last_drops: Array[String] = []
var notes: Dictionary = {}

var _held: Dictionary = {}
var _controls_file := ""
var _settings_file := ""
var _caption: Label = null
var _action_message := ""
var _credits_shown := 0
var _server: TCPServer
var _log_file: FileAccess
var _errors := _ErrorLog.new()
var _error_log_on := false

class _ErrorLog extends Logger:
	var _lines: Array[String] = []
	var _lock := Mutex.new()

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_WARNING:
			return
		var text := rationale if rationale != "" else code
		_lock.lock()
		_lines.append("%s (%s:%d %s)" % [text, file, line, function])
		_lock.unlock()

	func lines() -> Array[String]:
		_lock.lock()
		var copy := _lines.duplicate()
		_lock.unlock()
		return copy

func _ready() -> void:
	var target := _arg_value("--playtest")
	if target == "":
		if _under_tests():
			_use_own_saves("tests")
		return
	active = true
	process_mode = Node.PROCESS_MODE_ALWAYS
	OS.add_logger(_errors)
	_error_log_on = true
	out_dir = _arg_value("--playtest-out")
	if out_dir == "":
		out_dir = ProjectSettings.globalize_path("res://.playtest")
	DirAccess.make_dir_recursive_absolute(out_dir)
	_log_file = FileAccess.open(out_dir.path_join("transcript.jsonl"), FileAccess.WRITE)
	_use_own_saves("save")
	_controls_file = "%s/controls_%d.cfg" % [SAVE_DIR, OS.get_process_id()]
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_controls_file))
	Controls.use_save_path(_controls_file)
	_settings_file = "%s/settings_%d.cfg" % [SAVE_DIR, OS.get_process_id()]
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_settings_file))
	Settings.use_path(_settings_file)
	EventBus.action_message_changed.connect(func(msg: String): _action_message = msg)
	EventBus.harvest_hit.connect(func(_s, grade: HarvestTiming.Grade, gems: Array[String], final: bool):
		last_drops = gems
		_emit({"event": "harvest_hit", "grade": HarvestTiming.Grade.keys()[grade], "gems": gems, "final": final}))
	EventBus.credits_gained.connect(func(amount: int, _at: Vector2): _credits_shown += amount)
	EventBus.scrap_delivered.connect(func(st: int): _emit({"event": "scrap_delivered", "stores": st}))

	var pace_fps := float(_arg_value("--playtest-fps", "0"))
	if pace_fps > 0.0:
		_frame_usec = int(1_000_000.0 / pace_fps)

	var timeout := float(_arg_value("--playtest-timeout", "0" if target == "serve" else "300"))
	if timeout > 0:
		get_tree().create_timer(timeout, true, false, true).timeout.connect(func():
			failures.append("watchdog: exceeded %ss" % timeout)
			_finish())

	if target == "serve":
		_serve.call_deferred(int(_arg_value("--playtest-port", str(DEFAULT_PORT))))
	else:
		_run_file.call_deferred(target)

var _pace_usec := 0
var _frame_usec := 0

func _process(_delta: float) -> void:
	if _frame_usec <= 0:
		return
	var elapsed := Time.get_ticks_usec() - _pace_usec
	if _pace_usec > 0 and elapsed < _frame_usec:
		OS.delay_usec(_frame_usec - elapsed)
	_pace_usec = Time.get_ticks_usec()

func _use_own_saves(kind: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SAVE_DIR))
	Pilots.save_file = "%s/%s_%d.cfg" % [SAVE_DIR, kind, OS.get_process_id()]
	_erase_pilots()

func _under_tests() -> bool:
	for arg in OS.get_cmdline_args():
		if arg.begins_with("res://addons/gdUnit4/"):
			return true
	return false


func _run_file(path: String) -> void:
	var f := FileAccess.open(path, FileAccess.READ)
	if not f:
		_emit({"ok": false, "error": "cannot open scenario %s" % path})
		get_tree().quit(2)
		return
	await _wait_for_main()
	var line_no := 0
	while not f.eof_reached():
		var line := f.get_line().strip_edges()
		line_no += 1
		if line == "" or line.begins_with("#"):
			continue
		var reply: Dictionary = await execute(line)
		reply["line"] = line_no
		_emit(reply)
		if reply.get("quit", false):
			break
		if not reply.get("ok", false) and not line.begins_with("assert"):
			failures.append("line %d: %s -> %s" % [line_no, line, reply.get("error", "")])
			break
	_finish()

func _serve(port: int) -> void:
	await _wait_for_main()
	_server = TCPServer.new()
	var err := _server.listen(port, "127.0.0.1")
	if err != OK:
		push_error("Playtest: cannot listen on port %d" % port)
		get_tree().quit(2)
		return
	print("PLAYTEST READY port=%d" % port)
	while true:
		if not _server.is_connection_available():
			await get_tree().process_frame
			continue
		var peer := _server.take_connection()
		var line := await _read_line(peer)
		var reply: Dictionary = await execute(line)
		_emit(reply)
		peer.put_data((JSON.stringify(reply) + "\n").to_utf8_buffer())
		peer.disconnect_from_host()
		if reply.get("quit", false):
			break
	_finish()

func _read_line(peer: StreamPeerTCP) -> String:
	var buf := PackedByteArray()
	var deadline := Time.get_ticks_msec() + 5000
	while Time.get_ticks_msec() < deadline:
		peer.poll()
		var n := peer.get_available_bytes()
		if n > 0:
			buf.append_array(peer.get_data(n)[1])
			if buf.has(10):
				break
		elif peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			break
		await get_tree().process_frame
	return buf.get_string_from_utf8().strip_edges()

func _erase_pilots() -> void:
	if Pilots.save_file == Pilots.SAVE_FILE:
		return
	for pilot in range(1, Pilots.COUNT + 1):
		Pilots.erase(pilot)

func _finish() -> void:
	_release_all()
	_erase_pilots()
	if _controls_file != "":
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_controls_file))
	if _settings_file != "":
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_settings_file))
	var summary := {"done": true, "ok": failures.is_empty(), "failures": failures, "out_dir": out_dir}
	_emit(summary)
	print("PLAYTEST %s" % ("PASSED" if failures.is_empty() else "FAILED"))
	_stop_error_log()
	get_tree().quit(0 if failures.is_empty() else 1)

func _wait_for_main() -> void:
	while get_tree().get_first_node_in_group("main") == null:
		await get_tree().process_frame
	await get_tree().process_frame


func execute(line: String) -> Dictionary:
	var sp := line.find(" ")
	var cmd := line if sp == -1 else line.substr(0, sp)
	var rest := "" if sp == -1 else line.substr(sp + 1).strip_edges()
	var args := rest.split(" ", false)
	var reply := {"cmd": line, "ok": true}
	match cmd:
		"press":
			var n := int(args[1]) if args.size() > 1 else 1
			for i in n:
				if not _key(args[0], true, reply):
					return reply
				await _frames(2)
				_key(args[0], false, reply)
				await _frames(2)
		"hold":
			if not _key(args[0], true, reply):
				return reply
			await _game_seconds(float(args[1]))
			_key(args[0], false, reply)
			await _frames(1)
		"down", "up":
			_key(args[0], cmd == "down", reply)
			await _frames(1)
		"release_all":
			_release_all()
			await _frames(1)
		"wait":
			await _game_seconds(float(args[0]))
		"face":
			await _face(args[0], float(args[1]) if args.size() > 1 else 5.0, reply)
		"frames":
			await _frames(int(args[0]))
		"wait_until":
			var parsed := _split_trailing_number(rest, 10.0)
			var start := Time.get_ticks_msec()
			var met := false
			while (Time.get_ticks_msec() - start) / 1000.0 < parsed[1] / maxf(Engine.time_scale, 0.01):
				if _truthy(_eval(parsed[0], reply)):
					met = true
					break
				await get_tree().process_frame
			reply["waited"] = (Time.get_ticks_msec() - start) / 1000.0
			if not met:
				reply["ok"] = false
				reply["error"] = reply.get("error", "timeout: %s" % parsed[0])
		"assert":
			var parts := _split_assert(rest)
			var value = _eval(parts[0], reply)
			if not _truthy(value) or reply.has("error"):
				reply["ok"] = false
				var msg := "assert failed: %s (%s) got %s" % [parts[0], parts[1], var_to_str(value)]
				reply["error"] = reply.get("error", msg)
				failures.append(msg)
		"eval":
			reply["value"] = _jsonable(_eval(rest, reply))
			reply["ok"] = not reply.has("error")
		"state":
			reply["state"] = snapshot()
		"screen":
			reply["screen"] = screen_text()
		"screenshot":
			if DisplayServer.get_name() == "headless":
				reply["skipped"] = "headless: no rendered image"
				return reply
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			if img == null or img.is_empty():
				reply["ok"] = false
				reply["error"] = "no rendered image (running --headless?)"
			else:
				var p := out_dir.path_join((args[0] if args.size() > 0 else "shot") + ".png")
				img.save_png(p)
				reply["path"] = p
		"burst":
			if DisplayServer.get_name() == "headless":
				reply["skipped"] = "headless: no rendered image"
				return reply
			var paths := []
			for i in int(args[1]):
				await RenderingServer.frame_post_draw
				var p := out_dir.path_join("%s_%02d.png" % [args[0], i])
				get_viewport().get_texture().get_image().save_png(p)
				paths.append(p)
				await _game_seconds(float(args[2]))
			reply["paths"] = paths
		"seek":
			await _seek_kind(args[0] if args.size() > 0 else "Scrap",
				int(args[1]) if args.size() > 1 and args[1].is_valid_int() else 60, reply)
		"stage_harvest":
			var want_kind := ""
			for arg in args:
				if arg.begins_with("kind:"):
					want_kind = arg.substr(5)
			await _stage_harvest(float(args[0]) if args.size() > 0 and args[0].is_valid_float() else 40.0,
				args.has("trophy"), args.has("plain"), want_kind, reply)
		"land":
			await _land(args[0], float(args[1]) if args.size() > 1 else 15.0, float(args[2]) if args.size() > 2 else 15.0, reply)
		"reload":
			await _reload(reply)
		"timescale":
			Engine.time_scale = float(args[0])
		"log":
			reply["message"] = rest
		"quit":
			reply["quit"] = true
		_:
			reply["ok"] = false
			reply["error"] = "unknown command '%s'" % cmd
	return reply


func _key(name: String, pressed: bool, reply: Dictionary) -> bool:
	var keycode := _resolve_key(name)
	if keycode == KEY_NONE:
		reply["ok"] = false
		reply["error"] = "unknown key or action '%s'" % name
		return false
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.physical_keycode = keycode
	ev.pressed = pressed
	Input.parse_input_event(ev)
	if pressed:
		_held[keycode] = true
	else:
		_held.erase(keycode)
	return true

func _resolve_key(name: String) -> Key:
	if InputMap.has_action(name):
		for ev in InputMap.action_get_events(name):
			if ev is InputEventKey:
				return ev.physical_keycode if ev.physical_keycode != KEY_NONE else ev.keycode
	var aliases := {"enter": "Enter", "esc": "Escape", "escape": "Escape", "space": "Space",
		"up": "Up", "down": "Down", "left": "Left", "right": "Right", "shift": "Shift", "tab": "Tab"}
	return OS.find_keycode_from_string(aliases.get(name.to_lower(), name))

# Unhook before engine shutdown; a registered Logger hangs exit.
func _stop_error_log() -> void:
	if _error_log_on:
		OS.remove_logger(_errors)
		_error_log_on = false

func _exit_tree() -> void:
	_stop_error_log()
	if not active:
		_erase_pilots()

# Godot releases held keys on focus loss; notify driver before game code runs.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		_stop_error_log()
	if active and what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_emit({"event": "focus_out", "held": _held.size()})
		_repress_held.call_deferred()

func _repress_held() -> void:
	for keycode in _held.keys():
		var ev := InputEventKey.new()
		ev.keycode = keycode
		ev.physical_keycode = keycode
		ev.pressed = true
		Input.parse_input_event(ev)
	Input.flush_buffered_events()

func _release_all() -> void:
	for keycode in _held.keys():
		var ev := InputEventKey.new()
		ev.keycode = keycode
		ev.physical_keycode = keycode
		ev.pressed = false
		Input.parse_input_event(ev)
	_held.clear()

func _face(group: String, tolerance: float, reply: Dictionary) -> void:
	var deadline := Time.get_ticks_msec() + 10000
	var held := ""
	while Time.get_ticks_msec() < deadline:
		var target = nearest(group)
		if target == null:
			reply["ok"] = false
			reply["error"] = "nothing visible in group '%s'" % group
			break
		var bearing: float = target["bearing_deg"]
		reply["bearing_deg"] = bearing
		var want := "" if absf(bearing) <= tolerance else ("turn_right" if bearing > 0 else "turn_left")
		if want != held:
			if held != "":
				_key(held, false, reply)
			if want != "":
				_key(want, true, reply)
			held = want
		if want == "":
			break
		await get_tree().physics_frame
	if held != "":
		_key(held, false, reply)
		reply["ok"] = false
		reply["error"] = "face timed out at bearing %s" % reply.get("bearing_deg")
	await _frames(1)

func _land(planet_name: String, descent: float, timeout: float, reply: Dictionary) -> void:
	var p := planet(planet_name)
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if not p or not ship:
		reply["ok"] = false
		reply["error"] = "land: no planet '%s' or no ship" % planet_name
		return
	var deadline := Time.get_ticks_msec() + int(timeout * 1000.0)
	var thrusting := false
	var fastest := 0.0
	while Time.get_ticks_msec() < deadline and state_name() == "FlyingState":
		var up := p.global_position.direction_to(ship.global_position)
		var falling := -(ship.linear_velocity - p.linear_velocity).dot(up)
		fastest = maxf(fastest, falling)
		var want := falling > descent
		if want != thrusting:
			_key("thrust", want, reply)
			thrusting = want
		await get_tree().physics_frame
	if thrusting:
		_key("thrust", false, reply)
	await _frames(2)
	reply["state"] = state_name()
	reply["max_descent"] = snappedf(fastest, 0.1)
	if state_name() != "PlanetLandedState":
		reply["ok"] = false
		reply["error"] = "land: ended in %s" % state_name()

func _deep_count(kind: String) -> int:
	var total := 0
	for node in get_tree().get_nodes_in_group("resource_nodes"):
		if node is ScrapNode and (node as ScrapNode).kind == kind and (node as OrbitalNode).spawner_key != "":
			total += 1
	return total

const SEEK_PLANET_CLEARANCE := 60000.0

func _seek_kind(kind: String, hops: int, reply: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 90210
	for i in hops:
		warp_to(Vector2.RIGHT.rotated(rng.randf() * TAU) * rng.randf_range(60000.0, 250000.0))
		for _f in 24:
			await get_tree().process_frame
		var planet: Variant = nearest("planets")
		if planet != null and float(planet["distance"]) < SEEK_PLANET_CLEARANCE:
			continue
		if _deep_count(kind) > 0:
			var found := nearest_kind(kind)
			if found:
				warp_to(found.global_position + Vector2(120, 0))
				for _s in OrbitalNode.DISTANT_UPDATE_INTERVAL + 2:
					await get_tree().physics_frame
				if not is_instance_valid(found) or _deep_count(kind) == 0:
					continue
				reply["at"] = [found.global_position.x, found.global_position.y]
			reply["hops"] = i + 1
			reply["found"] = kind
			return
	reply["ok"] = false
	reply["error"] = "seek: no %s found in %d hops" % [kind, hops]

func _stage_harvest(dist: float, trophy: bool, plain: bool, want_kind: String, reply: Dictionary) -> void:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	var scrap: ScrapNode = null
	var best := INF
	for n in get_tree().get_nodes_in_group("resource_nodes"):
		if n is ScrapNode and n.get_parent() != ResourceNodePool and not n._is_depleted and n.amount > 0:
			if want_kind != "" and (n as ScrapNode).kind != want_kind:
				continue
			if want_kind == "" and n is DebrisNode:
				continue
			if SonarPulse.out_of_layer(n):
				continue
			var d := ship.global_position.distance_squared_to(n.global_position)
			if d < best:
				best = d
				scrap = n
	if not ship or not scrap:
		reply["ok"] = false
		reply["error"] = "stage_harvest: no ship or no live %s node" % (want_kind if want_kind != "" else "scrap")
		return
	get_tree().root.get_node("RobotRadio").mark_seen(ScrapNode.CUT_EXPLAINED)
	if not scrap.revealed:
		scrap.reveal(false)
	if trophy and not scrap.is_trophy:
		scrap.is_trophy = true
	if plain and scrap.is_trophy:
		scrap.is_trophy = false
		scrap.hits_left = ScrapNode.NORMAL_HITS
		scrap.health_component.reset()
	if ship.state_machine.get_current_state_name() != "FlyingState":
		ship.state_machine.change_state("FlyingState")
	scrap._cached_in_range = true
	for i in 120:
		if i > 3 and scrap._state_machine.get_current_state_name() == "ScrapInRangeState":
			break
		var vel := scrap.get_orbital_velocity()
		var approach := vel.normalized() if vel.length() > 1.0 else Vector2.RIGHT
		var pos := scrap.global_position - approach * dist
		var xform := Transform2D(approach.angle(), pos)
		PhysicsServer2D.body_set_state(ship.get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM, xform)
		PhysicsServer2D.body_set_state(ship.get_rid(), PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY, vel)
		PhysicsServer2D.body_set_state(ship.get_rid(), PhysicsServer2D.BODY_STATE_ANGULAR_VELOCITY, 0.0)
		await get_tree().physics_frame
	staged = scrap
	if not scrap.harvest_stopped.is_connected(_on_staged_event):
		for sig in ["harvest_started", "harvest_stopped", "resource_depleted"]:
			scrap.connect(sig, _on_staged_event.bind(sig, scrap))
	reply["scrap"] = str(scrap.name)
	reply["trophy"] = scrap.is_trophy
	reply["scrap_state"] = scrap._state_machine.get_current_state_name()
	if reply["scrap_state"] != "ScrapInRangeState":
		reply["ok"] = false
		reply["error"] = "stage_harvest: scrap is %s, expected ScrapInRangeState" % reply["scrap_state"]

func _on_staged_event(sig: String, scrap: ScrapNode) -> void:
	_emit({"event": sig, "t": Time.get_ticks_msec(), "hits_left": scrap.hits_left,
		"action_pressed": Input.is_action_pressed("action"),
		"dist": snappedf(scrap.global_position.distance_to(get_tree().get_first_node_in_group("ship").global_position), 0.1)})

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _game_seconds(sec: float) -> void:
	# Ignores pause, or a wait deadlocks on a paused menu.
	await get_tree().create_timer(sec, true, false, false).timeout

const _EXPR_NAMES := ["ship", "main", "gs", "bus", "pt", "Names"]
const _NAMES := {"STATION": Names.STATION, "GUIDE": Names.GUIDE}

func _eval(src: String, reply: Dictionary) -> Variant:
	var expr := Expression.new()
	if expr.parse(src, PackedStringArray(_EXPR_NAMES)) != OK:
		reply["error"] = "parse error: %s" % expr.get_error_text()
		return null
	var tree := get_tree()
	var value = expr.execute([
		tree.get_first_node_in_group("ship"),
		tree.get_first_node_in_group("main"),
		tree.get_first_node_in_group("game_state"),
		EventBus, self, _NAMES,
	], self, false)
	if expr.has_execute_failed():
		reply["error"] = "eval error: %s" % expr.get_error_text()
		return null
	return value

func _truthy(v: Variant) -> bool:
	match typeof(v):
		TYPE_NIL:
			return false
		TYPE_BOOL, TYPE_INT, TYPE_FLOAT:
			return bool(v)
		TYPE_STRING, TYPE_STRING_NAME:
			return str(v) != ""
		TYPE_OBJECT:
			return is_instance_valid(v)
	return true

func _split_trailing_number(s: String, default: float) -> Array:
	var sp := s.rfind(" ")
	if sp != -1 and s.substr(sp + 1).is_valid_float():
		return [s.substr(0, sp).strip_edges(), float(s.substr(sp + 1))]
	return [s, default]

func _split_assert(s: String) -> Array:
	if s.ends_with("\""):
		var q := s.rfind("\"", s.length() - 2)
		if q > 0:
			return [s.substr(0, q).strip_edges(), s.substr(q + 1, s.length() - q - 2)]
	return [s, s]

func snapshot() -> Dictionary:
	var tree := get_tree()
	var main := tree.get_first_node_in_group("main")
	var ship := tree.get_first_node_in_group("ship") as Ship
	var gs := tree.get_first_node_in_group("game_state") as GameState
	var s := {
		"time_ms": Time.get_ticks_msec(),
		"paused": tree.paused,
		"main_state": main.MainGameState.keys()[main.current_game_state] if main else null,
		"ui_open": visible_ui(),
		"action_message": _action_message,
		"stores": gs.stores if gs else null,
		"cell": {"left": snappedf(gs.cell.left, 0.1), "reserve": snappedf(gs.cell.reserve, 0.1),
				"level": gs.cell.level(), "ceiling": snappedf(gs.cell.aux_ceiling(), 0.001),
				"depleted": gs.cell.is_depleted()} if gs else null,
		"day": Calendar.day,
		"scrap_blocks": blocks().size(),
		"void": {
			"inside": VoidZone.is_inside(),
			"depth": snappedf(VoidZone.depth, 0.001),
			"shroud": snappedf(VoidZone.shroud, 0.001),
			"distance_left": snappedf(VoidZone.distance_left(), 1.0) if VoidZone.is_inside() else -1.0,
		},
	}
	if gs:
		var d := big_derelict()
		var inside := interior()
		s["story"] = {
			"stage": Progress.Stage.keys()[gs.progress.stage()],
			"storm_hit": gs.progress.flagged(Progress.STORM_HIT),
			"guide_awake": RobotRadio.guide_awake,
			"crew_off": RobotRadio.crew_off,
			"crew_signal": snappedf(RobotRadio.crew_signal, 0.001),
			"crew_ships": crew_ships().size(),
			"derelict": {
				"heard": d.heard, "boarded": d.is_boarded(),
				"computer_read": d.is_computer_read(),
				"pinned": d._minimap_target != null and d._minimap_target.is_minimap_visible(),
			} if d else null,
			"interior_depth": snappedf(inside.depth(), 0.001) if inside else -1.0,
			"aftermath": aftermath_state(gs),
		}
	if ship:
		s["ship"] = {
			"state": state_name(),
			"position": _jsonable(ship.global_position),
			"velocity": _jsonable(ship.linear_velocity),
			"speed": snappedf(ship.linear_velocity.length(), 0.1),
			"rotation_deg": snappedf(rad_to_deg(ship.global_rotation), 0.1),
			"fuel": snappedf(ship.drive.fuel, 0.1),
			"max_fuel": ship.drive.max_fuel,
			"carrying": ship.freight.label if ship.is_carrying() else "",
			"sonar": ship.sonar != null and ship.sonar.charging,
		}
		s["nearest"] = {
			"planet": nearest("planets"),
			"space_port": nearest("space_ports"),
			"space_station": nearest("space_stations"),
			"resource": nearest("resource_nodes"),
		}
		var target := NavSystem.get_target()
		if target:
			var sol := TrackingSolution.solve(ship.global_position, ship.linear_velocity, target.get_position(), target.get_velocity())
			s["tracking"] = {
				"label": target.get_label(),
				"distance": snappedf(sol.distance, 0.1),
				"closing_speed": snappedf(sol.closing_speed, 0.1),
				"drift_speed": snappedf(sol.drift_speed, 0.1),
				"eta": null if is_inf(sol.eta) else snappedf(sol.eta, 0.1),
			}
	return s

func aftermath_state(gs: GameState) -> Dictionary:
	var mounts := {}
	for node in get_tree().get_nodes_in_group("mounts"):
		var m := node as Mount
		if m:
			mounts[m.section] = {"seated": m.seated, "piece_out": m._find_section() != null}
	var nudge := get_tree().get_first_node_in_group("nudges")
	var shower := get_tree().get_first_node_in_group(MeteorShower.GROUP) as MeteorShower
	var aftermath := StormAftermath.find(get_tree())
	return {
		"runs": aftermath.runs if aftermath else 0,
		"seated_sections": gs.progress.list(Progress.SEATED_SECTIONS),
		"found_sections": gs.progress.list(Progress.FOUND_SECTIONS),
		"core_started": gs.progress.flagged(Progress.CORE_STARTED),
		"empty_roll_call": gs.progress.flagged(Progress.EMPTY_ROLL_CALL),
		"mounts": mounts,
		"wing_off_true": snappedf(nudge.off_true(), 0.001) if nudge and nudge.has_method("off_true") else null,
		"core_lit": pt_core_started(),
		"station_powered": get_tree().get_first_node_in_group("station_power").powered if get_tree().get_first_node_in_group("station_power") else null,
		"meteors": shower.meteors.size() if shower else 0,
		"shower_age": snappedf(shower.age, 0.1) if shower else -1.0,
		"goal": Objectives.current(gs.progress, gs.stores, {}).get("text", ""),
	}

func pt_core_started() -> Variant:
	var core := get_tree().get_first_node_in_group("core_housing") as CoreHousing
	return core.started if core else null

func save_now() -> void:
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if gs and ship:
		Save.save(gs, ship)

func remember(key: String, value: Variant) -> Variant:
	notes[key] = value
	return value

func recall(key: String, fallback: Variant = null) -> Variant:
	return notes.get(key, fallback)

func time_scale() -> float:
	return Engine.time_scale

func snapshot_bodies() -> Dictionary:
	var out := {}
	for p in get_tree().get_nodes_in_group("planets"):
		var parent := (p as Node).get_parent() as Planet
		var moon := parent != null and parent.planet_type != Planet.PlanetType.SUN
		out["%s:%d" % ["moon" if moon else "planet", p.get_instance_id()]] = (p as Node2D).global_position
	for group in ["space_stations", "space_ports", "gates", "resource_nodes"]:
		for n in get_tree().get_nodes_in_group(group):
			if n is Node2D:
				out["%s:%d" % [group, n.get_instance_id()]] = (n as Node2D).global_position
	var field := EncounterField.get_instance(get_tree())
	if field:
		for c in field.contacts_in_range(Vector2.ZERO, INF):
			out["contact:%d" % c.get_instance_id()] = c.position()
	return out

func bodies_moved_since(snap: Dictionary) -> Dictionary:
	var now := snapshot_bodies()
	var kinds := {}
	var moved := 0
	var missing := 0
	var sample: Array[String] = []
	for key: String in snap:
		var kind := key.get_slice(":", 0)
		kinds[kind] = int(kinds.get(kind, 0)) + 1
		if not now.has(key):
			missing += 1
		elif (now[key] as Vector2).distance_to(snap[key]) > 0.01:
			moved += 1
		else:
			continue
		if sample.size() < 8:
			sample.append(key)
	return {"count": snap.size(), "kinds": kinds, "moved": moved, "missing": missing, "sample": sample}

func whereabouts() -> String:
	return Whereabouts.of(get_tree().get_first_node_in_group("ship") as Ship)

func refusal() -> String:
	return Whereabouts.refusal(get_tree().get_first_node_in_group("ship") as Ship)

func pilot(number: int) -> Dictionary:
	return Pilots.card(number)

func save_hash(number: int) -> String:
	return FileAccess.get_md5(Pilots.save_path(number))

func _reload(reply: Dictionary) -> void:
	if not Save.save_exists():
		reply["ok"] = false
		reply["error"] = "reload: no save file yet"
		return
	var main := get_tree().get_first_node_in_group("main")
	await main.load_game()
	await _frames(2)
	reply["state"] = state_name()

func save_exists() -> bool:
	return Save.save_exists()

func caption(text: String) -> void:
	var label := _caption
	if not is_instance_valid(label):
		var layer := CanvasLayer.new()
		layer.layer = 100
		layer.name = "CaptionLayer"
		add_child(layer)
		label = Label.new()
		label.name = "Caption"
		label.set_anchors_preset(Control.PRESET_TOP_LEFT)
		label.offset_left = 16
		label.offset_top = 16
		label.add_theme_font_size_override("font_size", 16)
		label.add_theme_color_override("font_color", Colors.PRIMARY)
		var box := StyleBoxFlat.new()
		box.bg_color = Colors.UI_BACKGROUND
		box.border_color = Colors.UI_BORDER
		box.set_border_width_all(2)
		box.set_content_margin_all(10)
		label.add_theme_stylebox_override("normal", box)
		layer.add_child(label)
		_caption = label
	label.text = text
	label.visible = text != ""

func goal() -> String:
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	if gs == null:
		return ""
	return Objectives.current(gs.progress, gs.stores,
			Objectives.next_gate(get_tree().get_nodes_in_group("gates")))["text"]

func popup_stores() -> int:
	return _credits_shown

func state_name() -> String:
	var ship := get_tree().get_first_node_in_group("ship")
	return ship.state_machine.get_current_state_name() if ship and ship.state_machine else ""

func visible_ui() -> Array:
	var names := []
	for c in _ui_panels():
		if c.visible and c.name != "HUD" and c.name != "IndicatorManager":
			names.append(str(c.name))
	return names

func controls_ui() -> ControlsUI:
	for n in get_tree().get_nodes_in_group("controls_ui"):
		if n.is_visible_in_tree():
			return n
	return null

func screen_text() -> Dictionary:
	var out := {}
	for c in _ui_panels():
		if not c.visible:
			continue
		var lines := []
		_collect_text(c, lines)
		if not lines.is_empty():
			out[str(c.name)] = lines
	return out

func nearest(group: String) -> Variant:
	var ship := get_tree().get_first_node_in_group("ship") as Node2D
	if not ship:
		return null
	var best: Node2D = null
	var best_d := INF
	for n in get_tree().get_nodes_in_group(group):
		if n is Node2D and n.is_visible_in_tree():
			var d := ship.global_position.distance_to(n.global_position)
			if d < best_d:
				best_d = d
				best = n
	if not best:
		return null
	var to := best.global_position - ship.global_position
	var nose := Vector2.RIGHT.rotated(ship.global_rotation)
	return {
		"name": str(best.name),
		"distance": snappedf(best_d, 0.1),
		"bearing_deg": snappedf(rad_to_deg(nose.angle_to(to)), 0.1),
	}

func _ui_panels() -> Array:
	var main := get_tree().get_first_node_in_group("main")
	var layer := main.get_node_or_null("%UI") if main else null
	return layer.get_children().filter(func(c): return c is CanvasItem) if layer else []

func _collect_text(node: Node, lines: Array) -> void:
	if (node is CanvasItem or node is CanvasLayer) and not node.visible:
		return
	var text := ""
	if node is RichTextLabel:
		text = node.get_parsed_text()
	elif node is Label or node is Button:
		text = node.text
	text = text.strip_edges()
	var hidden: bool = node is CanvasItem and node.modulate.a < 0.05
	if text != "" and not hidden and not text.contains("█"):
		lines.append(text)
	for c in node.get_children():
		_collect_text(c, lines)

func _jsonable(v: Variant) -> Variant:
	match typeof(v):
		TYPE_VECTOR2, TYPE_VECTOR2I:
			return [snappedf(v.x, 0.1), snappedf(v.y, 0.1)]
		TYPE_OBJECT:
			return str(v)
		TYPE_DICTIONARY, TYPE_ARRAY, TYPE_STRING, TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_NIL:
			return v
	return var_to_str(v)

func _emit(reply: Dictionary) -> void:
	var line := JSON.stringify(reply)
	print("PT ", line)
	if _log_file:
		_log_file.store_line(line)
		_log_file.flush()

func _arg_value(key: String, default := "") -> String:
	for a in OS.get_cmdline_user_args():
		if a == key:
			return "1"
		if a.begins_with(key + "="):
			return a.substr(key.length() + 1)
	return default

func engine_errors() -> Array[String]:
	return _errors.lines()
