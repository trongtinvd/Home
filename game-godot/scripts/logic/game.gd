extends Node
## Autoload "Game": the whole game state (port of Game/js/state.js).
## Logic code changes the data here; the UI never polls it and never changes it directly.
##
## Since phase 7 the UI learns about changes from ONE ordered stream of events:
##   signal event(ev)  with ev.type:
##     "state"          ev.state = snapshot(): everything the screen shows, at this moment
##     "log"            ev.text, ev.kind: a log line                      (JS: log())
##     "wait"           ev.time: pause this many steps of `speed` (animations) (JS: sleep())
##     "stack"          ev.card ({} = none), ev.message: the stack bar      (JS: setStack())
##     "stack_message"  ev.message: only the stack bar's text
##     "chip"           ev.index: light up that glyph chip of the resolving card (JS: hi())
##     "flash"          ev.zone = [row, col]: flash a zone                  (JS: flashCell())
##     "choose"         ev.request (TargetRequest): the rules wait for a target pick, a Choose
##                      branch, or (kind "sort", phase 2) the order of new triggered spells
## The logic doesn't wait for the UI: a Play resolves at once and the UI replays the
## events at its own pace (scripts/ui/event_player.gd).

signal event(ev: Dictionary)

## Row names, top to bottom, as translation keys (locale/strings.csv). Show with tr(NAMES[r]).  (JS: NAMES)
const NAMES := ["ROW_OPP_BACK", "ROW_OPP_FRONT", "ROW_MY_FRONT", "ROW_MY_BACK"]
const ROWS := 4
const COLS := 5
const START_HP := 100
# (No hand limit since 2026-12-04.)

# ---------- state (JS: the S object) ----------
var board := Board.new(ROWS, COLS)    ## the zones and everything on them (scripts/logic/board/)
var players := {"me": Player.new("me", START_HP), "opp": Player.new("opp", START_HP)}
var hand: Array = []                  ## cards in hand: {card_id, name, glyphs, frame fields (CardFrames)}
## Spell zone; resolves last in, first out (pop_back). Shown oldest on top: a new spell goes
## BELOW the others, so the waiting ones never move (2026-12-04). Each card here also carries
## (enter_spell_zone): max_hp, damage (its ledger), from ("card" | "ability"), caster_side
## ("me" | "opp"). A spell cast by a unit's trigger also has caster_object (the unit's
## object_id) and when (the event). Magic damage can hit them ("spell:<card_id>").
var queue: Array = []
## Graveyard: resolved and countered cards, and dead units as records {kind: "unit", ...}.
var gy: Array = []
var deck: Array = []                  ## draw pile; the top card is the LAST element
var busy := false                     ## true while a Play is resolving (waiting for a target pick)
var over := false                     ## true when a player hit 0 HP
var play_no := 0
## Units made from each unit card this game, dead ones included: card name -> count.
## The second Cultist is "Cultist #2" (Rules.make_unit). Reset with the board.
var unit_counts := {}
## Phase 2 (triggers, 2026-12-04):
## Whose turn it is ("me" | "opp"). There are no turns yet: a sandbox setting. When several
## triggers fire at once, the player whose turn it is NOT puts theirs on the spell zone first.
var turn_player := "me"
## Every event so far (Rules.emit): {event_id, event, subject, subject_key, source, play_no}.
var history: Array = []
## Triggered spells waiting to go onto the spell zone (Rules.place_triggers puts them there
## as soon as the spell that is resolving has finished, or right away outside a play).
var pending_triggers: Array = []
## card_id of a triggered spell -> {unit, subject}: what This unit / Event subject mean in it.
## Live objects, so kept here and not on the card (snapshots stay plain values).
var bindings := {}
var speed := 350                      ## ms per "wait" step; the UI's event player uses it (JS: speed)
## Tests (phase 12) switch this on: no events go to the UI at all, so the screen keeps
## showing your game while the tests play on their own board.
var mute_events := false
## Spawn the demo attachments on reset (a pilot in a mech, a sword on the Squire...), to try
## targeting attached objects. Tests switch this off.
var demo_attachments := true

