class_name KeyCapEffect
extends RichTextEffect

## A key named in a line of talk, drawn as KeyPrompt draws one: its name on a block with a lip
## along the bottom. `markup` turns the keys RadioLine marks (KEY_EDGE) into this effect's tag;
## the label that shows them installs one (RichTextLabel.install_effect). The block comes up
## whole with the first letter of the name.

var bbcode := "keycap"
## The label it is installed on: the block is drawn into it, under the letters.
var _label: RichTextLabel


func _init(label: RichTextLabel = null) -> void:
	_label = label


## `text` (BBCode) with each key between two KEY_EDGEs in the tag. The edges stay, narrowed to
## the room either side of the name, so the text keeps its character count.
static func markup(text: String, font_size: int) -> String:
	var regex := RegEx.create_from_string("%s([^%s]+)%s" % [RadioLine.KEY_EDGE, RadioLine.KEY_EDGE, RadioLine.KEY_EDGE])
	var edge := "[font_size=%d]%s[/font_size]" % [maxi(font_size / 2, 1), RadioLine.KEY_EDGE]
	var out := ""
	var from := 0
	for m in regex.search_all(text):
		var key := m.get_string(1)
		out += text.substr(from, m.get_start() - from)
		# A name of two words never breaks over a line
		out += "%s[color=#%s][keycap n=%d]%s[/keycap][/color]%s" % [edge, Colors.hex(Colors.HUD_LABEL),
			key.replace("[lb]", "[").length(), key.replace(" ", RadioLine.KEY_EDGE), edge]
		from = m.get_end()
	return out + text.substr(from)


func _process_custom_fx(fx: CharFXTransform) -> bool:
	# The outlines go down before any letter does
	if _label == null or not fx.outline or fx.relative_index != 0 or not is_typed(fx.range.x):
		return true
	var font := _label.get_theme_font("normal_font")
	var size := _label.get_theme_font_size("normal_font_size")
	var wide := font.get_char_size("0".unicode_at(0), size).x * int(fx.env.get("n", 1))
	var block := Rect2(fx.transform.origin - Vector2(KeyPrompt.KEY_PAD, font.get_ascent(size)),
		Vector2(wide + KeyPrompt.KEY_PAD * 2, font.get_height(size)))
	_label.draw_rect(block, Colors.HUD_KEY)
	_label.draw_rect(Rect2(block.position + Vector2(0, block.size.y), Vector2(block.size.x, KeyPrompt.KEY_LIP)), Colors.HUD_KEY_LIP)
	return true


## Whether the label has typed as far as the character at `index`. `fx.visible` doesn't say: it
## stays true for letters past `visible_characters`.
func is_typed(index: int) -> bool:
	return _label.visible_characters < 0 or index < _label.visible_characters
