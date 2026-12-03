extends DockingState
class_name LandedState

## Handles docking behavior when the ship is docked to a dockable entity.

## The port docked at (a Dockable).
var locked_dockable: Node2D = null
var locked_offset_from_target: Vector2 = Vector2.ZERO
var _docking_start_time: float = 0.0
var _docking_animation_duration: float = 0.5  # Duration of smooth docking animation
var _initial_ship_position: Vector2 = Vector2.ZERO
var _initial_ship_rotation: float = 0.0
var _dialogue = null  # SpacePortDialogue
var _terminal: CoreTerminal = null
## SRV-7 coming alive, watched: holds the controls and the camera while it plays.
var _cinematic: WakeCinematic = null
var _refueling := false
## Where this dock's fill stops: SRV-7's free half (Drive.free_floor).
var _refuel_target := 0.0
## Docked at a running SRV-7, it spends Stores on the ship with no menu (issue #137): the tank
## is topped up past the free half, as far as the Stores allow. (There is no hull to
## patch: a hit costs the Aux cell, Ship.take_damage.)
var _topping_up := false
var _gs: GameState = null
## Stores spent but not yet taken off the count: a fuel point costs a fraction
## of a Store per frame, and only whole Stores come off.
var _owed := 0.0
## Woken on the berth in the prologue (spawned there): the shift starts by undocking, so
## the port offers nothing - no prompt, and `action` opens no menu - until the ship leaves.
var _quiet_berth := false

## Seconds for a port to fill an empty tank; the free half takes half of that.
const REFUEL_TIME := 12.0

## Docked: `action` is the port's key, not the sonar's.
func allows_sonar() -> bool:
	return false

func enter() -> void:
	super.enter()

	if not is_ship_valid():
		return

	# What Ship.dock_at staged: the port, and whether to skip the approach (spawning)
	var staged := _take_staged()
	var port := staged[0] as Node2D
	var instant: bool = staged[1]

	if port == null:
		# Nothing to dock at, go back to flying
		_exit_to_flying()
		return

	locked_dockable = port
	_quiet_berth = instant and _in_prologue()
	locked_offset_from_target = Vector2.ZERO  # Will be calculated on first frame
	NavSystem.docked_at(port)  # the dock the tracker pointed at is reached
	ship.drift_spin = 0.0  # docked is under control, whatever it was doing before

	if instant:
		# Instant dock: skip animation by setting start time far in the past
		_docking_start_time = 0.0
		_initial_ship_position = ship.global_position
		_initial_ship_rotation = ship.rotation
	else:
		# Normal dock: animate from current position
		_docking_start_time = Time.get_ticks_msec() / 1000.0
		_initial_ship_position = ship.global_position
		_initial_ship_rotation = ship.rotation

	# Clear docking action message since we're now docked
	EventBus.action_message_changed.emit("")

	# Zoom camera in when docked
	if ship.camera:
		ship.camera.zoom_camera_in(Vector2(2.5, 2.5))
	
	var gs = ship.get_tree().get_first_node_in_group("game_state") as GameState

	# Space ports: top the tank up to SRV-7's free half; a running one then spends Stores on
	# the ship. The rings refill when a day starts, not on docking (OrbitalRingSpawner).
	var at_port := locked_dockable.is_in_group("space_ports")
	# A port nobody runs spends nothing (SpacePort.is_open).
	var port_open := at_port and _port_is_open()
	if at_port:
		_start_refuel(gs)
		if port_open:
			_start_service(gs)

	# Auto-save on landing (wait a frame to ensure position is set)
	await ship.get_tree().process_frame
	_autosave()

	# Automatically open SpacePort dialogue if docked to a SpacePort (but not on spawn).
	# A closed port is met by nobody but the core's own console, which says what is wrong
	# with the station.
	if not instant and port_open:
		if locked_dockable and is_instance_valid(locked_dockable):
			_open_spaceport_dialogue()
	elif instant and port_open:
		_show_dock_message()
	elif _core_cold():
		# SRV-7's core cold, whole or still in pieces: the dock's console is the only thing
		# awake. It lists what is missing, and once nothing is, it is what docking was for.
		if instant:
			_show_terminal_message()
		else:
			_open_core_terminal()
	elif at_port:
		# A dead port with no core behind it: somewhere to sleep, and nothing else
		if instant:
			_show_dock_message()
		else:
			_open_spaceport_dialogue()

