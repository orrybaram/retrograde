extends Resource
class_name NPCData

## One Automaton: how it looks, the station it is stationed at, and the
## Record the player keeps about it in the Log.

@export var npc_name: String = "":
	set(v):
		npc_name = Names.fill(v)
## The designation on its own, e.g. "UNIT-7". This is what its Record is filed under
## in the Log; npc_name carries the title as well ("UNIT-7 - The Guide").
@export var designation: String = "":
	set(v):
		designation = Names.fill(v)
## The station this Automaton is found at, e.g. "SRV-7". An Automaton never travels, so
## its Record says where the player met it.
@export var station: String = "":
	set(v):
		station = Names.fill(v)
@export_multiline var ascii_art: String = ""

## The Notes on this Automaton's Record, in the player's own voice. Note i appears once
## Titan Influence reaches note_influence[i], which is how a Record sours as the Titan
## wakes. The first Note is keyed to 0 so a Record is never empty on first meeting; a
## Note the player has not reached is absent, never teased.
@export var record_notes: Array[String] = []:
	set(v):
		record_notes = Names.fill_all(v)
## Titan Influence (0-5) each Note in record_notes waits for, index for index.
@export var note_influence: Array[int] = []


## The designation the Log files this Automaton's Record under. Falls back to the part
## of npc_name ahead of the title, so an NPCData with no designation still has a key.
func record_key() -> String:
	if designation != "":
		return designation
	return npc_name.split(" - ")[0].strip_edges()


## What the player sees it called: the robot has no name.
func shown_name() -> String:
	return Names.GUIDE_SHOWN if record_key() == Names.GUIDE else record_key()


## The Notes visible at `influence` Titan Influence, in authored order. A Note with no
## threshold of its own is visible from the first meeting.
func notes_at(influence: int) -> Array[String]:
	var visible: Array[String] = []
	for i in record_notes.size():
		var needed: int = note_influence[i] if i < note_influence.size() else 0
		if influence >= needed:
			visible.append(record_notes[i])
	return visible
