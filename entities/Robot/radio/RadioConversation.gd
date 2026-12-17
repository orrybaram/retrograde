class_name RadioConversation
extends Resource

enum Priority { CHATTER, HINT, WARNING, URGENT }

@export var id: StringName
@export var priority: Priority = Priority.HINT
@export var once: bool = false
@export var pause_game: bool = false
@export var lines: Array[RadioLine] = []

var vars: Dictionary = {}

static func make(conv_id: StringName, conv_lines: Array[RadioLine], conv_priority: Priority = Priority.HINT, show_once: bool = false) -> RadioConversation:
	var conv := RadioConversation.new()
	conv.id = conv_id
	conv.lines = conv_lines
	conv.priority = conv_priority
	conv.once = show_once
	return conv

func with_vars(values: Dictionary) -> RadioConversation:
	var conv := duplicate() as RadioConversation
	conv.vars = values
	return conv
