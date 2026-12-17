extends Resource
class_name ProcedureDef

const OPERATIONS: Array[String] = ["", "SEAT", "CYCLE", "PURGE", "INDEX", "ECHO", "LOCKOUT"]
const GLYPHS: Array[String] = ["", "<seat>", "<cycle>", "<purge>", "<index>", "<echo>", "<lockout>"]

@export var id: StringName = &""
@export var title := "":
	set(v):
		title = Names.fill(v)
@export var steps: Array[Vector2i] = []

func marks() -> Array[int]:
	var out: Array[int] = []
	for step in steps:
		out.append(step.x)
		out.append(step.y)
	return out

func check(entered: Array) -> Dictionary:
	var want := marks()
	var right := 0
	for i in mini(entered.size(), want.size()):
		if int(entered[i]) == want[i]:
			right += 1
	return {
		"ok": entered.size() == want.size() and right == want.size(),
		"right": right,
		"incomplete": entered.size() % 2 == 1,
	}

func glyph(row: int) -> String:
	var m := marks()
	if row < 0 or row >= m.size():
		return ""
	return GLYPHS[m[row]] if row % 2 == 0 else "-%d" % m[row]