## The rules engine (scripts/logic/rules/rules.gd).
var rules := Rules.new(self)
## The pick the rules are waiting for, or null.  (JS: targeting)
var choosing: TargetRequest = null
## Tests: answers for target prompts, as target keys ("zone:2:0", "obj:5", "player:opp",
## "" = skip). null = ask the player.  (JS: TEST_PICKS)
var test_picks: Variant = null
## Tests: answers for trigger sorting, each an Array of card_ids (top first) or a
## Callable(entries) -> card_ids. Used only while test_picks is set; none left = keep the
## order they fired in.
var test_sorts: Array = []

## Card ids. Called card_id (not uid) so they aren't confused with Godot's resource UIDs.
var _next_card_id := 1


## Next unique card id.  (JS: uid)
func next_card_id() -> int:
	_next_card_id += 1
	return _next_card_id - 1


## Card factory: a fresh card with its own card_id and a copy of the glyphs.  (JS: mk)
## pool = "premade" for a copy of a premade card: while it runs, its capsules may only call
## premade cards (see CardPools).
## frame = the card's frame fields (CardFrames: frame, hp, power, types, abilities), copied.
## A card made without them is a spell with no HP: illegal (version 2 cards).
func mk(card_name: String, glyphs: Array, pool := "", frame: Dictionary = {}) -> Dictionary:
	var c := {"card_id": next_card_id(), "name": card_name, "glyphs": Glyphs.clone(glyphs)}
	c.merge(CardFrames.fields(frame))
	if pool != "":
		c.pool = pool
	return c


## A copy of a whole card (from a pool, the designer...) as a new card in play.
func mk_card(c: Dictionary, pool := "") -> Dictionary:
	return mk(c.name, c.get("glyphs", []), pool, c)


## Names of every card in hand, spell zone, deck and graveyard (for default names).
func card_names() -> Dictionary:
	var out := {}
	for list in [hand, queue, deck, gy]:
		for c in list:
			out[c.name] = true
	return out


func _ready() -> void:
	reset_board()
	reset_deck()


# ---------- events for the UI ----------

## Send one event to the UI (see the list at the top).
func emit_event(ev: Dictionary) -> void:
	if rules.aborting or mute_events:
		return  # a play being thrown away by reset_board, or tests running: show nothing
	event.emit(ev)


## "The state changed, redraw": sends a snapshot.  (JS: render())
func state() -> void:
	emit_event({"type": "state", "state": snapshot()})


## A copy of everything the screen shows, made of plain values (Dictionaries, Arrays,
## numbers, strings). The UI draws only from these. Because it is a copy, the UI can keep
## showing an older moment while the rules are already further.
func snapshot() -> Dictionary:
	return {
		"zones": board.zones().map(func(z: Zone): return z.snapshot()),  # row by row
		"players": {"me": players.me.snapshot(), "opp": players.opp.snapshot()},
		# Cards are never edited after they are made, so copying the lists is enough.
		# The spell zone's cards change while waiting (their damage ledger): copy them whole.
		"hand": hand.duplicate(), "queue": queue.duplicate(true),
		"gy": gy.duplicate(), "deck": deck.duplicate(),
		"busy": busy, "over": over, "turn_player": turn_player,
	}


# ---------- player actions ----------

## Do one player action, described as a Dictionary {type, card?}. The UI sends every
## action through here (via its action queue), so it can also preview queued ones.
func run_action(a: Dictionary) -> void:
	match a.type:
		"play": play()
		"draw_top": draw_top()
		"to_queue": to_queue(a.card)
		"queue_to_hand": queue_to_hand(a.card)
		"hand_to_deck_top": hand_to_deck_top(a.card)
		"take_from_deck": take_from_deck(a.card)
		"gy_to_hand": gy_to_hand()
		"shuffle_deck": shuffle_deck()
		"reset_deck": reset_deck_to_samples()
		"add_to_hand": add_to_hand(a.card)
		"add_to_deck": add_to_deck(a.card)
		"activate": activate(a.object_id, a.index)
	if a.type != "play":
		rules.checkpoint()  # passives may read the hand, the graveyard... (phase 4)


## Play button: resolve the spell zone.  (JS: playAll)
## A coroutine: if a card asks for a manual target, it pauses there and this call returns;
## the play continues inside choose_target(). Not awaited here on purpose.
func play() -> void:
	rules.play_all()


