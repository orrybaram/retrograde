---
name: playtest
description: Launch and play Retrograde to verify a change in the running game — inject real key presses, read game state and on-screen text as JSON, take screenshots, and assert outcomes. Use when asked to run/play/screenshot the game, or to confirm a gameplay/UI change actually works (not just unit tests).
---

# Playtesting Retrograde

Driver: `scripts/Playtest.gd` (autoload, inert unless launched with `--playtest`).
It extends `scripts/Staging.gd`, the helpers that put the world somewhere or find a thing in it
(`pt.park_at_gate`, `pt.board_derelict`, ...), which the dev panel's warps use too.
Everything goes through real `InputEventKey`s, so the game sees what a player would do.
Each run gets its own `user://playtest/save_<pid>.cfg` (deleted when it ends), so the player's real
save is never touched and parallel runs — including other worktrees, which share the user dir — can't
clobber each other's saved state.

## Running alongside other sessions

Other agents run playtests from this checkout and its worktrees at the same time.

- `serve` and `playctl` default to port 7777. Give a live session its own port
  (`tools/play.sh serve 7788`, then `PLAYTEST_PORT=7788 tools/playctl ...`): if 7777 is taken,
  `serve` fails only in `.playtest/godot.log` and every `playctl` drives the other agent's game.
  Check the first screenshot's path is inside your worktree.
- Run scenarios headless and one at a time. Two windowed runs steal each other's focus, which
  drops held keys and shows up as an unrelated assert failing. Options go before the target:
  after it, `--headless` is taken as the port and ignored.
- `screenshot` and `burst` need a window. To verify headless, copy the scenario into
  `playtests/_tmp/` (scenario paths must be inside the project, or the run hangs), drop those
  lines, run it, delete the copy.
- A windowed `serve` also takes the real keyboard: if the user is at the window, their keys
  mix with yours. Measure input headless.
- Run only the scenarios that touch your change (grep `playtests/` for the groups, helpers and
  nodes involved); the full set is 40+ minutes serially.
- Judge a run by its exit status: the output is piped through `grep` and block-buffered, so a
  tailed log is stale. Kill a stuck run with `pkill -f "playtest="`.
- Before blaming your change for a failure, run the same scenario at `HEAD` in a scratch worktree.

## Two modes

**Explore live** (figure out what happens, step by step):
```bash
tools/play.sh serve 7788            # windowed; add --headless before `serve` for no window
tools/playctl state                 # JSON: main_state, paused, ui_open, cell{left,reserve,level,ceiling,depleted}, day, ship{state,fuel,speed,...}, nearest{planet,space_port,...}
tools/playctl screen                # all text visible on UI panels
tools/playctl press enter           # start menu -> NEW GAME
tools/playctl hold thrust 1.5
tools/playctl screenshot flying     # -> .playtest/flying.png, then Read it to look
tools/playctl quit                  # always quit when done
```
Each `playctl` call blocks until the command finishes and exits non-zero if `ok` is false.

**Verify with a scenario** (repeatable; exit 0 = pass):
```bash
tools/play.sh playtests/launch.play            # windowed, screenshots saved
tools/play.sh --headless playtests/launch.play # CI-style, screenshots skipped
```
Transcript: `.playtest/transcript.jsonl` (one JSON reply per command). Scenarios live in `playtests/*.play`; turn a
successful live exploration into one. A scenario stops at the first failing non-assert command; asserts all run.

## Commands

| command | effect |
|---|---|
| `press <key\|action> [n]` | tap n times. Keys: `enter up down left right esc space i m e …`; actions: `thrust turn_left turn_right reverse_thrust boost action strafe_left strafe_right` |
| `hold <key\|action> <sec>` / `down` / `up` / `release_all` | sustained input |
| `face <group> [tol]` | steer with turn keys toward nearest node in group (`planets`, `space_ports`, `space_stations`, `resource_nodes`) |
| `wait <sec>` / `frames <n>` / `timescale <n>` | advance time (wait is game time) |
| `seek <Kind> [hops]` | warp around deep space until a node of that kind (`Scrap`, `Container`, `Derelict`) is streaming nearby, and park there; fails if none turns up. Deep space is sparse, so scenarios can't assume a given spot holds one |
| `stage_harvest [dist] [trophy\|plain] [kind:<Kind>]` | park the flying ship `dist`px (default 40; harvest circle radius 60) behind the nearest scrap, velocity matched; sets `pt.staged` and logs `harvest_started`/`resource_depleted`/`harvest_stopped` events. `plain` forces an ordinary 3-hit node, `trophy` forces a 5-hit one, `kind:Container` picks only that sort (`Scrap`, `Container`, `Derelict`; `Debris`, cuttable junk, is staged only when asked for) |
| `land <planet> [descent] [sec]` | autopilot: taps `thrust` to fall onto the planet at ≤ `descent` px/s (default 15) until `PlanetLandedState`; start nose-up over a seam with `pt.hover_over_ore` |
| `burst <name> <n> <sec>` | n screenshots `sec` apart → `<name>_00.png…` (for judging motion/feel) |
| `wait_until <expr> [timeout]` | poll expression |
| `assert <expr> ["message"]` | record failure if falsy |
| `reload` | reload from the save (as CONTINUE does) and wait for the load to finish |
| `eval <expr>` / `state` / `screen` / `screenshot <name>` / `log <text>` / `quit` | observe |