func exit() -> void:
	super.exit()
	_refueling = false
	_quiet_berth = false
	_refuel_target = 0.0
	_topping_up = false
	_settle()
	_gs = null
	_end_cinematic()
	_close_core_terminal()
	# Close dialogue if open
	if _dialogue and is_instance_valid(_dialogue):
		if _dialogue.dialogue_closed.is_connected(_on_dialogue_closed):
			_dialogue.dialogue_closed.disconnect(_on_dialogue_closed)
		if _dialogue.rest_requested.is_connected(_on_rest_requested):
			_dialogue.rest_requested.disconnect(_on_rest_requested)
		if _dialogue.has_signal("purchased") and _dialogue.purchased.is_connected(_autosave):
			_dialogue.purchased.disconnect(_autosave)
		_dialogue.close_dialogue()
	_dialogue = null
	locked_dockable = null
	locked_offset_from_target = Vector2.ZERO
	_docking_start_time = 0.0
	_initial_ship_position = Vector2.ZERO
	_initial_ship_rotation = 0.0

	# Clear action message
	EventBus.action_message_changed.emit("")

	# Zoom camera out when undocking
	if ship and ship.camera:
		ship.camera.zoom_camera_out()

## `action` opens the dock's menu, or the core's console. Only a press no open menu took
## (every menu marks its keys handled), so SPACE or A on a menu row is that row's, and
## never also closes the menu under it or reopens one it just closed.
func _unhandled_input(event: InputEvent) -> void:
	if not _is_current() or not is_ship_valid() or Rest.is_resting() or _cinematic_playing():
		return
	if event.is_action_pressed(&"action") and not event.is_echo():
		if _quiet_berth:
			return
		if _core_cold():
			_toggle_core_terminal()
		else:
			_toggle_dialogue()
		get_viewport().set_input_as_handled()

## What the ship rides when the day turns (Ship.ride_day): the port.
func day_anchor() -> Node2D:
	return locked_dockable if is_instance_valid(locked_dockable) else null

## The day moved the port by `shift`; the approach's start moves with it. The lock's
## offset is from the port, so it needs nothing.
func carried_by_day(shift: Vector2) -> void:
	_initial_ship_position += shift

func _is_current() -> bool:
	var machine := get_parent() as StateMachine
	return machine != null and machine.current_state == self

func physics_process(delta: float) -> void:
	if not is_ship_valid():
		return
	
	# Sample input to check if player wants to take off
	ship.want_thrust = Input.is_action_pressed("thrust")
	ship.want_reverse_thrust = Input.is_action_pressed("reverse_thrust")
	
	# Release lock if thrusting - transition back to FlyingState
	# Don't allow takeoff if any UI is open (dialogue, terminal)
	var is_ui_blocking = (_dialogue and _dialogue.visible) or _is_terminal_open() or Rest.is_resting() or _cinematic_playing()
	if (ship.want_thrust or ship.want_reverse_thrust) and not is_ui_blocking:
		_exit_to_flying()
		return
	
	_service(delta)

	# Reset camera shake (the wake's cinematic has the camera while it plays)
	if ship.camera and not _cinematic_playing():
		ship.camera_shake_time = 0.0
		ship.damage_shake_time = 0.0
		ship.damage_shake_current_intensity = 0.0
		if ship.camera.offset != ship.camera_base_offset:
			ship.camera.offset = ship.camera.offset.lerp(ship.camera_base_offset, delta * 5.0)
	
	# Check if dockable is still valid and close enough
	if not locked_dockable or not is_instance_valid(locked_dockable):
		_exit_to_flying()
		return
	
	var dock_pos = locked_dockable.get_dock_position()
	var distance_to_dock = ship.global_position.distance_to(dock_pos)
	
	# If too far from dock, unlock
	if distance_to_dock > locked_dockable.get_dock_distance():
		_exit_to_flying()
		return