## The player picked a target (key from the request), or skipped (""). The play continues
## right inside this call.  (JS: choose)
func choose_target(key: String) -> void:
	var request := choosing
	if request == null:
		return
	choosing = null
	request.chosen.emit(key if request.allows(key) else "")


## The player sorted new triggered spells (a "sort" request): `order` = their card_ids, top
## (goes on the spell zone first) to bottom; `trashed` = skipped ones (only those the request
## lets be skipped; triggers can't). The play continues right inside this call.
func choose_sort(order: Array, trashed: Array = []) -> void:
	var request := choosing
	if request == null or request.kind != "sort":
		return
	choosing = null
	request.order = order.duplicate()
	request.trashed = trashed.duplicate()
	request.chosen.emit("sorted")


## Sandbox setting: whose turn it is.
func set_turn_player(who: String) -> void:
	turn_player = who
	state()


# ---------- board ----------
## Spawn the stage: empty board plus the sample units.  (JS: resetBoard)
## Also stops a play that waits for a target pick (its card goes to the graveyard).
func reset_board() -> void:
	if choosing:
		# Answer "skip" with aborting on: the paused play continues right here, but every
		# step checks `aborting` and returns, and no events or log lines go out meanwhile.
		# (Just forgetting the request would leave the paused functions in memory forever.)
		rules.aborting = true
		choose_target("")
		rules.aborting = false
	board.clear()
	pending_triggers = []
	bindings = {}
	history = []
	players = {"me": Player.new("me", START_HP), "opp": Player.new("opp", START_HP)}
	over = false
	busy = false
	play_no = 0
	unit_counts = {}
	board.place(Unit.new("Goblin", 3, 6), 1, 0)
	board.place(Unit.new("Training Dummy", 0, 12), 1, 2)
	board.place(Unit.new("Cultist", 2, 6), 1, 3)
	board.place(Unit.new("Imp", 2, 5), 0, 1)
	board.place(Unit.new("Totem", 4, 8), 0, 2)
	board.place(Unit.new("Wraith", 5, 7), 0, 4)
	board.place(Unit.new("Squire", 2, 6), 2, 3)
	if demo_attachments:
		_spawn_demo_attachments()
	rules.checkpoint()  # passives of the stage's units (phase 4)
	state()


## Things attached to other things, to try picking attached targets:
##   a Pilot (unit) inside the opponent's Totem: both are creatures -> menu with both
##   a Pilot inside a Mech hull (not a creature): only the pilot is -> hover menu
##   a Sword (plain object) on my Squire
## And (phase 2) a Hex Sentry for the opponent, to see the opponent's triggers fire.
func _spawn_demo_attachments() -> void:
	board.attach(Unit.new("Pilot", 1, 3), board.zone(0, 2).first_unit())
	var hull: BoardObject = board.place(BoardObject.new("Mech hull"), 0, 0)
	board.attach(Unit.new("Pilot", 2, 4), hull)
	board.attach(BoardObject.new("Sword"), board.zone(2, 3).first_unit())
	var sentry := CardPools.find("Hex Sentry")
	if not sentry.is_empty():
		board.place(rules.build_unit(sentry, "opp"), 0, 3)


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


