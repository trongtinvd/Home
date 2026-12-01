extends Node
## Autoload "Game": the whole game state (port of Game/js/state.js).
## Logic code changes the data here; the UI never polls it. Instead this node
## emits signals, and UI scripts that connected to them redraw / print.
##   changed            -> "something in the state changed, redraw"   (JS: render())
##   logged(msg, kind)  -> "add a line to the log"                    (JS: log(m, cls))

signal changed
signal logged(message: String, kind: String)

## Row names, top to bottom.  (JS: NAMES)
const NAMES := ["Opponent back row", "Opponent front row", "My front row", "My back row"]
const ROWS := 4
const COLS := 5
const START_HP := 100
const HAND_MAX := 12
const QUEUE_MAX := 8

# ---------- state (JS: the S object) ----------
var board: Array = []                 ## board[row][col] = unit Dictionary, or null = empty zone
var hp := {"me": START_HP, "opp": START_HP}
var max_hp := {"me": START_HP, "opp": START_HP}
var sh := {"me": 0, "opp": 0}          ## shields
var hand: Array = []                  ## cards in hand: {uid, name, glyphs}
var queue: Array = []                 ## spell zone; resolves last in, first out (pop_back)
var gy: Array = []                    ## graveyard
var lib: Array = []                   ## card library: {name, glyphs} (no uid)
var deck: Array = []                  ## draw pile; the top card is the LAST element
var busy := false                     ## true while a Play is resolving
var over := false                     ## true when a player hit 0 HP
var play_no := 0
var speed := 350                      ## ms between resolution steps (JS: speed)

var _uid_n := 1


## Next unique card id.  (JS: uid)
func next_uid() -> int:
	_uid_n += 1
	return _uid_n - 1


## Card factory: a fresh card with its own uid and a copy of the glyphs.  (JS: mk)
func mk(card_name: String, glyphs: Array) -> Dictionary:
	return {"uid": next_uid(), "name": card_name, "glyphs": Glyphs.clone(glyphs)}


static func unit(unit_name: String, atk: int, unit_hp: int) -> Dictionary:
	return {"name": unit_name, "atk": atk, "hp": unit_hp, "max": unit_hp, "sh": 0}


func _ready() -> void:
	reset_board()
	reset_deck()


# ---------- board ----------
func reset_board() -> void:
	board = []
	for r in ROWS:
		var row := []
		row.resize(COLS)  # resize fills with null = empty zones
		board.append(row)
	hp = {"me": START_HP, "opp": START_HP}
	max_hp = {"me": START_HP, "opp": START_HP}
	sh = {"me": 0, "opp": 0}
	over = false
	busy = false
	play_no = 0
	board[1][0] = unit("Goblin", 3, 6)
	board[1][2] = unit("Training Dummy", 0, 12)
	board[1][3] = unit("Cultist", 2, 6)
	board[0][1] = unit("Imp", 2, 5)
	board[0][2] = unit("Totem", 4, 8)
	board[0][4] = unit("Wraith", 5, 7)
	board[2][3] = unit("Squire", 2, 6)
	changed.emit()


# ---------- sample deck ----------
# Small helpers so SAMPLES reads like the JS version (V, T_, ZONE).
func _v(n: float) -> Dictionary:
	return Glyphs.make("value", {"mode": "num", "num": n})

func _t(side: String, kind: String) -> Dictionary:
	return Glyphs.make("objtype", {"side": side, "kind": kind})

func _zone() -> Array:  # a random empty zone on my side
	return [Glyphs.make("auto"), _t("mine", "empty")]

func _i(id: String, p: Dictionary = {}) -> Dictionary:
	return Glyphs.make(id, p)


## [[name, glyphs], ...]. A function instead of a const because make() runs code.  (JS: SAMPLES)
func samples() -> Array:
	return [
		["Fire Bolt", [_i("magicdmg"), _i("manual"), _v(4)]],
		["Wild Spark", [_i("magicdmg"), _i("auto"), _v(2)]],
		["Executioner", [_i("magicdmg"), _i("manual"), _i("value", {"mode": "stat", "stat": "hp"}), _i("copyt")]],
		["Swarm Breaker", [_i("magicdmg"), _i("auto"), _i("value", {"mode": "enemy"})]],
		["Grave Fury", [_i("magicdmg"), _i("manual"), _i("math2", {"op": "add"}), _i("value", {"mode": "gy"}), _v(1)]],
		["Life Tax", [_i("magicdmg"), _i("manual"), _i("math2", {"op": "div"}), _i("value", {"mode": "stat", "stat": "hp"}), _i("topp"), _v(10)]],
		["Call Wolf", [_i("summon"), _i("manual"), _t("mine", "empty"), _i("string", {"mode": "text", "text": "Wolf"}), _v(2), _v(3)]],
		["Stone Golem", [_i("summon")] + _zone() + [_i("string", {"mode": "text", "text": "Golem"}), _i("math2", {"op": "mul"}), _v(2), _v(3), _v(8)]],
		["Doppelganger", [_i("summon"), _i("manual"), _t("mine", "empty"), _i("string", {"mode": "name"}), _i("manual"), _t("any", "unit"),
			_i("value", {"mode": "stat", "stat": "power"}), _i("copyt"), _i("value", {"mode": "stat", "stat": "hp"}), _i("copyt")]],
		["Backstab", [_i("magicdmg"), _i("topp"), _i("groupstat", {"group": "enemy", "agg": "max", "stat": "power"})]],
		["Twin Sprites", [_i("summon")] + _zone() + [_i("string", {"mode": "text", "text": "Sprite"}), _v(1), _v(1), _i("summon")] + _zone()
			+ [_i("string", {"mode": "text", "text": "Sprite"}), _v(1), _v(1)]],
	]


## New shuffled deck of the samples; adds any missing sample to the library.  (JS: resetDeck)
func reset_deck() -> void:
	deck = []
	for s in samples():
		deck.append(mk(s[0], s[1]))
		if not lib.any(func(c): return c.name == s[0]):
			lib.append({"name": s[0], "glyphs": Glyphs.clone(s[1])})
	deck.shuffle()  # built-in Fisher-Yates, same as the JS shuffle()
	changed.emit()


## Move the top card of the deck to the hand.  (JS: drawTop)
func draw_top() -> bool:
	if busy:
		return false
	if deck.is_empty():
		game_log("Your deck is empty.", "dim")
		return false
	if hand.size() >= HAND_MAX:
		game_log("Hand is full (%d)." % HAND_MAX, "dim")
		return false
	var c: Dictionary = deck.pop_back()
	hand.push_back(c)
	game_log("You draw %s." % c.name, "good")
	changed.emit()
	return true


# ---------- log ----------
## Tests set this to true: messages go to test_log instead of the screen.  (JS: LOG_MUTE / TEST_LOG)
var log_mute := false
var test_log: Array[String] = []

## Not called "log": that name is GDScript's built-in natural logarithm.
func game_log(message: String, kind: String = "") -> void:
	if log_mute:
		test_log.append(message)
		return
	logged.emit(message, kind)
