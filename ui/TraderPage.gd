extends Control
class_name TraderPage

## MOSS's page aboard his carrier, told as a text adventure in the dock's terminal (#352). A few
## lines of scene as the pilot comes aboard, MOSS's greeting, then numbered replies
## (MossTalk.TOPICS) on a TalkLog. "What've you got?" swings his monitor round and, once there
## has been time to read him, brings up his stock (TraderStock) on a StockList beside the talk,
## his last line coming along to the foot until a key is pressed: ENTER buys the row there and
## then, ESC goes back to talking. Back in the talk he answers what was bought, so his voice stays in
## the conversation and the stock screen keeps to names, prices and what a thing does.
## "I should get back." has him see the pilot off; ENTER after that, or ESC any time while
## talking, leaves (`leave_requested`).
##
## SpacePortDialogue opens it (`open`), passes it the keys (`handle`) and shows where it is, the
## day and credits, and its message and keys round it (`place`, `aside`, `message`, `hint`)
## whenever they change (`changed`).

## The pilot wants off: SpacePortDialogue closes.
signal leave_requested
## Something was bought (SpacePortDialogue saves).
signal bought(id: String)
## The seeds went for his stone (SpacePortDialogue saves).
signal traded
## He was asked something new (SpacePortDialogue saves).
signal heard
signal changed
## The data disk was bought, and the pilot has had time to see it: it goes in the ship
## (SpacePortDialogue). `disk_read` is for when that is over.
signal disk_sold

## From the disk being bought to the screen going over to the ship.
const DISK_AFTER := 0.85

enum Mode { TALK, STOCK, LEAVING }

var mode := Mode.TALK
var _gs: GameState = null
var _aboard := Callable()
var _talk: TalkLog
var _stock: StockList
## The topics asked this time aboard, and what was bought while the stock was up.
var _asked: Array[String] = []
var _bought_now: Array[String] = []
var _bought_here: Array[String] = []
## The reply ids offered last, in order.
var _offered: Array[String] = []
## What he said as the stock came up, at the foot until a key is pressed.
var _word := ""
## A refusal shown on the stock until the cursor moves.
var _refused := ""
## The disk is on its way to the ship: no keys till it is back.
var _disk: Tween
## What he said as each thing was bought, by id (a supply's line moves on each time).
var _says := {}
## The calendar day the pilot was last aboard: back the same day, MOSS knows.
static var _met_day := -1


func _init() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_talk = TalkLog.new()
	_talk.set_anchors_preset(Control.PRESET_FULL_RECT)
	_talk.chosen.connect(_on_chosen)
	_talk.changed.connect(changed.emit)
	add_child(_talk)
	_stock = StockList.new(MossTalk.STOCK_HEADING)
	_stock.picked.connect(_on_picked)
	_stock.moved.connect(func(_i: int) -> void: _refused = ""; _show_detail(); changed.emit())
	add_child(_stock)


## Comes aboard: `gs` pays, `aboard` says whether the ship is at his berth (TraderStock.is_open).
## The scene for the first time aboard, a later visit, or back again the same day.
func open(gs: GameState, aboard: Callable) -> void:
	if _disk and _disk.is_valid():
		_disk.kill()
	_gs = gs
	_aboard = aboard
	_asked.clear()
	_bought_here.clear()
	_talk.clear()
	_stock.drop()
	_show_mode(Mode.TALK)
	var progress := gs.progress if gs else null
	if progress:
		progress.mark(Progress.MOSS_MET, str(Calendar.day))
	var met := MossCarrier.met_before(progress, Calendar.day)
	var rock := MossTalk.arrive_rock(progress)
	if _met_day == Calendar.day:
		_talk.write_all(MossTalk.ARRIVE_AGAIN)
		_talk.write_all(rock)
	else:
		var greeting: Array = CrewLines.MOSS_TRADER_GREETING[clampi(met, 0, CrewLines.MOSS_TRADER_GREETING.size() - 1)]
		_talk.write_all(MossTalk.ARRIVE_FIRST if met == 0 else MossTalk.ARRIVE)
		_talk.write_all(rock)
		_talk.write(TalkLog.Kind.SPEECH, " ".join(PackedStringArray(greeting)), MossCarrier.CALLSIGN)
	_met_day = Calendar.day
	_offer_topics()


## Forget the last time aboard (a new game, a test).
static func forget() -> void:
	_met_day = -1