Expressions are Godot `Expression`s with `ship`, `main`, `gs` (GameState), `bus`
(EventBus), `pt` (driver: `pt.state_name()`, `pt.visible_ui()`, `pt.screen_text()`, `pt.nearest(group)`,
`pt.node(group)`, `pt.count_kind(kind)`, `pt.nearest_kind(kind)`, `pt.pieces_near(pos, radius, [skip])` (uncut ring pieces nearby), `pt.remember(key, value)` / `pt.recall(key)`, `pt.time_scale()` (Engine.time_scale; `Engine` isn't reachable), `pt.save_now()`, `pt.blocks()` (every ScrapBlock), `pt.spawn_block(value, offset)`, `pt.stage_at_intake(value, [gap])` (carrying a new block, placed by SRV-7's scrap intake), `pt.popup_stores()` (credits flown into the HUD, summed), `pt.last_drops`, `pt.staged`), and `self` = driver so `get_tree()` works.
`main.current_game_state`: 0 MENU, 1 PLAYING, 2 GAME_OVER.

## Game flow cheatsheet
- Boot → StartMenu (paused). `press enter` = NEW GAME. Ship spawns docked (`LandedState`).
- Docked: `press action` opens SpacePortDialogue; `down` + `enter` = DEPART. `thrust` undocks when no UI is open.
- In flight: `i` inventory, `m` system map, `esc` pause. Ship nose = +X; positive `bearing_deg` = target is to the right.
- `esc` closes the dock dialogue without pausing.

