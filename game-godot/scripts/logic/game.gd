extends Node
## Autoload "Game": the whole game state (port of Game/js/state.js).
## Logic code changes the data here; the UI never polls it. Instead this node
## emits signals, and UI scripts that connected to them redraw / print.
##   changed            -> "something in the state changed, redraw"   (JS: render())
##   logged(msg, kind)  -> "add a line to the log"                    (JS: log(m, cls))

signal changed
signal logged(message: String, kind: String)

## Row names, top to bottom, as translation keys (locale/strings.csv). Show with tr(NAMES[r]).  (JS: NAMES)
const NAMES := ["ROW_OPP_BACK", "ROW_OPP_FRONT", "ROW_MY_FRONT", "ROW_MY_BACK"]
const ROWS := 4
const COLS := 5
const START_HP := 100
const HAND_MAX := 12
const QUEUE_MAX := 8

# ---------- state (JS: the S object) ----------
var board := Board.new(ROWS, COLS)    ## the zones and everything on them (scripts/logic/board/)
var hp := {"me": START_HP, "opp": START_HP}
var max_hp := {"me": START_HP, "opp": START_HP}
var sh := {"me": 0, "opp": 0}          ## shields
var hand: Array = []                  ## cards in hand: {card_id, name, glyphs}
var queue: Array = []                 ## spell zone; resolves last in, first out (pop_back)
var gy: Array = []                    ## graveyard
var lib: Array = []                   ## card library: {name, glyphs} (no card_id)
var deck: Array = []                  ## draw pile; the top card is the LAST element
var busy := false                     ## true while a Play is resolving
var over := false                     ## true when a player hit 0 HP
var play_no := 0
var speed := 350                      ## ms between resolution steps (JS: speed)

## Card ids. Called card_id (not uid) so they aren't confused with Godot's resource UIDs.
var _next_card_id := 1


## Next unique card id.  (JS: uid)
func next_card_id() -> int:
	_next_card_id += 1
	return _next_card_id - 1


## Card factory: a fresh card with its own card_id and a copy of the glyphs.  (JS: mk)
func mk(card_name: String, glyphs: Array) -> Dictionary:
	return {"card_id": next_card_id(), "name": card_name, "glyphs": Glyphs.clone(glyphs)}


func _ready() -> void:
	# The board reports place/remove/attach; pass it on as our own "changed".
	board.changed.connect(changed.emit)
	reset_board()
	reset_deck()


# ---------- board ----------
## Spawn the stage: empty board plus the sample units.  (JS: resetBoard)
func reset_board() -> void:
	board.clear()
	hp = {"me": START_HP, "opp": START_HP}
	max_hp = {"me": START_HP, "opp": START_HP}
	sh = {"me": 0, "opp": 0}
	over = false
	busy = false
	play_no = 0
	board.place(Unit.new("Goblin", 3, 6), 1, 0)
	board.place(Unit.new("Training Dummy", 0, 12), 1, 2)
	board.place(Unit.new("Cultist", 2, 6), 1, 3)
	board.place(Unit.new("Imp", 2, 5), 0, 1)
	board.place(Unit.new("Totem", 4, 8), 0, 2)
	board.place(Unit.new("Wraith", 5, 7), 0, 4)
	board.place(Unit.new("Squire", 2, 6), 2, 3)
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
		game_log("LOG_DECK_EMPTY", "dim")
		return false
	if hand.size() >= HAND_MAX:
		game_log("LOG_HAND_FULL", "dim", {"max": HAND_MAX})
		return false
	var c: Dictionary = deck.pop_back()
	hand.push_back(c)
	game_log("LOG_DRAW", "good", {"card": c.name})
	changed.emit()
	return true


# ---------- moving cards between hand, spell zone, deck and graveyard ----------
# Cards are found by card_id (not by ==), so two cards with the same name and glyphs
# can never be mixed up.

## Index of `card` in `cards` (matched by card_id), or -1.
func _index_of(cards: Array, card: Dictionary) -> int:
	for i in cards.size():
		if cards[i].card_id == card.card_id:
			return i
	return -1


## Hand -> top of the spell zone.  (JS: toQueue in designer.js)
func to_queue(card: Dictionary) -> bool:
	if busy:
		return false
	var i := _index_of(hand, card)
	if i < 0:
		return false
	if queue.size() >= QUEUE_MAX:
		game_log("LOG_SPELL_ZONE_FULL", "dim", {"max": QUEUE_MAX})
		return false
	queue.push_back(hand.pop_at(i))
	changed.emit()
	return true


## Spell zone -> hand (the ✕ on a queued card).  (JS: the x callback in render.js)
## Like the web version this doesn't check the hand limit: the card came from the hand.
func queue_to_hand(card: Dictionary) -> bool:
	if busy:
		return false
	var i := _index_of(queue, card)
	if i < 0:
		return false
	hand.push_back(queue.pop_at(i))
	changed.emit()
	return true


## Hand -> top of the deck (a hand card dropped on the deck panel).  (JS: #deckZone drop in designer.js)
func hand_to_deck_top(card: Dictionary) -> bool:
	if busy:
		return false
	var i := _index_of(hand, card)
	if i < 0:
		return false
	deck.push_back(hand.pop_at(i))  # top of the deck = last element
	game_log("LOG_PUT_ON_DECK", "sys", {"card": card.name})
	changed.emit()
	return true


## Take a chosen card out of the deck into the hand (double-click in the deck list).
## Silent when busy or the hand is full, like the web version.  (JS: d.ondblclick in render.js)
func take_from_deck(card: Dictionary) -> bool:
	if busy or hand.size() >= HAND_MAX:
		return false
	var i := _index_of(deck, card)
	if i < 0:
		return false
	hand.push_back(deck.pop_at(i))
	game_log("LOG_TAKE_FROM_DECK", "good", {"card": card.name})
	changed.emit()
	return true


## Whole graveyard back to the hand, oldest first, until the hand is full.  (JS: #gyBack)
func gy_to_hand() -> void:
	if busy:
		return
	while not gy.is_empty() and hand.size() < HAND_MAX:
		hand.push_back(gy.pop_front())
	changed.emit()


## Shuffle button.  (JS: #deckShuffle)
func shuffle_deck() -> void:
	if busy:
		return
	deck.shuffle()
	game_log("LOG_DECK_SHUFFLED", "sys")
	changed.emit()


## "Reset to samples" button. reset_deck() is the silent version used at startup.  (JS: #deckReset)
func reset_deck_to_samples() -> void:
	if busy:
		return
	reset_deck()
	game_log("LOG_DECK_RESET", "sys")


# ---------- log ----------
## Tests set this to true: messages go to test_log instead of the screen.  (JS: LOG_MUTE / TEST_LOG)
var log_mute := false
var test_log: Array[String] = []

## Add a log line. `message` is a translation key from locale/strings.csv, e.g.
##   game_log("LOG_DRAW", "good", {"card": c.name})   ->  "You draw Fire Bolt."
## The text's {card} is filled from args. Plain text works too (tr() returns unknown keys as is).
## Not called "log": that name is GDScript's built-in natural logarithm.
func game_log(message: String, kind: String = "", args: Dictionary = {}) -> void:
	var text := tr(message).format(args) if args else tr(message)
	if log_mute:
		test_log.append(text)
		return
	logged.emit(text, kind)