## The keys, while it is up. Returns whether it took the event.
func handle(event: InputEvent) -> bool:
	if _disk and _disk.is_valid():
		return true
	var back := Controls.menu_action(event) == &"menu_back"
	match mode:
		Mode.STOCK:
			if back:
				Sfx.play("ui_back")
				_close_stock()
				return true
			if _word != "" and _stock.takes(event):
				_word = ""
				changed.emit()
			return _stock.handle(event)
		Mode.LEAVING:
			if _talk.handle(event):
				return true
			if back or not event.is_echo() and Controls.menu_action(event) == &"menu_accept" or event.is_action_pressed(&"action"):
				leave_requested.emit()
				return true
			return false
	if back:
		Sfx.play("ui_back")
		leave_requested.emit()
		return true
	return _talk.handle(event)


func _offer_topics() -> void:
	var replies: Array[Dictionary] = []
	_offered.clear()
	var progress := _gs.progress if _gs else null
	for t in MossTalk.topics(progress, _asked):
		_offered.append(t["id"])
		# Asked before, on any visit. His stock is never old news
		replies.append({"text": t["text"], "dim": t["id"] != MossTalk.STOCK and MossTalk.was_asked(progress, _asked, t["id"])})
	_talk.offer(replies)


func _on_chosen(index: int) -> void:
	var id := _offered[index]
	_talk.write(TalkLog.Kind.YOU, MossTalk.said(id))
	match id:
		MossTalk.LEAVE:
			_talk.write(TalkLog.Kind.SPEECH, MossTalk.BYE_LOADED if not _bought_here.is_empty() else MossTalk.BYE, MossCarrier.CALLSIGN)
			_talk.write(TalkLog.Kind.PROSE, MossTalk.LEAVING)
			_show_mode(Mode.LEAVING)
			return
		MossTalk.STOCK:
			_talk.write_all(MossTalk.STOCK_OPEN)
			_talk.then_after_reading(_open_stock)
			return
		MossTalk.SEEDS:
			_trade_seeds()
			_offer_topics()
			return
	_talk.write_all(MossTalk.ANSWERS[id] if not id in _asked else MossTalk.ASKED_AGAIN)
	if not id in _asked:
		_asked.append(id)
		if _gs and _gs.progress.mark(Progress.MOSS_ASKED, id):
			heard.emit()
	_offer_topics()


## The seeds for his stone, once. All of it is done before he has said a word of it, so leaving,
## undocking or quitting while the lines type out changes nothing: the ledger first (from then
## on he has traded, and MossCarrier.ensure_stone owes the world a stone), then the stone out by
## the berth, then the save.
func _trade_seeds() -> void:
	if not _gs.progress.flagged(Progress.SEEDS_HELD) or not _gs.progress.flag(Progress.SEEDS_TRADED):
		return
	_talk.write_all(MossTalk.seeds_lines(_gs.progress.seed_bumps(),
		MossTalk.rock_noticed(_gs.progress), MossTalk.was_asked(_gs.progress, _asked, "rock")))
	var carrier := MossCarrier.find(get_tree())
	if carrier:
		carrier.ensure_stone()
	traded.emit()


func _open_stock() -> void:
	_bought_now.clear()
	_refused = ""
	_word = "%s: %s" % [MossCarrier.CALLSIGN, _talk.last_said(MossCarrier.CALLSIGN)]
	_stock.select(0)
	Sfx.play("panel_in")
	_stock.open()
	_show_mode(Mode.STOCK)
	_refresh_stock()


func _close_stock() -> void:
	_show_mode(Mode.TALK)
	_talk.held = true  # nothing is said till the stock is out of the way
	_stock.shut(func() -> void: _talk.held = false)
	_talk.set_old()
	if _bought_now.is_empty():
		_talk.write_all(MossTalk.STOCK_NOTHING)
	else:
		var spent := 0
		var names := PackedStringArray()
		for id in _bought_now:
			spent += int(TraderStock.item(id)["cost"])
			if not TraderStock.item(id)["label"] in names:
				names.append(TraderStock.item(id)["label"])
		_talk.write(TalkLog.Kind.NOTE, "BOUGHT  %s  %s CR" % [", ".join(names), thousands(spent)])
		_talk.write(TalkLog.Kind.PROSE, MossTalk.STOCK_BOUGHT_DISK if _bought_now == [TraderStock.MARKED_PAGES] else MossTalk.STOCK_BOUGHT)
		# His word on the last two things bought, without saying the same thing twice
		var said := PackedStringArray()
		for id in _bought_now.slice(-2):
			var line := _says[id] as String
			if line != "" and not line in said:
				said.append(line)
				_talk.write(TalkLog.Kind.SPEECH, line, MossCarrier.CALLSIGN)
		_talk.write(TalkLog.Kind.SPEECH, MossTalk.ANYTHING_ELSE, MossCarrier.CALLSIGN)
	_asked.append(MossTalk.STOCK)
	_offer_topics()