## The premade card pool: [[name, glyphs, frame fields], ...] (CardPools.premade() reads
## it). A function instead of a const because make() runs code.  (JS: SAMPLES)
## Every card has one top node (2026-12-03): Twin Sprites bundles its two Summons with And.
## Every spell has HP (2026-12-03, the counter mechanic): _hp(n). Unit cards: _unit().
func samples() -> Array:
	return [
		["Fire Bolt", [_i("magicdmg"), _i("manual"), _v(4)], _hp(1)],
		["Wild Spark", [_i("magicdmg"), _i("auto"), _v(2)], _hp(1)],
		["Executioner", [_i("magicdmg"), _i("manual"), _i("value", {"mode": "stat", "stat": "hp"}), _i("copyt")], _hp(2)],
		["Swarm Breaker", [_i("magicdmg"), _i("auto"), _i("value", {"mode": "enemy"})], _hp(1)],
		["Grave Fury", [_i("magicdmg"), _i("manual"), _i("math2", {"op": "add"}), _i("value", {"mode": "gy"}), _v(1)], _hp(1)],
		["Life Tax", [_i("magicdmg"), _i("manual"), _i("math2", {"op": "div"}), _i("value", {"mode": "stat", "stat": "hp"}), _i("topp"), _v(10)], _hp(1)],
		["Call Wolf", [_i("summon"), _i("manual"), _t("mine", "empty"), _i("string", {"mode": "text", "text": "Wolf"}), _v(2), _v(3)], _hp(1)],
		["Stone Golem", [_i("summon")] + _zone() + [_i("string", {"mode": "text", "text": "Golem"}), _i("math2", {"op": "mul"}), _v(2), _v(3), _v(8)], _hp(2)],
		["Doppelganger", [_i("summon"), _i("manual"), _t("mine", "empty"), _i("string", {"mode": "name"}), _i("manual"), _t("any", "unit"),
			_i("value", {"mode": "stat", "stat": "power"}), _i("copyt"), _i("value", {"mode": "stat", "stat": "hp"}), _i("copyt")], _hp(2)],
		["Backstab", [_i("magicdmg"), _i("topp"), _i("groupstat", {"group": "enemy", "agg": "max", "stat": "power"})], _hp(1)],
		["Twin Sprites", [_i("and"), _i("summon")] + _zone() + [_i("string", {"mode": "text", "text": "Sprite"}), _v(1), _v(1), _i("summon")] + _zone()
			+ [_i("string", {"mode": "text", "text": "Sprite"}), _v(1), _v(1)], _hp(2)],
		# Logic nodes and capsules (2026-12-03)
		["Double Fire Bolt", [_i("and"), _i("capsule"), _s("Fire Bolt"), _i("capsule"), _s("Fire Bolt")], _hp(2)],
		["Finisher", [_i("if"), _i("math2", {"op": "lt"}), _i("value", {"mode": "stat", "stat": "hp"}), _i("topp"), _v(20),
			_i("magicdmg"), _i("topp"), _v(10), _i("magicdmg"), _i("topp"), _v(2)], _hp(3)],
		["Fork", [_i("choose"), _i("magicdmg"), _i("topp"), _v(5),
			_i("summon"), _i("manual"), _t("mine", "empty"), _s("Wolf"), _v(2), _v(3)], _hp(2)],
		# Card frames (2026-12-03): unit cards, spells that summon them, the counter mechanic
		["Grey Wolf", [], _unit(2, 3, ["Canis lupus"])],
		["Cultist", [], _unit(2, 6, ["Homo sapiens"],
			[{"when": "summoned", "scope": "self", "hp": [_v(1)], "condition": [], "effect": [_i("magicdmg"), _i("topp"), _v(1)]}])],
		["Barn Owl", [], _unit(1, 2, ["Tyto alba"], [],
			[{"name": "Swoop", "hp": [_v(1)], "condition": [], "effect": [_i("magicdmg"), _i("manual"), _t("enemy", "creature"), _v(1)]}])],
		["Call the Pack", [_i("and"), _i("summonunit"), _i("auto"), _t("mine", "empty"), _s("Grey Wolf"),
			_i("summonunit"), _i("auto"), _t("mine", "empty"), _s("Grey Wolf")], _hp(2)],
		["Spell Snap", [_i("magicdmg"), _i("manual"), _t("any", "spell"), _v(3)], _hp(1)],
		["Mend", [_i("removedmg"), _i("manual"), _t("mine", "creature"), _v(3)], _hp(1)],
		["Second Wind", [_i("gainlife"), _i("tme"), _v(5)], _hp(1)],
		["Beast Bane", [_i("if"), _i("istype"), _i("manual"), _t("enemy", "creature"), _s("Mammalia"),
			_i("magicdmg"), _i("copyt"), _v(5), _i("magicdmg"), _i("copyt"), _v(1)], _hp(1)],
		# Triggers (phase 2, 2026-12-04)
		["Herald", [], _unit(1, 3, ["Homo sapiens"],
			[{"when": "summoned", "scope": "ally", "hp": [_v(1)], "condition": [], "effect": [_i("gainlife"), _i("tme"), _v(1)]}])],
		["Hex Sentry", [], _unit(1, 4, ["Corvus corax"],
			[{"when": "spell_resolved", "scope": "enemy", "hp": [_v(1)], "condition": [], "effect": [_i("magicdmg"), _i("topp"), _v(1)]}])],
		# Passives (phase 4, 2026-12-04)
		["Pack Leader", [], _unit(2, 4, ["Canis lupus"], [], [],
			[{"condition": [], "effect": [_i("statmod", {"stat": "power"}), _i("allunits", {"group": "mine", "self": "exclude"}), _v(1)]}])],
		["Oathkeeper", [], _unit(2, 4, ["Homo sapiens"], [], [],
			[{"condition": [_i("math2", {"op": "lt"}), _i("value", {"mode": "stat", "stat": "hp"}), _i("tme"), _v(20)],
				"effect": [_i("statmod", {"stat": "maxhp"}), _i("thisunit"), _v(3)]}])],
	]


