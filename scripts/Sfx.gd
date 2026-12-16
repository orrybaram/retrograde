extends Node

## Every sound effect in the game, made in code: each one is a recipe in
## res://assets/sfx/recipes.json, baked once into an AudioStreamWAV at boot, the way
## RobotBeeper.tone() makes the robot's blips. The recipes come from the Sound Bench artifact
## (its "Copy verdicts"), and bake() is a line-for-line port of the bench's render(), so a
## sound picked there sounds the same here.
##
## Two calls:
## - play(id, mod) for a one-shot. A looping recipe played this way sounds one cycle and ends.
## - hold(id, mod) for a loop, called every frame it should keep sounding. A loop nobody has
##   held for HOLD_GRACE seconds stops on its own, so a caller never has to remember to turn
##   one off (pause, a state change, a freed node).
## play_at(id, position) and hold_at(id, source) are the same, heard from a place in the world
## (sparks at a cut, a crew ship pinging): they fade with distance from the camera.
## `mod` is 0..1 and means whatever the recipe's "mod" says (ping strength, beam progress):
## it shifts the pitch by up to mod.pitch semitones and the level by mod.vol, both around
## 0.5, the bench slider's resting point. A recipe whose mod also has "len" (the bench
## stretches the note) is baked at MOD_STEPS points instead, and play picks the nearest.
##
## An entry with "layers" in place of "recipe" is a layered sound from the Layering Lab artifact:
## several voices mixed into one stream, with an echo and a reverb (mix()). It is baked once
## like any other, so it costs nothing extra to play. Its pitch and vol mods stay on the player;
## len and echo mods are baked at MOD_STEPS points. Layered sounds are the slow ones to bake (a
## long reverb tail is seconds of samples through four combs), so they bake on a worker thread
## and each one plays as soon as it is ready; until then play() of it is silent.
##
## Effects play on the SFX bus (the found chime too) and the crew's voices and the robot's blips
## on the Voices bus, both made here if the bus layout has none. Their levels, and the Master's,
## follow Settings.

const RECIPES_PATH := "res://assets/sfx/recipes.json"
const BUS := &"SFX"
const VOICES_BUS := &"Voices"
const MIX_RATE := 22050
## The bench's master slider rests at 0.6; matching it keeps the levels the user picked.
const BASE_DB := -4.4
## One-shot voices shared by every sound.
const VOICES := 8
## The same one-shot again this soon is dropped (a ring revealing ten scraps at once).
const MIN_GAP := 0.05
## A loop not held for this long fades out.
const HOLD_GRACE := 0.12
## Seconds a loop takes to fade in when first held, and out once let go. Starting or stopping
## a stream mid-wave is a step in the signal, heard as a click: every tap of thrust made two.
## Held again while fading out, a loop fades back in from where it is, without restarting.
const LOOP_FADE_IN := 0.03
const LOOP_FADE_OUT := 0.08
## A looped recipe is baked this much longer and its overlap crossfaded over the start (as a
## layered sound's xf), so its end runs into its start without a snap every cycle.
const LOOP_XF := 0.04
## Positional one-shot voices, and how far (px) a positional sound carries.
const VOICES_2D := 8
const HEAR_DISTANCE := 1600.0
## A "len" recipe is baked at this many mod points, 0 to 1.
const MOD_STEPS := 5
## A layered one-shot is cut where its tail falls below this (-60 dB): its reverb would otherwise
## hold a shared voice for seconds of silence.
const SILENCE := 0.001

## id -> {stream: AudioStreamWAV, mod: Dictionary}, once baked
var _sounds := {}
## Every id with a recipe, baked or still baking.
var _known := {}
## The worker baking the layered sounds, or -1.
var _bake_task := -1
## Bumped by each load_recipes, so a bake from an earlier load lands nowhere.
var _bake_gen := 0
var _voices: Array[AudioStreamPlayer] = []
var _next_voice := 0
var _voices_2d: Array[AudioStreamPlayer2D] = []
var _next_voice_2d := 0
var _last_played := {}
## id (or id#source for hold_at) -> {player: AudioStreamPlayer or 2D, held_at: float,
## gain: 0..1 through its fades, mod: the last mod it was held at}
var _loops := {}
## Another window is in front.
var _away := false
## The Dummy driver (headless) never mixes, so its playbacks never retire and leak at exit.
var _silent := AudioServer.get_driver_name() == "Dummy"

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_bus()
	_fit_levels()
	Settings.changed.connect(_on_setting)
	load_recipes(RECIPES_PATH)
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		p.bus = BUS
		add_child(p)
		_voices.append(p)
	for i in VOICES_2D:
		var p := _make_2d()
		add_child(p)
		_voices_2d.append(p)