## Harvest iteration
`tools/play.sh playtests/harvest.play` skips all flying: boot → depart → `stage_harvest`, then timed hits
(three PERFECT hits felling a node into a ScrapBlock, early release + re-hold on a trophy, OVERLOAD) and a block let
go at SRV-7's cargo bay for Stores (`ScrapIntake`, the hatch between the claw's turntable and the right mast; a loose block pushed in goes in too; the prompt reads RELEASE in range).
Scrap takes 3 hits (trophy 5); each hit is a release and re-arms a fresh zone, and `pt.staged.hits_left` counts down.
The ship stays in `HarvestingState` (zoomed, velocity-locked) between hits; it returns to `FlyingState` ~0.8s after
the break or once it leaves harvest range (flight input releases the lock but keeps focus).
Release timing is driven with `wait_until pt.staged.timing.progress >= pt.staged.timing.perfect_start()`
(also `zone_start`, `zone_end`). Frames land in `.playtest/harvest_*.png`; the transcript logs
`harvest_hit {grade, gems, final}` and `scrap_delivered {stores}` events. There is no hold and no loose gem (#256).

`playtests/dock.play` empties the boost tank in flight and on the dock: it fills itself back up slowly (`Drive.recharge`) and the dock spends no Stores; off the dock and near it, its lamps glow (`.playtest/dock_*.png`).

`playtests/hit.play` is a hit with no hull (#205): `ship.take_damage(20)` costs 120 s of cell, shakes, glitches the HUD (`HudGlitch`) and tears the screen (`hull_alarm` group, `_hit`), all shaking off; a low cell alone does none of that; `take_damage(100)` destroys the ship (`.playtest/hit_*.png`). The 0.1 s cooldown runs on the engine clock: clear it with `ship.set("_last_hit_time", -1000000.0)` before a scripted hit. `ship.get("_last_hit_time")` changing is how a scenario tells a hit landed (`-INF` = none since the last reset).



`playtests/freight_reload.play`, `freight_void.play` and `freight_track.play` cover Freight never being lost: pieces survive reloads in place (saved carrying, the ship reloads in flight with the load clamped), a load stays clamped through the Void's edge and turns up 1 km inside it when the dark takes the ship, while loose Freight stops just inside it (or where it is, let go of past it), letting go marks a piece on the Chart and tracks it (re-clamping tracks HOME). Helpers: `pt.freight()`, `pt.freight_near(pos, [radius])`, `pt.chart_marks()`. Headless runs tick physics slower than frames: use `wait 0.1`, not `frames`, after an input that has to land, and between two `hold action`s. A ring or deep-space node out of range only looks for the ship every 60 frames (`OrbitalNode.DISTANT_UPDATE_INTERVAL`): warp ~1500 px from a derelict, `wait 3.5`, then warp in and `stage_harvest` at once (waiting right beside it lets the harvest cone's enter event fire early, and staging then flakes).

`playtests/restore_sr7.play` is Act 1's repair: a new game docks on SRV-7's pilot pad, on top of the bunks, the FUEL TANK, SOLAR ARRAY and DORSAL ARM hang dead on one line in Rook's debris, each is fetched and seated in its Mount, and the hanging lower wing is pushed home by thrusting into it (`ArrayNudge`); all of it survives reloads. Helpers: `pt.mount(id)`, `pt.section(id)`, `pt.stage_at_mount(id, offset, turn_deg)`, `pt.nudge()`, `pt.stage_nudge()`. Point the nose at a Lug with `(-f.lug_facing_global()).angle()` - Lugs face different ways.

SRV-7's Cradle is the drop bay worked by the DORSAL ARM's claw; no Component is in the game now (the Cargo Bay went with #257), so nothing is delivered there. Helpers stay for the next one: `pt.cradle()` (a `DorsalClaw`), `pt.stage_at_cradle(id, offset, turn_deg)`. The claw only works with the DORSAL ARM seated and the core running: `pt.seat_sr7()` then `pt.skip_opening()`.

`playtests/ship_log.play` covers the ship's log (`gs.ship_log.entries`, each `{at, source, name, value, status}`): a new game's SRV-7 CRITICAL and SECTIONS MISSING 3 written silently (no cue; the diagnostic's PASS is silent too), no part finds or seatings logged until the fuel tank seats (FUEL TANK SEATED, SECTIONS MISSING 2), the bottom-right cue (`pt.node("log_cue")`: `is_showing()`, `is_pending()`, `text()`), a Sweep at an empty Mount making it call its Section (`pt.mount(id).is_calling()`) until the answer lands as `LOCATED` (`gs.progress.holds("found_sections", id)`) and the minimap marks it, and the Log opening on it (the Log's tabs are MAP, SHIP, RECORDS, `LogUI.MAP_TAB` and friends; `_tabs[2]` is Records, whose first three rows are the ship's log: ALL, CONVOS, SYSTEM; I opens on ALL, TAB or M on MAP; the tree is paused while it is up). Reads (`readout.play`) show nothing on screen; they only mark the ledger.

`playtests/nudges.play` covers Act 1's two nudges: the first Section found raises ON THE CHART over its key bottom right (`pt.node("chart_cue")`: `is_showing()`, `text()`) until the chart is opened (`gs.progress.flagged("chart_opened")`), and the last piece home (`pt.seat_sr7(true)`) points the tracker at SRV-7's dock (`DOCK`) until the ship docks there.

`playtests/void.play` flies past the last orbit into the Void: the robot's warning, loitering safely at the fringe (there is no clock), the stars draining and the dashboard rotting as the ship goes deeper, turning back, then reaching the deep line and being consumed (`ConsumedState`, no wreck and no derelict) and relaunching. Everything runs off depth. State is under `state.void` (`inside`, `depth`, `shroud`, `distance_left`); the autoload is `get_node("/root/VoidZone")`.

`playtests/waypoint.play` sets tracking points on the star chart: the mark starts on the ship, the arrow keys drive it out into
empty space (`pt.node("system_map").cursor_world`), ENTER takes it as a `WAYPOINT`, ENTER over a body tracks the body instead so
the target rides its orbit, and DEL hands tracking back to home base (`.playtest/mark_*.png`).

`playtests/gate.play` flies in on Crom's dormant Gate, docks in its berth, pays the 1200 ST, and checks the
boot log brings the Module online (`gs.titan_influence()`), the ring lights purple, ESC leaves the terminal
without pausing, and the Module survives a reload (`.playtest/gate_*.png`). Helpers: `pt.gate("Veld")`,
`pt.park_at_gate(planet, dist)` (lined up on the berth, matched to the Gate's orbit). FlyingState refuses to
dock for ~2s after an undock, so park, `wait 2.2`, park again, then `press action`.

`playtests/veld_chunks.play` is the broken Veld Gate end to end (#368): four bare holes and no lights, the floater beside its own hole (`pt.gate("Veld").find_chunk(id)`, `hole_for(id)`, `fitted_count()`, `spawn_loose_chunk(id)`), its terminal reading `STONES n/4` and no price while Crom's still sells POWER GATE, the floater clamped (warp nose-on to `lug_global()`, `hold action`), no RELEASE beside another chunk's hole (`pt.stage_load_at_hole(gap, hole_id)`), RELEASE and the fit beside its own (`FITTED_STONES`, ring still dark), the dev panel's SPAWN CHUNK (stone 2: stone 1 stays in the TALLOW) and CHUNKS FITTED rows, and the fourth fit powering it (`POWERED_GATES` holds `pt.gate("Veld").save_key()`, which is `Sun/Veld`, `_glow` ramping, Dalla's line in the crew log). `park_at_gate(name, dist)` is `dist` px from the berth toward the centre: 230 is the middle of the ring, a negative `dist` is out past the mouth. Veld's Gate takes no Stores: scenarios that need it powered mark `fitted_stones` 0-3 and `powered_gates` (`.playtest/veld_chunks_*.png`).

`playtests/seeds_pod.play` covers the CALLOW's stores pod over Veld and the seed drawer in it, from day one: across Veld from the Gate at 1,400 px, gone from sight and reach in Veld's orbit, the Sweep's answer, the magnet alone sliding it out, its Record and the LOG UPDATED cue, one drawer through reloads (`.playtest/seeds_pod_*.png`). Helpers: `pt.callow_pod()`, `pt.seed_drawer()`, `pt.seed_drawers()` (how many), `pt.park_at_drawer([dist])` (still, nose on its Lug).

`playtests/seeds_bay.play` brings the seed drawer home on day 4: a soft knock counts nothing and a hard one (over 400 px/s) one bump with its specks, the count kept through a reload, SRV-7's bay taking it unpaid, Bex's line, and no drawer anywhere after (`.playtest/seeds_bay_*.png`). `pt.seed_bumps()` is the count, in the bay or out of it.

`playtests/seeds.play` is the seeds end to end: pod, Sweep, clamp, a hard knock, the bay, then MOSS's one extra reply on a visit day, his trade, the changed hatch topic, and stone 3 of the Veld Gate off his berth: there after a reload and after he has gone, clamped, saved, fitted, and powering the Gate with the other three in (`.playtest/seeds_*.png`). Helpers: `pt.stone_3()`, `pt.park_at_stone_3([dist])`. The dev panel's SEEDS TRADED does or undoes the trade.

`playtests/chart.play` checks the star chart starts black and fills in: the station and only what has been
sighted (on screen, `Progress.SIGHTED_BODIES`) on a new chart, a planet going on it once it is on screen, powering Veld's Gate drawing the region in a piece at a time, the mark refusing an uncharted planet but
still taking a waypoint on it, a purple link between two powered Gates, and both regions surviving a reload
(`.playtest/chart_*.png`). Powering a Gate by hand (`eval pt.gate("Crom").power(gs)`; Veld's is broken and takes no Stores) doesn't save on its own —
`eval pt.save_now()` before a `reload`.

`playtests/search_area.play` locates the DORSAL ARM from 5000u out: no ping on the minimap rim, a `? ? ?` search area on the chart holding it off centre and riding with it through a day, the mark locking onto the area and ENTER plotting a `???` waypoint, the area clearing for good once the part is in scope range (`gs.progress.holds("pinpointed", id)`, `pt.node("minimap").search_areas()`), and Rook going on the chart once it's on screen (`.playtest/sa_*.png`).

`playtests/controls.play` opens CONTROLS from the start menu (the last section of its SETTINGS), rebinds BOOST to Q (swapping STRAFE LEFT onto SHIFT), opens it again in the pause's SETTINGS and checks Q boosts in flight. `pt.controls_ui()` is whichever CONTROLS screen is up; runs use their own controls file, so a player's rebinds never leak into a scenario.

`playtests/minimap.play` screenshots the minimap markers (ship arrow, station silhouette + beacon, shaded planets, scrap chunks, a far derelict off the scope, not pinned to the rim).

`playtests/moss_minimap.play` forces MOSS in on day 2, undocks and checks his carrier is charted on the scope as its hull in the friendly green (`pt.carrier()._scope_target`, `MossCarrierMinimapTarget`) beside SRV-7's outline, and gone on day 3 (`.playtest/moss_minimap_*.png`).

`playtests/alerts.play` forces low fuel and screenshots the vapor trail and engine sputter (`.playtest/alert_*.png`).

`playtests/pause.play` walks the pause terminal's three pages, turns and resets settings, saves and quits from open flight and continues to the same place, and checks that quitting in the Void asks first. `playtests/load_game.play` fills the three pilots from the start menu, loads and erases one, and checks the other saves don't change. `playtests/pilots.play` checks a save made in flight or in orbit loads back there. `playtests/home_from_orbit.play` checks that a ship lost, towed or restarted while in a moon's orbit comes up docked. Helpers: `pt.whereabouts()`, `pt.refusal()`, `pt.pilot(n)`, `pt.save_hash(n)`, `pt.drop_into_orbit(name)`. A `reload` of a save made in flight comes back in flight, not home. Runs use their own pilots and settings files.

`playtests/radio.play` departs the dock and checks the guide robot's transmission: typing, ENTER skip, ENTER (`press radio_next`) advance/close, low-fuel auto-dismiss, the paused scrap tutorial, the explosion (the ship relaunches on its own, then the guide's call plays with nothing to confirm), and hiding behind menus (`.playtest/radio_*.png`). The controls (on undock) and scrap tutorials pause the game, so other scenarios first run `eval get_tree().root.get_node("RobotRadio").mark_seen("first_departure")` / `("first_scrap")`. `press space` (or `enter`/`radio_next`) finishes a line, then moves on. A lost ship relaunches on its own (no GameOverMenu, no radio confirm). UNIT-7 is off until the end of Act 1 and `pt.skip_opening()` leaves it off, so a scenario that needs its calls runs `eval get_tree().root.get_node("RobotRadio").set("guide_awake", true)`. The panel is `pt.node("radio_panel")`; the queue is `get_tree().root.get_node("RobotRadio")`. Expressions can't use `&"..."` literals — compare StringNames to plain strings.

Planet helpers: `pt.planet(name)`, `pt.park_near_planet(name, dist, [angle_deg])` (parks riding along with the planet, nose away), `pt.redock()` (warp to the home port and dock). There is no store and no planetary scan: SRV-7's dock menu is `SHIP`, `DEPART`, `REST` (elsewhere `DEPART`, `REST`; aboard MOSS's carrier there is no menu: it opens straight onto his page); `REST` is always the last row of the dock menu, the Gate terminal and the core console, so `down` + `enter` is still DEPART and `up` + `enter` is REST, and ore seams stay dormant until surveyed by hand with `pt.survey(name)`.

`playtests/ores.play` checks holding in Rook's orbit surveys nothing, then surveys it by hand (`pt.survey("Rook")`) and checks its ore seam: buried before, surfaced with a ping, on the minimap, tracked as `ORE`, riding the orbit (`.playtest/ores_*.png`). Seams: `pt.ore("Rook")`, `pt.planet("Rook").get_ore_deposits()`.

`playtests/landing.play` lands on Rook's ground next to its seam (`PlanetLandedState`, not `LandedState`, which is docking): buried seams refuse, a fast drop bounces and hurts, sideways doesn't land, `land Rook` touches down, the landed ship holds still (nothing orbits in flight) with no fuel burn, thrust releases it to climb away on its own engines (no fee, no impulse); the landed prompt is empty, as nothing is mined (`.playtest/landing_*.png`). Helpers: `pt.ore(planet)`, `pt.hover_over_ore(planet, height, [tilt_deg], [descent])`, `pt.altitude(planet)`, `pt.rel_speed(planet)`. Teleporting straight off the ground can re-use its contact for a frame: park away and wait a few frames first.

Ore seams are not mined (#256): landing over one offers nothing, and `action` on the ground does nothing.

`playtests/carrier.play` covers MOSS's carrier (#351): a tug and three pods (the last a greenhouse) in high over SRV-7's pads on calendar day 2 and every 3rd day after (2, 5, 8 ...), only in the prologue and before the storm (`MossCarrier.in_on`). Day 1's roll call ends on the Foreman saying it is due tomorrow (a night with no roll call hears that line alone before the dark); on its days it is already there when the pilot wakes (`pt.carrier().present`); MOSS hails the pilot on the crew channel once a visit, the first time they are near and off SRV-7's pad (`gs.ship_log.has_comm_from("MOSS")`); its berth (`pt.carrier().berth()`) takes the ship only while he is in and opens his page (`playtests/trader.play`), no REST (`pt.node("spaceport_dialogue").is_trader()`); ESC leaves it. Helpers: `pt.carrier()` (`present`, `berth()`), `pt.dock_at_carrier()` (put the ship on its berth and dock, so his page opens). The dev panel's DAYS > MOSS row forces it IN or OUT (`MossCarrier.force`); `gs.get_node("/root/Calendar").set_day(5)` brings it back by the schedule.

`playtests/trader.play` covers MOSS's page (#352), a text adventure in the dock's window: the scene types out as the pilot comes aboard (ENTER finishes it), his greeting, numbered replies (`MossTalk.TOPICS`); "What've you got?" brings up his stock (TraderStock: BIG CELL 300, OBSERVATORY 10,000, FERN, CLIMBING VINE, MARIGOLD, CASE OF BEER, MOUTHWASH) in the same window, ENTER buys the row, ESC goes back to the talk where he answers what was bought; "I should get back." then ENTER, or ESC while talking, closes. Plants can be bought before the observatory (they only show in the globe once it is up); the beer is one case a visit (GONE after) and the crew answer it once the menu closes; mouthwash never runs out. `pt.trader()` is the page: `mode` (0 TALK, 1 STOCK, 2 LEAVING), `talk()` (`busy()`, `skip()`, `replies()`, `transcript()`, `last_said("MOSS")`), `stock()` (`labels()`, `row(i)` with `right`, `selected()`, `detail()`). Lines type in real time: `eval pt.trader().talk().skip()` before asserting on what was said. Station goods are read with `StationGoods.owns(gs.progress, id)` / `day_bought` (`.playtest/trader_*.png`).

`playtests/regulator.play` covers the boost's regulator (#419): three taps and a 3 s hold open the boost on day one, nothing less does, and it stays open. `playtests/manual.play` covers the ship's manual (#418, #469): the Log's SHIP tab, opening on the ship's own page (1.1), 8.3 and 4.6 blacked out, 8.3's service lock (`pt.node("log_ui")._tabs[1].lock()`: `is_open()`, `_columns`, `typed()`, `message()`), SRV-7's mechanical bay on day 4 with its five spots and the drawer, and the Foreman's key (PICKLE, 214) clearing page 8.3.

`playtests/garden.play` covers the garden in SRV-7's observatory globe (#353, `Garden`): no globe and no trellis on a new game; the OBSERVATORY bought brings the trellis, empty; the fern, vine and marigold bought off MOSS's stock show at once as sprouts (a plant bought before the globe waits, and shows once it is up), grown the next day and the one after, full from the third (`Garden.stage_for`, by `StationGoods.days_owned`), and still full after a reload; on the wrecked station (STORM_HIT) none of it shows. `pt.garden()` is each plant's stage by name (`pt.garden()["fern"]`: `"none"`, `"sprout"`, `"grown"`, `"full"`) and `"trellis"`, whether the trellis shows. The dev panel's STATION section grants each plant as bought today or takes it back off the ledger. To look at the globe close up while docked, set `ship.camera`'s `zoom` (2.5) and `global_position` (the globe's middle, `gs.get_tree().get_first_node_in_group("garden").to_global(Vector2(55, 0))`): the docked camera resets `offset` (`.playtest/garden_*.png`).

`playtests/station_goods.play` covers SRV-7's observatory globe (`Observatory`: an empty girder frame between its collars until bought, its collision, sonar and lights off) and string lights (#354, `StringLights` along the crew modules' top, a `StationGoodLook`): neither on a new game, the OBSERVATORY bought off MOSS's stock and the STRING LIGHTS (no longer sold: `pt.grant_good("string_lights")`) go up at once and are still up after a reload; on the wrecked station (STORM_HIT) the glass and the lights are gone, though both stay in the ledger. `pt.station_goods()` is `{"globe": bool, "lights": bool}`; `Observatory.find(tree)` / `StationGoodLook.find(tree, id)` are the things themselves. The dev panel's STATION section has GLOBE and LIGHTS rows to grant or take back. Wait ~1.5 s after a dock or a new game before setting `ship.camera`'s `zoom`: the dock's zoom tween is still running and overwrites it (`.playtest/modules_*.png`).

`playtests/rest.play` rests at SRV-7's port and in Veld's Gate: the dark comes down, `DAY NNN` types out on an empty terminal like the intro's (`get_tree().get_first_node_in_group("day_beat")`: `is_showing()`, `text()`) and waits under PRESS ENTER until a press (`wait_until pt.node("day_beat").is_waiting()`, then `press enter`; any script that rests must do this), the day goes up by one, the dock has moved on its orbit and the ship is still in its berth at the same offset; the day survives a reload, and `Calendar.set_day` (the dev panel's DAY rows) carries a docked ship too. Wait for the rest to finish with `wait_until not main.get_node("FadeLayer/FadeRect").visible`.

`playtests/shift.play` checks the pilot's shift (`gs.cell`, a Cell: `left`, `reserve`, `level()` 0 OK / 1 LOW / 2 RESERVE, `is_exhausted()`, `set_left(s)`, `empty()`): it holds docked and drains in flight, the cell gauge (`pt.node("hud").cell_gauge`, left arc of the dial; `level`, `ratio`, `reserve_ratio`, `flash`) goes red below 30% with a log line and UNIT-7's call, and at empty `ship.effective_thrust()` halves, `ship.sonar.flicker` is on and REST blinks (`pt.node("hud").cell_gauge.shows_rest()`); a REST at the port fills it and the day goes up (`pt.node("hud").day_label.text`). Docking opens the port menu by itself, so after `pt.redock()` wait for it rather than pressing `action`, and let UNIT-7's call finish first: a line on air takes ENTER (`.playtest/shift_*.png`).

`playtests/tow.play` runs the reserve out in flight (`gs.cell.empty()`, then `gs.cell.spend(gs.cell.reserve)`): the last minute (`pt.node("hud").cell_gauge.tag()` turns from REST to a clock, `ship.power.share`), then lights out and `AdriftState`, where the ship waits (`ship.state_machine.current_state.is_waiting()`) until `press action` calls for a tow: nothing tows a ship that hasn't called. The ride home (`pt.node("ride_home").glimpse` 0-2, `.subtitle.text()`) and its slip (`pt.node("day_beat").text()`, which also waits for ENTER) are skipped unless the scenario sets `main.force_ride_home`. Then docked at SRV-7 on the next day, the cell at 900 s (75%), 16 Stores taken (never below 0), no wreck, a `SRV-7 TOW` log line (`.playtest/tow_*.png`). `tow_alone.play` is the same once the crew are gone: UNIT-7 brings the ship in, no Stores, half a cell (`.playtest/alone_*.png`). `tow_adrift.play` saves, continues and quits while adrift, and runs dry in a moon's orbit. `main.tow_home()` still tows at once, with no call. A load on the nose is let go as the power goes.

`playtests/ring_bump.play` flies through Rook's ring: ring pieces are light bodies (`PieceBody`, `node.body`), so a 250 px/s pass knocks one tumbling off with no hit on the ship, an 800 px/s hit costs a little cell and never kills, and a new day puts the piece back in its slot, still (`.playtest/ring_bump_*.png`). Helpers: `pt.ring_nodes(planet)`, `pt.ring_snapshot(planet)` / `pt.ring_moved(planet, snap, px)`, `pt.ring_node_at(planet, dist, angle_deg)`, `pt.piece_centre(node)`, `pt.stage_ram(point, dist, speed, from_dir)`.

`playtests/crew_ships.play` covers the prologue's crew ships (#261): four `CrewShip` ghosts (no collision, no harvest) fly their day's `CrewRoute`s from berths under SRV-7 (`CrewDays`), Dalla waits at hers until the pilot undocks, leads them out tracked as `DALLA`, holds when they fall behind (`pt.crew("DALLA").lagging`), cuts a real ring piece (`target_scrap()`, untouched; fragments arc into her hull and she pings, as the pilot does) and lights the one next to it for the pilot (`neighbour_scrap()`, tracked as `SCRAP`), and `gs.progress.set_stage(3)` (POST_STORM) clears the fleet (`.playtest/crew_*.png`). Helpers: `pt.crew(callsign)`, `pt.crew_ships()`, `pt.tail_crew(callsign, [dist])` (warp behind a crew ship, nose on it; returns true, so `wait_until pt.tail_crew("DALLA", 170) and pt.crew("DALLA").phase == 3 120` follows her). The fleet is `CrewFleet.find(get_tree())` (group `crew_fleet`). A scenario that counts crew-log lines marks `crew_escort_dalla` seen first.

`playtests/frozen.play` proves nothing moves in flight: parked in deep space beside an encounter, every planet, moon, station, port, Gate, resource node and encounter contact holds still (within 0.01 px) and stays there through 60 s of flight and a few seconds paused, while ending the day does move them. Helpers: `pt.snapshot_bodies()` (`kind:id -> position`) and `pt.bodies_moved_since(snap)` (`{count, kinds, moved, missing, sample}`).


## Recording a video
```bash
godot --path . --write-movie .playtest/video/showcase.avi --fixed-fps 30 \
  -- --playtest=res://playtests/gates_showcase.play --playtest-out="$PWD/.playtest/video" --playtest-fps=30
ffmpeg -i .playtest/video/showcase.avi -c:v libx264 -crf 22 -pix_fmt yuv420p out.mp4
```
`playtests/gates_showcase.play` is a captioned tour (no asserts).
`--playtest-fps=<n>` holds each frame back to real time: Movie Maker renders faster than real time,
and the docking animations, damage cooldowns, blinks and the deep-space encounter rings still run on
the wall clock, so without it they drift from the physics. Orbits don't: bodies move only when the day turns.
`eval pt.caption("...")` puts a caption in the top-left corner; `pt.caption("")` clears it.

## Tips
- Godot releases held keys when the window loses focus; the driver re-presses anything held by `down`/`hold`.
- Screenshots need a window (not `--headless`). Read the PNG to actually look at it.
- If a session wedges: `kill $(cat .playtest/godot.pid)`. Log: `.playtest/godot.log`.
- Scenario runs have a 300s real-time watchdog (`--timeout S` to change).
- Reloading: use `reload`, not `eval main.call_deferred("load_game")` + a wait. Loads are async, and a docked ship autosaves while it refuels, so sentinel values can end up in the save.
- Flight keys are read in physics ticks: headless runs uncapped, so a `press thrust` tap can fall between ticks. Use `hold thrust 0.1`.
- Expressions can't assign: use `eval gs.set("stores", 100)`. Start coroutines with `eval main.call_deferred("load_game")`.
- After adding driver commands, update the doc comment at the top of `scripts/Playtest.gd` and this file.
- A new helper that moves the ship or stages the world goes in `scripts/Staging.gd` with a doc comment; one that reads the
  screen, the save or the run goes in `scripts/Playtest.gd`.

`playtests/derelict_board.play` boards the big derelict short of Veld (#212, #241, #243): the breach is open from day 1, flying in fades through (`InteriorHost.fly_in`) and the ship itself flies inside (`BoardedState`) with a share of its speed carried, the world outside frozen and hidden (Calendar day, Rook's position and the cell hold), the ship flies/brakes/stops on walls/pings (rings in the interior's realm, `ship.sonar.realm()`; it is near black inside (`InteriorLamp.gdshader`, a faint glow round the ship) and a ring looks the same inside as out; the gauges stay and the minimap's beam traces the walls' faces as a line outline that fades like debris, `pt.node("minimap")._interior()`, `pt.interior().sweep_edges()`, echoes with `interior` and `edge` in `pt.node("minimap").echoes()`), flying back into the breach fades out and puts it just outside `pt.big_derelict().breach_park()`, drifting away, and a save made inside reloads outside (`.playtest/derelict_*.png`). Helpers: `pt.board_derelict()` (warp and board at once, no fade), `pt.in_interior()`, `pt.interior()` (`cell_center(cell)`, `cells_of(letter)`, `is_exit_armed()`, `ship_velocity()`), `pt.interior_position()` (the ship in the interior's space), `pt.ship_to(cell, turn_deg)` (place the ship at rest inside), `pt.leave_interior()`, `pt.reset_derelict()` (the dev panel's DERELICT (RESET): doors shut, boarded and computer marks taken back, parked off the breach). A held `action` doesn't carry through a boarding (`Ship.hold_ping_until_released`).
`playtests/derelict_doors.play` opens the Spine's two doors (#213): a tap from in front of door 1 reaches its lock through one grate tile, a tap dies in door 2's three-tile grate column and a 1.2 s hold gets through, the ship flies through, and both stay open after a save, reload and re-board (`.playtest/doors_*.png`). Helpers: `pt.ship_to(cell, turn_deg)`, `pt.lock_cell(n)`, `pt.lock_heard(n)`, `pt.door_open(n)` (passable: slid up, collision off); `pt.interior().door(n)` / `.lock(n)`.
`playtests/aftermath.play` runs the storm's aftermath (#265): day 3 with the storm armed (`gs.progress.flag("storm_armed")`, as STORY: DAY 3 + STORM does) and the robot woken aboard the derelict by the dev panel's STORM HITS (`pt.node("dev_panel")._storm_hits()`; the TALLOW has no console since #294), then out through the breach (`pt.interior_host().fly_out()`): a meteor shower's tail passing (effect only), SRV-7 the post-storm wreck, POST_STORM, UNIT-7's `storm_exit`; the first rest at the dead core's console plays the empty roll call; the cold start after it plays `core_restored`, not `first_wake`. The state JSON's `story.aftermath` holds the ledger, Mounts, wing, core, shower and goal (`pt.aftermath_state(gs)`).
`playtests/day3.play` is the new day 3 (#289): the signal on undock and no tracker until the pilot sets one (`pt.pin_signal()` stands in for the chart's waypoint), Dalla flanking and holding outside the breach (`pt.crew("DALLA").is_flanking()`, `is_holding()`), the right hold's grate ring opening the left door, the gate stone (chunk STONE_1 of the Veld Gate, #372) clamped and put on end in the middle of the middle hold's two-cell lane over the breach (`pt.artifact_in_lane()`), backed out the breach on reverse thrust onto the nose as world Freight (`pt.world_artifact()`), saved and reloaded mid-tow, refused at the bay (`pt.stage_load_at_intake()`: whatever is on the nose, at the bay's drop point; no RELEASE), fitted into its hole in the Veld Gate (`pt.stage_load_at_hole(gap)`: a carried chunk `gap` px out from its own hole, Lug outboard), which ends day 3, and REST ending day 3 into DAY_4. `playtests/tallow_holds.play` covers the holds themselves. The old derelict_full.play (console, NAV LOG) went with the console.