func integrate_forces(state: PhysicsDirectBodyState2D) -> void:
	if not is_ship_valid() or not locked_dockable or not is_instance_valid(locked_dockable):
		return
	
	var current_time = Time.get_ticks_msec() / 1000.0
	var time_since_dock = current_time - _docking_start_time
	var animation_progress = min(1.0, time_since_dock / _docking_animation_duration)
	
	# Get dock position and velocity from dockable
	var target_pos = locked_dockable.get_dock_position()
	var target_vel = locked_dockable.get_dock_velocity()
	var target_rotation = Dockable.ship_rotation(locked_dockable)  # across the dock surface
	
	# If we just locked, calculate offset to preserve X position and set Y flush on dock
	if locked_offset_from_target == Vector2.ZERO:
		# Transform ship position into dockable's local space to account for rotation
		var dockable_transform = locked_dockable.global_transform
		var ship_local_pos = dockable_transform.affine_inverse() * state.transform.origin
		# In local space, dock center is at (0, 0), so preserve X and set Y to -20
		locked_offset_from_target = Vector2(ship_local_pos.x, -20)
		# Transform offset back to world space
		locked_offset_from_target = dockable_transform.basis_xform(locked_offset_from_target)
	
	# Calculate desired position (target + offset), stood further off the pad by however far
	# the fitted parts reach aft of the hull - read live, so fitting one while docked moves
	# the ship out rather than sinking its tail into the pad
	# (in world px: SRV-7's port is scaled, so not through its transform)
	var stand_off := Vector2(0, -ship.aft_overhang).rotated(locked_dockable.global_rotation)
	var desired_pos = target_pos + locked_offset_from_target + stand_off
	
	# Smooth docking animation: lerp position and rotation during animation phase
	if animation_progress < 1.0:
		# Smoothly interpolate position
		var lerped_pos = _initial_ship_position.lerp(desired_pos, animation_progress)
		state.transform.origin = lerped_pos
		
		# Smoothly interpolate rotation
		var lerped_rotation = lerp_angle(_initial_ship_rotation, target_rotation, animation_progress)
		var cos_r = cos(lerped_rotation)
		var sin_r = sin(lerped_rotation)
		state.transform.x = Vector2(cos_r, sin_r)
		state.transform.y = Vector2(-sin_r, cos_r)
	else:
		# Animation complete - use rigid locking
		state.transform.origin = desired_pos
		var cos_r = cos(target_rotation)
		var sin_r = sin(target_rotation)
		state.transform.x = Vector2(cos_r, sin_r)
		state.transform.y = Vector2(-sin_r, cos_r)
	
	# Set velocity to match dockable
	state.linear_velocity = target_vel
	state.angular_velocity = 0.0

## Whether the port the ship is docked to is open for business. A dockable that is not a
## port at all is not, and neither is a port with nobody awake to run it.
func _port_is_open() -> bool:
	if not locked_dockable or not is_instance_valid(locked_dockable):
		return false
	if not locked_dockable.is_in_group("space_ports"):
		return false
	var port := locked_dockable as SpacePort
	return port != null and port.is_open()

## Docked at a port at all, open or not: every port offers REST and DEPART.
func _at_port() -> bool:
	return locked_dockable != null and is_instance_valid(locked_dockable) \
		and locked_dockable.is_in_group("space_ports")