func _process(delta: float) -> void:
	var now := _now()
	for key in _loops.keys():
		var loop: Dictionary = _loops[key]
		if now - loop.held_at > HOLD_GRACE:
			loop.gain = maxf(0.0, loop.gain - delta / LOOP_FADE_OUT)
			if loop.gain <= 0.0:
				loop.player.stop()
				loop.player.queue_free()
				_loops.erase(key)
				continue
		else:
			loop.gain = minf(1.0, loop.gain + delta / LOOP_FADE_IN)
		_apply(loop.player, loop.id, loop.mod, loop.gain)

## A voice still playing at quit leaks its playback.
func _exit_tree() -> void:
	wait_for_bake()
	for p in _voices + _voices_2d:
		p.stop()
	for loop in _loops.values():
		loop.player.stop()

## Whether `id` has a recipe (it may still be baking).
func has(id: StringName) -> bool:
	return _known.has(id)

## Block until the layered sounds are baked and installed.
func wait_for_bake() -> void:
	if _bake_task == -1:
		return
	WorkerThreadPool.wait_for_task_completion(_bake_task)
	_bake_task = -1

func play(id: StringName, mod := 0.5) -> void:
	if _silent or not _sounds.has(id):
		return
	var now := _now()
	if now - float(_last_played.get(id, -1.0)) < MIN_GAP:
		return
	_last_played[id] = now
	var p: AudioStreamPlayer = _free_voice(_voices, _next_voice)
	_next_voice = (_voices.find(p) + 1) % _voices.size()
	p.bus = bus_for(id)
	_apply(p, id, mod, 1.0, true)
	p.play()

func hold(id: StringName, mod := 0.5) -> void:
	if _silent or not _sounds.has(id):
		return
	_hold(id, id, null, mod)

## A one-shot heard from `at` in the world.
func play_at(id: StringName, at: Vector2, mod := 0.5) -> void:
	if _silent or not _sounds.has(id):
		return
	var now := _now()
	if now - float(_last_played.get(id, -1.0)) < MIN_GAP:
		return
	_last_played[id] = now
	var p: AudioStreamPlayer2D = _free_voice(_voices_2d, _next_voice_2d)
	_next_voice_2d = (_voices_2d.find(p) + 1) % _voices_2d.size()
	p.global_position = at
	p.bus = bus_for(id)
	_apply(p, id, mod, 1.0, true)
	p.play()

## A loop that follows `source`, one per source (two crew ships cutting are two loops).
func hold_at(id: StringName, source: Node2D, mod := 0.5) -> void:
	if _silent or not _sounds.has(id) or not is_instance_valid(source):
		return
	_hold(StringName("%s#%d" % [id, source.get_instance_id()]), id, source, mod)

## The first voice from `start` on that isn't playing, so a one-shot only cuts another off
## (a click) when all of them are busy; then the one at `start`, the longest-playing.
func _free_voice(voices: Array, start: int) -> Node:
	for i in voices.size():
		var p: Node = voices[(start + i) % voices.size()]
		if not p.playing:
			return p
	return voices[start]

func _hold(key: StringName, id: StringName, source: Node2D, mod: float) -> void:
	var loop: Dictionary = _loops.get(key, {})
	if loop.is_empty():
		var p: Node
		if source:
			p = _make_2d()
		else:
			p = AudioStreamPlayer.new()
			p.bus = BUS
		add_child(p)
		loop = {player = p, id = id, held_at = 0.0, gain = 0.0, mod = mod}
		_loops[key] = loop
		_apply(p, id, mod, 0.0)
		if source:
			p.global_position = source.global_position
		p.play()
	loop.held_at = _now()
	loop.mod = mod
	if source:
		loop.player.global_position = source.global_position
	_apply(loop.player, id, mod, loop.gain)

func _make_2d() -> AudioStreamPlayer2D:
	var p := AudioStreamPlayer2D.new()
	p.bus = BUS
	p.max_distance = HEAR_DISTANCE
	p.attenuation = 1.5
	return p