func _hp(n: float) -> Dictionary:
	return {"frame": CardFrames.SPELL, "hp": [_v(n)]}


func _unit(power: float, hp: float, types: Array, triggers := [], activate := [], passive := []) -> Dictionary:
	return {"frame": CardFrames.UNIT, "power": [_v(power)], "hp": [_v(hp)], "types": types,
		"triggers": triggers, "activate": activate, "passive": passive}


func _s(text: String) -> Dictionary:
	return Glyphs.make("string", {"mode": "text", "text": text})


## New shuffled deck: one copy of every premade card.  (JS: resetDeck)
func reset_deck() -> void:
	deck = []
	for c in CardPools.premade():
		deck.append(mk_card(c, "premade"))
	deck.shuffle()  # built-in Fisher-Yates, same as the JS shuffle()
	state()


## Move the top card of the deck to the hand.  (JS: drawTop)
func draw_top() -> bool:
	if busy:
		return false
	if deck.is_empty():
		game_log("LOG_DECK_EMPTY", "dim")
		return false
	var c: Dictionary = deck.pop_back()
	hand.push_back(c)
	game_log("LOG_DRAW", "good", {"card": c.name})
	state()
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


## Hand -> the spell zone (below the spells already waiting: it resolves first).
## (JS: toQueue in designer.js)
## The simulator just does it (2026-12-04): a unit card picks its zone when it resolves, and
## refusing a summon card while my front row is full is the UI's job (main.gd).
## Its spell_played triggers go onto the spell zone right after it (Rules.place_triggers):
## that may ask the player to sort them, so this is a coroutine and Game is busy meanwhile.
func to_queue(card: Dictionary) -> bool:
	if busy:
		return false
	var i := _index_of(hand, card)
	if i < 0:
		return false
	var c: Dictionary = hand.pop_at(i)
	queue.push_back(c)
	enter_spell_zone(c)
	state()
	if not pending_triggers.is_empty():
		busy = true
		await rules.place_triggers()
		busy = false
		state()
	return true


## Phase 3 (2026-12-04): unit `object_id` uses its activated ability number `index` (in card
## order). The spell it casts goes straight onto the spell zone, below the waiting ones (it
## resolves first), with the ability's HP; then its spell_played triggers are placed, like
## to_queue. Refused (false, logged) while busy, when the unit is gone or the condition is 0.
## The simulator lets any unit do it; the UI only offers my units'.
func activate(object_id: int, index: int) -> bool:
	if busy or over:
		return false
	var u: Variant = rules.targets.from_key("obj:%d" % object_id)
	if not (u is Unit):
		return false
	if not rules.can_activate(u, index):
		if index >= 0 and index < rules.activated_of(u).size():
			game_log("LOG_ACTIVATE_NOT_NOW", "dim", {"unit": u.name,
					"ability": Rules.ability_name(rules.activated_of(u)[index].def, index)})
		return false
	var c := rules.activated_entry(u, index)
	queue.push_back(c)
	game_log("LOG_ACTIVATED", "sys", {"card": c.name})
	enter_spell_zone(c)
	state()
	if not pending_triggers.is_empty():
		busy = true
		await rules.place_triggers()
		busy = false
		state()
	return true


## For the UI's ability menu: can unit `object_id` use activated ability `index` right now?
func can_activate(object_id: int, index: int) -> bool:
	var u: Variant = rules.targets.from_key("obj:%d" % object_id)
	return u is Unit and not busy and not over and rules.can_activate(u, index)