func _open_spaceport_dialogue() -> void:
	# A closed port's dialogue is only REST and DEPART (SpacePortDialogue)
	if not _at_port():
		return

	# Find the SpacePort from the group (locked_dockable IS the SpacePort node)
	var space_ports = ship.get_tree().get_nodes_in_group("space_ports")
	var spaceport: SpacePort = null
	for sp in space_ports:
		if sp == locked_dockable:
			spaceport = sp as SpacePort
			break
	
	if not spaceport:
		return
	
	# Find dialogue in scene tree if not already cached
	if not _dialogue or not is_instance_valid(_dialogue):
		# Get the current scene (Main node)
		var current_scene = ship.get_tree().current_scene
		if current_scene:
			_dialogue = current_scene.get_node_or_null("%SpacePortDialogue")
	
	if _dialogue and _dialogue.has_method("open_dialogue"):
		if not _dialogue.dialogue_closed.is_connected(_on_dialogue_closed):
			_dialogue.dialogue_closed.connect(_on_dialogue_closed)
		if _dialogue.has_signal("rest_requested") and not _dialogue.rest_requested.is_connected(_on_rest_requested):
			_dialogue.rest_requested.connect(_on_rest_requested)
		if _dialogue.has_signal("purchased") and not _dialogue.purchased.is_connected(_autosave):
			_dialogue.purchased.connect(_autosave)
		_dialogue.open_dialogue(spaceport)

func _toggle_dialogue() -> void:
	if not _at_port():
		return

	# Find dialogue in scene tree if not already cached
	if not _dialogue or not is_instance_valid(_dialogue):
		# Get the current scene (Main node)
		var current_scene = ship.get_tree().current_scene
		if current_scene:
			_dialogue = current_scene.get_node_or_null("%SpacePortDialogue")
	
	if _dialogue and _dialogue.has_method("open_dialogue"):
		if not _dialogue.dialogue_closed.is_connected(_on_dialogue_closed):
			_dialogue.dialogue_closed.connect(_on_dialogue_closed)
		if _dialogue.has_signal("rest_requested") and not _dialogue.rest_requested.is_connected(_on_rest_requested):
			_dialogue.rest_requested.connect(_on_rest_requested)
		if _dialogue.has_signal("purchased") and not _dialogue.purchased.is_connected(_autosave):
			_dialogue.purchased.connect(_autosave)
		if _dialogue.visible:
			_dialogue.close_dialogue()
		else:
			# Find the SpacePort from the group (locked_dockable IS the SpacePort node)
			var space_ports = ship.get_tree().get_nodes_in_group("space_ports")
			var spaceport: SpacePort = null
			for sp in space_ports:
				if sp == locked_dockable:
					spaceport = sp as SpacePort
					break

			if spaceport:
				_dialogue.open_dialogue(spaceport)

## Tops the tank up to SRV-7's free half, if it is below it. A cold SRV-7 gives nothing,
## and a tank already past half is left alone.
func _start_refuel(gs: GameState) -> void:
	_refuel_target = ship.drive.free_floor(gs)
	_refueling = ship.drive.fuel < _refuel_target

func _refuel(delta: float) -> void:
	ship.drive.refuel(ship.drive.max_fuel / REFUEL_TIME * delta, _refuel_target)
	if ship.drive.fuel >= _refuel_target:
		_refueling = false
		_autosave()

## One frame of the dock's work: the free half fills first; Stores go to the tank past
## half once the free fill has stopped. Nothing fills while the Aux cell is spent: it waits
## for the pilot to rest, then goes on.
func _service(delta: float) -> void:
	if ship.gs and ship.gs.cell.is_exhausted():
		return
	if _refueling:
		_refuel(delta)
	elif _topping_up:
		_top_up(delta)

## Start spending Stores on the tank. With no Stores, or a full tank, nothing happens.
func _start_service(gs: GameState) -> void:
	if not is_ship_valid() or gs == null or gs.stores <= 0:
		return
	# While the store is open the credits are for it: SRV-7 gives its free half and no more
	if DockStore.is_open(gs):
		return
	_gs = gs
	_owed = 0.0
	_topping_up = ship.drive.fuel < ship.drive.max_fuel