## Whether `id` is looping right now (held within HOLD_GRACE; not fading out).
func is_holding(id: StringName) -> bool:
	return _loops.has(id) and _now() - float(_loops[id].held_at) <= HOLD_GRACE

func load_recipes(path: String) -> void:
	wait_for_bake()
	_sounds.clear()
	_known.clear()
	_bake_gen += 1
	var json := load(path) as JSON
	var data = json.data if json else null
	if not data is Dictionary:
		push_error("Sfx: can't read %s" % path)
		return
	var layered := {}
	for id in data:
		var entry: Dictionary = data[id]
		var mod: Dictionary = entry.get("mod", {})
		_known[StringName(id)] = true
		if entry.has("layers"):
			layered[StringName(id)] = entry
			continue
		var sound := {stream = bake(entry.recipe), mod = mod}
		if mod.has("len") and not bool(entry.recipe.get("loop", false)):
			var steps: Array[AudioStreamWAV] = []
			for i in MOD_STEPS:
				steps.append(bake(modulate(entry.recipe, mod, float(i) / (MOD_STEPS - 1))))
			sound.steps = steps
		_sounds[StringName(id)] = sound
	if not layered.is_empty():
		_bake_task = WorkerThreadPool.add_task(_bake_layered.bind(layered, _bake_gen), false, "Sfx layered bake")

## On the worker: bake each layered entry and hand it to the main thread as it finishes.
func _bake_layered(layered: Dictionary, gen: int) -> void:
	for id in layered:
		_install.call_deferred(id, _layered(layered[id]), gen)

func _install(id: StringName, sound: Dictionary, gen: int) -> void:
	if gen == _bake_gen:
		_sounds[id] = sound

## A layered entry baked: one stream, or MOD_STEPS of them if its len or echo follows the mod.
## Unlike a recipe's steps these leave pitch on the player (`pitched`), as the lab plays them.
static func _layered(entry: Dictionary) -> Dictionary:
	var mod: Dictionary = entry.get("mod", {})
	var looped := (entry.layers as Array).any(func(l): return bool(l.get("loop", false)))
	if not (mod.has("len") or mod.has("echo")) or looped:
		return {stream = _wav(mix(entry), looped), mod = mod}
	var steps: Array[AudioStreamWAV] = []
	for i in MOD_STEPS:
		steps.append(_wav(mix(entry, float(i) / (MOD_STEPS - 1)), false))
	return {stream = steps[MOD_STEPS / 2], steps = steps, pitched = true, mod = mod}

## The bench's modulate(): the recipe as the mod slider at `v` (0..1) would play it.
static func modulate(r: Dictionary, mod: Dictionary, v: float) -> Dictionary:
	var c := r.duplicate(true)
	var shift := clampf(v, 0.0, 1.0) - 0.5
	if mod.has("pitch"):
		var m := pow(2.0, float(mod.pitch) * shift / 12.0)
		c.f = (r.f as Array).map(func(x): return float(x) * m)
	if mod.has("len"):
		c.d = float(r.d) * (1.0 + float(mod.len) * shift)
	if mod.has("vol"):
		c.vol = float(r.get("vol", 0.5)) * (1.0 + float(mod.vol) * shift)
	return c

## The stream `id` plays at `mod`. `once` is for a one-shot: nothing would ever stop a looping
## stream there, so it gets a copy that ends after one cycle.
func _stream(id: StringName, mod: float, once: bool) -> AudioStreamWAV:
	var sound: Dictionary = _sounds[id]
	var stream: AudioStreamWAV = sound.stream
	if sound.has("steps"):
		stream = sound.steps[roundi(clampf(mod, 0.0, 1.0) * (MOD_STEPS - 1))]
	if not once or stream == null or stream.loop_mode == AudioStreamWAV.LOOP_DISABLED:
		return stream
	if not sound.has("once"):
		sound.once = stream.duplicate()
		sound.once.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return sound.once