## The disk is in, and the pilot is back from the ship's screen: to the talk, where he answers it.
func disk_read() -> void:
	if mode == Mode.STOCK:
		_close_stock()


func _on_picked(index: int) -> void:
	var id: String = TraderStock.ITEMS[index]["id"]
	var why := TraderStock.buy(_gs, id, _aboard.call() if _aboard.is_valid() else false, Calendar.day)
	if why != "":
		Sfx.play("ui_deny")
		_refused = why
	else:
		Sfx.play("buy")
		_refused = ""
		_bought_now.append(id)
		_bought_here.append(id)
		_says[id] = TraderStock.says(_gs, id)
		bought.emit(id)
		if id == TraderStock.MARKED_PAGES:
			_disk = create_tween()
			_disk.tween_interval(DISK_AFTER)
			_disk.tween_callback(disk_sold.emit)
	_refresh_stock()


func _refresh_stock() -> void:
	var rows: Array[Dictionary] = []
	for it in TraderStock.ITEMS:
		var id: String = it["id"]
		var done := TraderStock.owns(_gs, id) or TraderStock.sold_out(_gs, id)
		rows.append({
			"label": it["label"],
			"right": ("OWNED" if TraderStock.owns(_gs, id) else "GONE") if done else thousands(it["cost"]),
			"price": StockList.Price.DONE if done else (StockList.Price.SHORT if _credits_now() < int(it["cost"]) else StockList.Price.OK),
		})
	_stock.show_items(rows)
	_show_detail()
	changed.emit()


func _show_detail() -> void:
	var it: Dictionary = TraderStock.ITEMS[_stock.selected()]
	var warn := ""
	if _refused != "":
		warn = "%s: %s" % [MossCarrier.CALLSIGN, _refused]
	elif not (TraderStock.owns(_gs, it["id"]) or TraderStock.sold_out(_gs, it["id"])) and _credits_now() < int(it["cost"]):
		warn = "%s SHORT." % thousands(int(it["cost"]) - _credits_now())
	_stock.set_detail(with_keys(it["text"]), warn)


func _credits_now() -> int:
	return _gs.stores if _gs else 0


func _show_mode(m: Mode) -> void:
	mode = m
	changed.emit()


func place() -> String:
	return MossTalk.PLACE


## The day, and the credits.
func aside() -> String:
	return "DAY %03d   %s CR" % [Calendar.day, thousands(_credits_now())]


func message() -> String:
	match mode:
		Mode.STOCK:
			if _word != "":
				return _word
			return _stock.warning() if _stock.warning() != "" else "READY"
		Mode.LEAVING:
			return _talk.message() if _talk.busy() else "AIRLOCK OPEN"
	return _talk.message()


## The key hint for what is up now.
func hint() -> String:
	if mode == Mode.STOCK:
		return Controls.menu_hint("BUY", "BACK")
	if mode == Mode.LEAVING and not _talk.busy():
		return "%s LEAVE" % Controls.label(&"menu_accept")
	return _talk.hint("CONFIRM", "LEAVE")


## The talk, for asking what is said and offered.
func talk() -> TalkLog:
	return _talk


## The stock, for asking what it shows.
func stock() -> StockList:
	return _stock


## `text` with each `{key:<action>}` filled with that action's key (Controls.label).
static func with_keys(text: String) -> String:
	var regex := RegEx.create_from_string("\\{key:([a-z_]+)\\}")
	var out := text
	for m in regex.search_all(text):
		out = out.replace(m.get_string(), Controls.label(m.get_string(1)))
	return out


## `n` with commas between its thousands: 99999 -> "99,999".
static func thousands(n: int) -> String:
	var digits := str(absi(n))
	var out := ""
	while digits.length() > 3:
		out = "," + digits.right(3) + out
		digits = digits.left(digits.length() - 3)
	return ("-" if n < 0 else "") + digits + out
