extends Resource
class_name NPCData

@export var npc_name: String = "":
	set(v):
		npc_name = Loc.t(v)
@export var designation: String = "":
	set(v):
		designation = Names.fill(v)
@export var station: String = "":
	set(v):
		station = Names.fill(v)
@export_multiline var ascii_art: String = ""

@export var record_notes: Array[String] = []:
	set(v):
		var out: Array[String] = []
		for item in v:
			out.append(Loc.t(item))
		record_notes = out
@export var note_influence: Array[int] = []


func record_key() -> String:
	if designation != "":
		return designation
	return npc_name.split(" - ")[0].strip_edges()


func notes_at(influence: int) -> Array[String]:
	var visible: Array[String] = []
	for i in record_notes.size():
		var needed: int = note_influence[i] if i < note_influence.size() else 0
		if influence >= needed:
			visible.append(record_notes[i])
	return visible