## `p` is an AudioStreamPlayer or AudioStreamPlayer2D; `gain` (0..1) is a loop's fade;
## `once` plays a looping recipe through a single time.
func _apply(p: Node, id: StringName, mod: float, gain := 1.0, once := false) -> void:
	var sound: Dictionary = _sounds[id]
	var stream := _stream(id, mod, once)
	if p.stream != stream:
		p.stream = stream
	if sound.has("steps") and not sound.get("pitched", false):
		# A recipe's steps have the pitch and level baked in
		p.pitch_scale = 1.0
		p.volume_db = BASE_DB + linear_to_db(maxf(gain, 0.0001))
		return
	var shift := clampf(mod, 0.0, 1.0) - 0.5
	p.pitch_scale = pow(2.0, float(sound.mod.get("pitch", 0.0)) * shift / 12.0)
	var level := maxf(1.0 + float(sound.mod.get("vol", 0.0)) * shift, 0.01)
	p.volume_db = BASE_DB + linear_to_db(maxf(level * gain, 0.0001))

func _on_setting(id: StringName) -> void:
	if id in [&"master", &"effects", &"voices", &"away"]:
		_fit_levels()

## The buses at the levels the player set, all of it muted while another window is in front and
## WHEN AWAY says so.
func _fit_levels() -> void:
	_level(&"Master", 0.0 if _away and Settings.choice(&"away") == 0 else Settings.share(&"master"))
	_level(BUS, Settings.share(&"effects"))
	_level(VOICES_BUS, Settings.share(&"voices"))

func _level(bus: StringName, level: float) -> void:
	var i := AudioServer.get_bus_index(bus)
	AudioServer.set_bus_mute(i, level <= 0.0)
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(level, 0.0001)))

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_away = what == NOTIFICATION_APPLICATION_FOCUS_OUT
		if is_node_ready():
			_fit_levels()

## Which bus `id` plays on: the crew's voices have their own.
static func bus_for(id: StringName) -> StringName:
	return VOICES_BUS if id == &"crew_type" or String(id).begins_with("voice_") else BUS

func _now() -> float:
	return Time.get_ticks_msec() / 1000.0

## The two buses, each with a limiter at its end: thrust, the Burn, the jets and a beam all at once
## add up past full scale, and a clipped sum crackles.
func _ensure_bus() -> void:
	for bus in [BUS, VOICES_BUS]:
		var i := AudioServer.get_bus_index(bus)
		if i == -1:
			AudioServer.add_bus()
			i = AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, bus)
			AudioServer.set_bus_send(i, &"Master")
		var limited := range(AudioServer.get_bus_effect_count(i)).any(
			func(e: int) -> bool: return AudioServer.get_bus_effect(i, e) is AudioEffectHardLimiter)
		if not limited:
			var limiter := AudioEffectHardLimiter.new()
			limiter.ceiling_db = -0.5
			AudioServer.add_bus_effect(i, limiter)