## A card arrives on the spell zone: its HP is worked out now (CardFrames: a spell's hp
## graph; a unit card's spell HP is its unit's hp graph) and its damage ledger starts empty.
## Then spell_played fires (phase 2). Already there (has max_hp): nothing happens.
func enter_spell_zone(c: Dictionary) -> void:
	if c.has("max_hp"):
		return
	c["from"] = c.get("from", "card")
	c["caster_side"] = c.get("caster_side", "me")
	c["damage"] = []
	c["max_hp"] = floorf(rules.stat_now(c.get("hp", []), c.name, c.get("pool", ""),
			c.caster_side, bindings.get(c.card_id, {})))
	rules.emit("spell_played", c)


## The spell-zone fields come off a card that goes back to the hand.
func _leave_entry(c: Dictionary) -> Dictionary:
	for k in ["max_hp", "damage", "from", "caster_side"]:
		c.erase(k)
	return c


## Spell zone -> hand (the ✕ on a queued card).  (JS: the x callback in render.js)
## Only cards go back; a spell cast by a unit's ability has no card to take.
func queue_to_hand(card: Dictionary) -> bool:
	if busy:
		return false
	var i := _index_of(queue, card)
	if i < 0 or queue[i].get("from", "card") != "card":
		return false
	hand.push_back(_leave_entry(queue.pop_at(i)))
	state()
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
	state()
	return true


## Take a chosen card out of the deck into the hand (double-click in the deck list).
## Silent when busy.  (JS: d.ondblclick in render.js)
func take_from_deck(card: Dictionary) -> bool:
	if busy:
		return false
	var i := _index_of(deck, card)
	if i < 0:
		return false
	hand.push_back(deck.pop_at(i))
	game_log("LOG_TAKE_FROM_DECK", "good", {"card": card.name})
	state()
	return true


## Every card of the graveyard back to the hand, oldest first.
## Dead units stay: they are records, not cards.  (JS: #gyBack)
func gy_to_hand() -> void:
	if busy:
		return
	var i := 0
	while i < gy.size():
		if gy[i].get("kind") == "unit":
			i += 1
		else:
			hand.push_back(_leave_entry(gy.pop_at(i)))
	state()


## Shuffle button.  (JS: #deckShuffle)
func shuffle_deck() -> void:
	if busy:
		return
	deck.shuffle()
	game_log("LOG_DECK_SHUFFLED", "sys")
	state()


## A new card from the card designer (or a Saved / Premade row) -> hand.  (JS: #addHand)
## `card` comes from mk(), so it already has its card_id (the UI shows it as pending).
func add_to_hand(card: Dictionary) -> bool:
	if busy:
		return false
	var errors := CardFrames.errors(card, card.get("pool", ""))
	if errors:
		game_log("LOG_ILLEGAL_CARD", "hit", {"error": errors[0]})
		return false
	hand.push_back(card)
	game_log("LOG_ASSEMBLED", "sys", {"card": card.name})
	state()
	return true


## A new card from the card designer (or a Saved / Premade row) -> top of the deck.  (JS: addToDeck)
func add_to_deck(card: Dictionary) -> bool:
	if busy:
		return false
	var errors := CardFrames.errors(card, card.get("pool", ""))
	if errors:
		game_log("LOG_ILLEGAL_NAMED", "hit", {"card": card.name, "error": errors[0]})
		return false
	deck.push_back(card)  # top of the deck = last element
	game_log("LOG_PUT_ON_DECK", "sys", {"card": card.name})
	state()
	return true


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
## The translation keys of the muted lines, so tests can check "was LOG_DIES logged?"
## without depending on the English text.
var test_log_keys: Array[String] = []

## Add a log line. `message` is a translation key from locale/strings.csv, e.g.
##   game_log("LOG_DRAW", "good", {"card": c.name})   ->  "You draw Fire Bolt."
## The text's {card} is filled from args. Plain text works too (tr() returns unknown keys as is).
## Not called "log": that name is GDScript's built-in natural logarithm.
func game_log(message: String, kind: String = "", args: Dictionary = {}) -> void:
	var text := tr(message).format(args) if args else tr(message)
	if rules.aborting or rules.quiet:
		return
	if log_mute:
		test_log.append(text)
		test_log_keys.append(message)
		return
	emit_event({"type": "log", "text": text, "kind": kind})
