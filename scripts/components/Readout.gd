extends Node2D
class_name Readout

const LEAVE_MARGIN := 60.0

@export var key := ""
@export var heading := "":
	set(v):
		heading = Loc.t(v)
@export var title := "":
	set(v):
		title = Loc.t(v)
@export var category := "":
	set(v):
		category = Loc.t(v)
@export var rows: Array[ReadoutRow] = []
@export var undecipherable := false
@export var reach := 260.0
@export var discoverable := false

static var _kinds := {}

var _visited := false


func _ready() -> void:
	add_to_group("readouts")


static func on(owner_node: Node) -> Readout:
	for child in owner_node.get_children():
		if child is Readout:
			return child
	return null


func _physics_process(_dt: float) -> void:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if ship == null or ship.is_gone():
		return
	if not readable():
		_visited = false
		return
	var distance := global_position.distance_to(ship.global_position)
	if _visited:
		_visited = distance <= reach + LEAVE_MARGIN
	elif distance <= reach and nearest_in_reach(get_tree(), ship.global_position) == self:
		_visited = true
		read()


static func nearest_in_reach(tree: SceneTree, at: Vector2) -> Readout:
	var best: Readout = null
	var best_d := INF
	for node in tree.get_nodes_in_group("readouts"):
		var r := node as Readout
		if r == null or not r.readable():
			continue
		var d := at.distance_to(r.global_position)
		if d <= r.reach and d < best_d:
			best = r
			best_d = d
	return best


func readable() -> bool:
	if not discoverable:
		return true
	var source := get_parent()
	return source != null and source.has_method("is_found") and source.is_found()


func world_bounds() -> Rect2:
	var source := get_parent()
	if source and source.has_method("readout_bounds"):
		return source.readout_bounds()
	return drawn_bounds(source if source is Node2D else self)


static func drawn_bounds(thing: Node2D) -> Rect2:
	var out := Rect2()
	var any := false
	for node in drawn_polygons(thing):
		for point in node.polygon:
			var at: Vector2 = node.global_transform * (point + node.offset)
			out = out.expand(at) if any else Rect2(at, Vector2.ZERO)
			any = true
	return out if any else Rect2(thing.global_position - Vector2(16, 16), Vector2(32, 32))


static func drawn_polygons(root: Node) -> Array[Polygon2D]:
	var out: Array[Polygon2D] = []
	if root is Polygon2D and (root as Polygon2D).visible:
		out.append(root)
	for child in root.get_children():
		out.append_array(drawn_polygons(child))
	return out


static func register_kind(at: String, kind_heading: String, kind_title: String, kind_category: String,
		kind_rows: Array[ReadoutRow]) -> void:
	_kinds[at] = {"heading": kind_heading, "title": kind_title, "category": kind_category, "rows": kind_rows}


static func kind(at: String) -> Dictionary:
	return _kinds.get(at, {})


func read() -> void:
	var gs := GameState.of(self)
	var at := ledger_key()
	if gs and at != "":
		gs.progress.mark(Progress.READ_READOUTS, at)
	EventBus.readout_read.emit(self, shown_rows())


func ledger_key() -> String:
	var source := get_parent()
	if source and source.has_method("save_key"):
		var own: String = source.save_key()
		return "%s:%s" % [key, own] if own != "" else ""
	return key


func is_read() -> bool:
	var gs := GameState.of(self)
	var at := ledger_key()
	return gs != null and at != "" and gs.progress.holds(Progress.READ_READOUTS, at)


func shown_heading() -> String:
	return garble(heading, ledger_key() + "/h") if undecipherable else heading

func shown_rows() -> Array[ReadoutRow]:
	var out := rows_now()
	if not undecipherable:
		return out
	var noise: Array[ReadoutRow] = []
	for i in out.size():
		var row := out[i]
		var salt := "%s/%d" % [ledger_key(), i]
		noise.append(ReadoutRow.make(garble(row.label, salt + "l"), garble(row.value, salt + "v")))
	return noise


static func garble(text: String, salt: String) -> String:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(salt)
	var glyphs := RobotFaces.GLITCH_CHARS
	var out := ""
	for c in text:
		out += c if c == " " else glyphs[rng.randi() % glyphs.length()]
	return out


func rows_now() -> Array[ReadoutRow]:
	var source := get_parent()
	if source and source.has_method("readout_rows"):
		return source.readout_rows()
	return rows.duplicate()
