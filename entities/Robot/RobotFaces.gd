class_name RobotFaces
extends RefCounted

const WIDTH := 7
const ROWS := 2

const FACES := {
	&"neutral": [" O   O ", "   -   "],
	&"happy": [" ^   ^ ", "  \\_/  "],
	&"talking": [" O   O ", "   o   "],
	&"wink": [" ^   - ", "  \\_/  "],
	&"worried": [" o   o ", "  ~~~  "],
	&"surprise": [" O   O ", "   0   "],
	&"dead": [" X   X ", "  ___  "],
	&"glitch": [" 0 #  O", " _/-\\% "],
	&"lost": [" %   # ", "  ###  "],
	&"hello": [" HELLO ", " PILOT "],
	&"loading": ["       ", "[==-  ]"],
	&"sleep": [" -   - ", "     z "],
	&"titan": [" @   @ ", "  ---  "],
}

const TALK_MOUTHS := ["   -   ", "   o   ", "   O   ", "   o   "]

const BLINKABLE := "Oo0^@"

const GLITCH_CHARS := "#%&$/\\|_-=+*"

static func names() -> Array[StringName]:
	var out: Array[StringName] = []
	for key in FACES:
		out.append(key)
	return out

static func has_face(face: StringName) -> bool:
	return FACES.has(face)

static func rows_for(face: StringName) -> PackedStringArray:
	return PackedStringArray(FACES.get(face, FACES[&"neutral"]))

static func is_text_face(face: StringName) -> bool:
	return face == &"hello" or face == &"loading"

static func blink(rows: PackedStringArray) -> PackedStringArray:
	var out := rows.duplicate()
	var eyes := out[0]
	for i in eyes.length():
		if BLINKABLE.contains(eyes[i]):
			eyes[i] = "-"
	out[0] = eyes
	return out

static func talk(rows: PackedStringArray, frame: int) -> PackedStringArray:
	var out := rows.duplicate()
	out[1] = TALK_MOUTHS[posmod(frame, TALK_MOUTHS.size())]
	return out

static func corrupt(rows: PackedStringArray, rng: RandomNumberGenerator, amount: float) -> PackedStringArray:
	var out := rows.duplicate()
	for r in out.size():
		var row := out[r]
		for i in row.length():
			if rng.randf() < amount:
				row[i] = GLITCH_CHARS[rng.randi() % GLITCH_CHARS.length()]
		out[r] = row
	return out