func _top_up(delta: float) -> void:
	var cost := Economy.REFUEL_COST_PER_POINT
	var drive := ship.drive
	var points := drive.refuel(minf(drive.max_fuel / REFUEL_TIME * delta, _affordable(cost)))
	if points > 0.0:
		_charge(points * cost)
	if drive.fuel >= drive.max_fuel or _affordable(cost) <= AFFORD_EPSILON:
		_topping_up = false
		_finish_service()

## Below this many points, the Stores are spent.
const AFFORD_EPSILON := 0.0001

## How many points at `cost` each the Stores still cover.
func _affordable(cost: float) -> float:
	if _gs == null:
		return 0.0
	return maxf(0.0, (float(_gs.stores) - _owed) / cost)

## Run up `amount` Stores; whole Stores come off the count as they add up, so the HUD
## ticks down while the gauges fill.
func _charge(amount: float) -> void:
	_owed += amount
	var whole := int(floor(_owed))
	if whole > 0 and _gs:
		_gs.stores = maxi(0, _gs.stores - whole)
		_owed -= whole

## Take the last fraction of a Store for what was bought. A fraction never costs a Store
## the ship could not afford: spending is capped at what the Stores cover.
func _settle() -> void:
	if _gs and _owed > AFFORD_EPSILON:
		_gs.stores = maxi(0, _gs.stores - int(ceil(_owed - AFFORD_EPSILON)))
	_owed = 0.0

func _finish_service() -> void:
	_settle()
	_autosave()

func _autosave() -> void:
	if not is_ship_valid():
		return
	var gs = ship.get_tree().get_first_node_in_group("game_state") as GameState
	if not gs:
		return
	var hud = ship.get_tree().get_first_node_in_group("hud") as Control
	if hud and hud.has_method("show_saving_indicator"):
		hud.show_saving_indicator()
	Save.save(gs, ship)
	if hud and hud.has_method("hide_saving_indicator"):
		await ship.get_tree().create_timer(0.5).timeout
		if is_instance_valid(hud):
			hud.hide_saving_indicator()

# --- SRV-7's core terminal -------------------------------------------------------

## The core behind the port the ship is docked to, if that port is on a station with one.
func _port_core() -> CoreHousing:
	if not locked_dockable or not is_instance_valid(locked_dockable):
		return null
	var node: Node = locked_dockable.get_parent()
	while node:
		var core := node.get_node_or_null("CoreHousing") as CoreHousing
		if core:
			return core
		node = node.get_parent()
	return null

## Docked at a port nobody runs yet, on a station whose core has not started: whole and
## waiting, or still in pieces. Either way the dock's console is what answers.
func _core_cold() -> bool:
	if _port_is_open() or not _at_port():
		return false
	var core := _port_core()
	return core != null and not core.started and not core.is_starting()

func _find_terminal() -> CoreTerminal:
	if not _terminal or not is_instance_valid(_terminal):
		_terminal = ship.get_tree().get_first_node_in_group("core_terminal") as CoreTerminal
	return _terminal

func _open_core_terminal() -> void:
	var terminal := _find_terminal()
	if not terminal:
		return
	if not terminal.reboot_requested.is_connected(_on_reboot_requested):
		terminal.reboot_requested.connect(_on_reboot_requested)
	if not terminal.terminal_closed.is_connected(_on_terminal_closed):
		terminal.terminal_closed.connect(_on_terminal_closed)
	if not terminal.rest_requested.is_connected(_on_rest_requested):
		terminal.rest_requested.connect(_on_rest_requested)
	EventBus.action_message_changed.emit("")
	var gs := ship.get_tree().get_first_node_in_group("game_state") as GameState
	terminal.open(CoreHousing.missing_pieces(gs))

func _close_core_terminal() -> void:
	var terminal := _terminal
	if not terminal or not is_instance_valid(terminal):
		return
	if terminal.terminal_closed.is_connected(_on_terminal_closed):
		terminal.terminal_closed.disconnect(_on_terminal_closed)
	if terminal.reboot_requested.is_connected(_on_reboot_requested):
		terminal.reboot_requested.disconnect(_on_reboot_requested)
	if terminal.rest_requested.is_connected(_on_rest_requested):
		terminal.rest_requested.disconnect(_on_rest_requested)
	terminal.close()