## One recipe as 16-bit samples. The fields, as the Sound Bench defines them:
##   w     wave: "sq" (pulse, `duty`), "tri", "saw", "sin", "noise" (sample-and-hold, NES-style)
##   f     [start Hz, end Hz], an exponential slide across each note
##   d     seconds per note;  a  attack seconds;  k  decay curve;  hold  share held at full first
##   vib   [rate Hz, depth as a share of pitch];  arp  semitone steps, one note each
##   rep   [count, gap seconds];  bits  crush to this many bits;  lp  one-pole lowpass (1 open),
##         or a list of points swept across each note (open then shut is the "bwow")
##   vol   0..1;  loop  flat envelope, and the stream loops
static func samples(r: Dictionary) -> PackedFloat32Array:
	var notes: Array = r.get("arp", [0])
	if notes.is_empty():
		notes = [0]
	var d := float(r.d)
	var note_n := maxi(1, int(floor(d * MIX_RATE)))
	var rep: Array = r.get("rep", [1, 0])
	var reps := int(rep[0])
	var gap_n := int(floor(float(rep[1]) * MIX_RATE))
	var out := PackedFloat32Array()
	out.resize((note_n * notes.size() + gap_n) * reps)
	var duty := float(r.get("duty", 0.5))
	var a := float(r.get("a", 0.004))
	var k := float(r.get("k", 1.0))
	var hold := float(r.get("hold", 0.0))
	var vib: Array = r.get("vib", [0, 0])
	var vr := float(vib[0])
	var vd := float(vib[1])
	var f: Array = r.f
	var f0 := float(f[0])
	var f1 := float(f[1]) if f.size() > 1 else f0
	var levels := pow(2.0, float(r.bits) - 1.0) if float(r.get("bits", 0)) > 0.0 else 0.0
	var lp: Variant = r.get("lp", 1.0)
	var vol := float(r.get("vol", 0.5))
	var looped := bool(r.get("loop", false))
	var wave := String(r.w)
	var seed := 0x1234
	var phase := 0.0
	var nz := 0.0
	var y := 0.0
	var o := 0
	for _rep in reps:
		for ni in notes.size():
			var semi := pow(2.0, float(notes[ni]) / 12.0)
			for i in note_n:
				var p := float(i) / note_n
				var t := float(i) / MIX_RATE
				var freq := f0 * pow(f1 / f0, p) * semi
				if vd != 0.0:
					freq *= 1.0 + vd * sin(TAU * vr * (t + ni * d))
				phase += freq / MIX_RATE
				if phase >= 1.0:
					phase -= floor(phase)
					seed = (seed * 1103515245 + 12345) & 0x7fffffff
					nz = float(seed) / 0x3fffffff - 1.0
				var s: float
				match wave:
					"tri": s = 1.0 - 4.0 * absf(phase - 0.5)
					"saw": s = 2.0 * phase - 1.0
					"sin": s = sin(TAU * phase)
					"noise": s = nz
					_: s = 1.0 if phase < duty else -1.0
				var env := 1.0
				if not looped:
					var ta := minf(1.0, t / maxf(a, 0.0001))
					var q := maxf(0.0, (p - hold) / (1.0 - hold if hold < 1.0 else 1.0))
					env = ta * (1.0 if p < hold else pow(1.0 - q, k))
					env *= minf(1.0, (note_n - i) / 30.0)  # click guard
				s *= env
				if levels > 0.0:
					s = round(s * levels) / levels
				y += _lp_at(lp, p) * (s - y)
				out[o] = y * vol
				o += 1
		o += gap_n
	return out

## The lowpass `lp` at `p` (0..1) through a note: a number holds still; a list of points is
## swept, evenly spaced and eased between in log space.
static func _lp_at(lp: Variant, p: float) -> float:
	if not lp is Array:
		return float(lp)
	var pts: Array = lp
	if pts.size() < 2:
		return float(pts[0])
	var x := p * (pts.size() - 1)
	var i := mini(int(floor(x)), pts.size() - 2)
	return float(pts[i]) * pow(float(pts[i + 1]) / float(pts[i]), x - i)

