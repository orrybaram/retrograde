extends Resource
class_name ReadoutRow

@export var label := ""
@export var value := ""


static func make(row_label: String, row_value: String) -> ReadoutRow:
	var row := ReadoutRow.new()
	row.label = row_label
	row.value = row_value
	return row