func _toggle_core_terminal() -> void:
	if _is_terminal_open():
		if not _terminal.is_running():
			_terminal.close()
	else:
		_open_core_terminal()

func _is_terminal_open() -> bool:
	return _terminal != null and is_instance_valid(_terminal) and _terminal.visible

func _show_terminal_message() -> void:
	EventBus.action_message_changed.emit(EventBus.action_prompt("TERMINAL"))

func _on_terminal_closed() -> void:
	if _core_cold():
		_show_terminal_message()

## The console asked for it: the core reboots, and the controls are taken away while the
## camera frames the station and the power comes up across it (WakeCinematic), until the
## dish has pinged or the player skips. Once the wake is over the port is open, and
## docking is met by someone at last.
func _on_reboot_requested() -> void:
	var core := _port_core()
	if not core or not core.reboot():
		return
	EventBus.action_message_changed.emit("")
	var power := core.get_parent().get_node_or_null("StationPower") as StationPower
	if ship.camera and power:
		_start_cinematic(power)
	elif ship.camera:
		ship.camera.zoom_camera_out()
	await EventBus.core_started
	if power:
		await power.woken
	if not is_ship_valid() or not locked_dockable or not is_instance_valid(locked_dockable):
		return
	if ship.camera:
		ship.camera.zoom_camera_in(Vector2(2.5, 2.5))
	var gs := ship.get_tree().get_first_node_in_group("game_state") as GameState
	# The first thing a running SRV-7 does for the ship on its dock is the free half
	_start_refuel(gs)
	if _port_is_open():
		_start_service(gs)
		_show_dock_message()

func _start_cinematic(power: StationPower) -> void:
	_end_cinematic()
	_cinematic = WakeCinematic.new()
	_cinematic.name = "WakeCinematic"
	ship.add_child(_cinematic)
	_cinematic.start(ship.camera, power, ship.camera_base_offset)
	_cinematic.finished.connect(_on_cinematic_finished)

func _on_cinematic_finished() -> void:
	var c := _cinematic
	_cinematic = null
	if is_instance_valid(c):
		c.queue_free()

func _end_cinematic() -> void:
	if _cinematic and is_instance_valid(_cinematic):
		_cinematic.stop()
	_cinematic = null

func _cinematic_playing() -> bool:
	return _cinematic != null and is_instance_valid(_cinematic) and _cinematic.is_playing()

## The prompt for the dock's menu: ENTER PORT at a port someone runs, DOCK at a dead one.
func _show_dock_message() -> void:
	if _quiet_berth:
		EventBus.action_message_changed.emit("")
		return
	EventBus.action_message_changed.emit(EventBus.action_prompt("ENTER PORT" if _port_is_open() else "DOCK"))

func _on_dialogue_closed() -> void:
	_show_dock_message()

# --- Rest -----------------------------------------------------------------------

## REST off the dialogue or the core's console: the menu comes down, the pilot sleeps on
## the dock and wakes on the next day, still on it (Rest; Calendar carries the ship).
func _on_rest_requested() -> void:
	if Rest.is_resting() or not is_ship_valid():
		return
	if _dialogue and is_instance_valid(_dialogue) and _dialogue.visible:
		_dialogue.close_dialogue()
	if _is_terminal_open():
		_terminal.close()
	EventBus.action_message_changed.emit("")
	await Rest.run(ship)
	if not _is_current() or not is_ship_valid() or not is_instance_valid(locked_dockable):
		return
	if _core_cold():
		_show_terminal_message()
	elif _at_port():
		_show_dock_message()

## Whether the story is still in its prologue (Progress.in_prologue).
func _in_prologue() -> bool:
	if not is_ship_valid():
		return false
	var gs := ship.get_tree().get_first_node_in_group("game_state") as GameState
	return gs != null and gs.progress.in_prologue()