## A layered sound (the Layering Lab's mix(), line for line, plus the tail trim). Each voice in
## `layers` is a samples() recipe started `at` seconds in; then, in order:
##   echo  [delay s, feedback, damp, wet]: a feedback delay with a one-pole lowpass in the loop, so
##         each repeat is duller as well as quieter (the SNES echo). mod.echo scales the feedback.
##   verb  [size, decay, damp, wet]: a Schroeder reverb (four damped combs into two allpasses) fed
##         only by voices with a `send` (0..1), so the thunk blooms while the ping stays clear.
##   xf    for a loop: render this much longer and crossfade the overlap over the start.
##   gain  one level for the whole mix.
##   sat   soft-clip (tanh) at the end in place of the hard clamp, so a loud mix rounds off.
##   max   seconds the echo and reverb tails may run to (default 4; the echo alone stops at 3).
## `v` is the mod point (0..1) for len and echo; pitch and vol are the player's.
static func mix(sound: Dictionary, v := 0.5) -> PackedFloat32Array:
	var mod: Dictionary = sound.get("mod", {})
	var shift := clampf(v, 0.0, 1.0) - 0.5
	var len_k := 1.0 + float(mod.get("len", 0.0)) * shift
	var xf := float(sound.get("xf", 0.0))
	var layers: Array = sound.layers
	var bufs: Array[PackedFloat32Array] = []
	var starts: Array[int] = []
	var n := 0
	for layer in layers:
		var r: Dictionary = layer.duplicate()
		r.d = float(layer.d) * len_k + xf
		bufs.append(samples(r))
		starts.append(int(floor(float(layer.get("at", 0.0)) * MIX_RATE)))
		n = maxi(n, starts[-1] + bufs[-1].size())
	var echo: Array = sound.get("echo", [])
	var e_delay := 0
	var e_fb := 0.0
	if not echo.is_empty():
		e_fb = minf(0.85, float(echo[1]) * (1.0 + float(mod.get("echo", 0.0)) * shift))
		var taps := ceili(log(0.01 / float(echo[3])) / log(e_fb))
		n = mini(n + int(floor(float(echo[0]) * MIX_RATE * taps)), int(floor(MIX_RATE * maxf(3.0, float(sound.get("max", 0.0))))))
		e_delay = maxi(1, int(floor(float(echo[0]) * MIX_RATE)))
	var verb: Array = sound.get("verb", [])
	var combs: Array[int] = []
	if not verb.is_empty() and layers.any(func(l): return float(l.get("send", 0.0)) > 0.0):
		for t in [0.0297, 0.0371, 0.0411, 0.0437]:
			combs.append(int(floor(t * float(verb[0]) * MIX_RATE)))
		n = mini(n + int(floor(combs[3] * log(0.001) / log(float(verb[1])))), int(floor(MIX_RATE * float(sound.get("max", 4.0)))))
	var out := PackedFloat32Array()
	out.resize(n)
	for li in bufs.size():
		for i in mini(bufs[li].size(), n - starts[li]):
			out[starts[li] + i] += bufs[li][i]
	if e_delay > 0:
		var damp := float(echo[2])
		var wet := float(echo[3])
		var line := PackedFloat32Array()
		line.resize(n)
		var z := 0.0
		for i in n:
			var tap := line[i - e_delay] if i >= e_delay else 0.0
			z += damp * (tap - z)
			line[i] = out[i] + z * e_fb
			out[i] += z * wet
	if not combs.is_empty():
		var send := PackedFloat32Array()
		send.resize(n)
		for li in bufs.size():
			var amount := float(layers[li].get("send", 0.0))
			if amount > 0.0:
				for i in mini(bufs[li].size(), n - starts[li]):
					send[starts[li] + i] += bufs[li][i] * amount
		var g := float(verb[1])
		var damp := float(verb[2])
		var tail := PackedFloat32Array()
		tail.resize(n)
		for d in combs:
			var line := PackedFloat32Array()
			line.resize(d)
			var z := 0.0
			var w := 0
			for i in n:
				var y := line[w]
				z += damp * (y - z)
				line[w] = send[i] + z * g
				w = (w + 1) % d
				tail[i] += y * 0.25
		for d in [int(floor(0.005 * MIX_RATE)), int(floor(0.0017 * MIX_RATE))]:
			var line := PackedFloat32Array()
			line.resize(d)
			var w := 0
			for i in n:
				var held := line[w]
				var x := tail[i] + 0.7 * held
				line[w] = x
				tail[i] = held - 0.7 * x
				w = (w + 1) % d
		var level := float(verb[3])
		for i in n:
			out[i] += tail[i] * level
	if xf > 0.0:
		out = _fold(out, int(floor(xf * MIX_RATE)))
	var gain := float(sound.get("gain", 1.0))
	var sat := bool(sound.get("sat", false))
	for i in out.size():
		out[i] = tanh(out[i] * gain) if sat else clampf(out[i] * gain, -1.0, 1.0)
	if xf <= 0.0 and not layers.any(func(l): return bool(l.get("loop", false))):
		var end := out.size()
		while end > 1 and absf(out[end - 1]) < SILENCE:
			end -= 1
		out.resize(end)
	return out

## The last `x` samples crossfaded over the first `x`, `x` shorter: played on a loop, the end
## runs on into the start.
static func _fold(out: PackedFloat32Array, x: int) -> PackedFloat32Array:
	var m := out.size() - x
	var folded := PackedFloat32Array()
	folded.resize(m)
	for i in m:
		folded[i] = out[i] * (float(i) / x) + out[m + i] * (1.0 - float(i) / x) if i < x else out[i]
	return folded

static func bake(r: Dictionary) -> AudioStreamWAV:
	if not bool(r.get("loop", false)):
		return _wav(samples(r), false)
	var longer := r.duplicate()
	longer.d = float(r.d) + LOOP_XF
	return _wav(_fold(samples(longer), int(floor(LOOP_XF * MIX_RATE))), true)

static func _wav(s: PackedFloat32Array, looped: bool) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(s.size() * 2)
	for i in s.size():
		data.encode_s16(i * 2, int(clampf(s[i], -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.data = data
	if looped:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = s.size()
	return wav
