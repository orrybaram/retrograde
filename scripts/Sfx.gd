extends Node

## Every sound effect in the game, made in code: each one is a recipe in
## res://assets/sfx/recipes.json, baked once into an AudioStreamWAV at boot, the way
## RobotBeeper.tone() makes the robot's blips. The recipes come from the Sound Bench artifact
## (its "Copy verdicts"), and bake() is a line-for-line port of the bench's render(), so a
## sound picked there sounds the same here.
##
## Two calls:
## - play(id, mod) for a one-shot.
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
## Everything plays on the SFX bus, which is made here if the bus layout has none. The robot's
## blips and the found chime play there too. Its level is the pause menu's SOUND row
## (`volume`), kept in `settings_path`.

const RECIPES_PATH := "res://assets/sfx/recipes.json"
const BUS := &"SFX"
const MIX_RATE := 22050
## The bench's master slider rests at 0.6; matching it keeps the levels the user picked.
const BASE_DB := -4.4
## One-shot voices shared by every sound.
const VOICES := 8
## The same one-shot again this soon is dropped (a ring revealing ten scraps at once).
const MIN_GAP := 0.05
## A loop not held for this long stops.
const HOLD_GRACE := 0.12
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
## id (or id#source for hold_at) -> {player: AudioStreamPlayer or 2D, held_at: float}
var _loops := {}
const DEFAULT_SETTINGS_PATH := "user://audio.cfg"
## One press of left/right on the SOUND row.
const VOLUME_STEP := 0.1
var settings_path := DEFAULT_SETTINGS_PATH
## The SFX bus level, 0 (muted) to 1 (full).
var volume := 1.0
## The Dummy driver (headless) never mixes, so its playbacks never retire and leak at exit.
var _silent := AudioServer.get_driver_name() == "Dummy"

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_bus()
	load_settings()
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

func _process(_delta: float) -> void:
	var now := _now()
	for id in _loops.keys():
		var loop: Dictionary = _loops[id]
		if now - loop.held_at > HOLD_GRACE:
			loop.player.stop()
			_loops.erase(id)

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
	var p := _voices[_next_voice]
	_next_voice = (_next_voice + 1) % _voices.size()
	_apply(p, id, mod)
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
	var p := _voices_2d[_next_voice_2d]
	_next_voice_2d = (_next_voice_2d + 1) % _voices_2d.size()
	p.global_position = at
	_apply(p, id, mod)
	p.play()

## A loop that follows `source`, one per source (two crew ships cutting are two loops).
func hold_at(id: StringName, source: Node2D, mod := 0.5) -> void:
	if _silent or not _sounds.has(id) or not is_instance_valid(source):
		return
	_hold(StringName("%s#%d" % [id, source.get_instance_id()]), id, source, mod)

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
		loop = {player = p, held_at = 0.0}
		_loops[key] = loop
		_apply(p, id, mod)
		if source:
			p.global_position = source.global_position
		p.play()
	loop.held_at = _now()
	if source:
		loop.player.global_position = source.global_position
	_apply(loop.player, id, mod)

func _make_2d() -> AudioStreamPlayer2D:
	var p := AudioStreamPlayer2D.new()
	p.bus = BUS
	p.max_distance = HEAR_DISTANCE
	p.attenuation = 1.5
	return p

## Whether `id` is looping right now (held within HOLD_GRACE).
func is_holding(id: StringName) -> bool:
	return _loops.has(id)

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

## `p` is an AudioStreamPlayer or AudioStreamPlayer2D.
func _apply(p: Node, id: StringName, mod: float) -> void:
	var sound: Dictionary = _sounds[id]
	var stream: AudioStreamWAV = sound.stream
	if sound.has("steps"):
		stream = sound.steps[roundi(clampf(mod, 0.0, 1.0) * (MOD_STEPS - 1))]
	if p.stream != stream:
		p.stream = stream
	if sound.has("steps") and not sound.get("pitched", false):
		# A recipe's steps have the pitch and level baked in
		p.pitch_scale = 1.0
		p.volume_db = BASE_DB
		return
	var shift := clampf(mod, 0.0, 1.0) - 0.5
	p.pitch_scale = pow(2.0, float(sound.mod.get("pitch", 0.0)) * shift / 12.0)
	var level := maxf(1.0 + float(sound.mod.get("vol", 0.0)) * shift, 0.01)
	p.volume_db = BASE_DB + linear_to_db(level)

## Set the SFX level (clamped 0..1, rounded to a hundredth so steps add up) and remember it.
func set_volume(value: float, save := true) -> void:
	volume = clampf(snappedf(value, VOLUME_STEP / 10.0), 0.0, 1.0)
	var i := AudioServer.get_bus_index(BUS)
	if i != -1:
		AudioServer.set_bus_mute(i, volume <= 0.0)
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(volume, 0.0001)))
	if save:
		save_settings()

## One step louder (dir 1) or quieter (-1).
func step_volume(dir: int) -> void:
	set_volume(volume + VOLUME_STEP * dir)

## Point the settings at another file and read it (tests keep off the player's own).
func use_settings_path(path: String) -> void:
	settings_path = path
	load_settings()

func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("sfx", "volume", volume)
	cfg.save(settings_path)

## A missing or unreadable file means full volume.
func load_settings() -> void:
	var cfg := ConfigFile.new()
	var saved = cfg.get_value("sfx", "volume", 1.0) if cfg.load(settings_path) == OK else 1.0
	set_volume(float(saved) if (saved is float or saved is int) else 1.0, false)

func _now() -> float:
	return Time.get_ticks_msec() / 1000.0

func _ensure_bus() -> void:
	if AudioServer.get_bus_index(BUS) != -1:
		return
	AudioServer.add_bus()
	var i := AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, BUS)
	AudioServer.set_bus_send(i, &"Master")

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
		var x := int(floor(xf * MIX_RATE))
		var m := n - x
		var folded := PackedFloat32Array()
		folded.resize(m)
		for i in m:
			folded[i] = out[i] * (float(i) / x) + out[m + i] * (1.0 - float(i) / x) if i < x else out[i]
		out = folded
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

static func bake(r: Dictionary) -> AudioStreamWAV:
	return _wav(samples(r), bool(r.get("loop", false)))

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
