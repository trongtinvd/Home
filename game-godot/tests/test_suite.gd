class_name TestSuite
extends RefCounted
## Base class of the test files (phase 12; JS: tests/harness.js). A suite overrides
## register() and adds its tests there:
##
##   func register() -> void:
##       test("Magic damage hits the opponent", func():
##           await play(card([g("magicdmg"), opp(), v(3)]))
##           eq(hp("opp"), 97.0, "3 damage"))
##
## A test is a lambda (an inline func). Most tests `await play(...)`, which makes the
## lambda a coroutine; the runner awaits each one.
##
## Checks don't stop the test (GDScript has no exceptions): ok() / eq() report the first
## failure to the runner and return false, so a test can `if not ok(...): return` before
## using something that would be null.
##
## Card helpers, with the JS names they replace:
##   g(id, p)        a node with defaults            (I)
##   v(n)            Value n                         (V)
##   ty(side, kind)  Object type                     (T)
##   auto(s, k)      Auto target + Object type       (AUTO)
##   pick(s, k)      Target (manual) [+ Object type] (PICK)
##   opp()           Opponent target                 (OPP)
##   sum(...)        Summon(Zone, Name, Power, HP)   (SUM)
##   md(n, tgt)      Magic damage(Target, n)         (MD)
##   card([...])     glue nodes and node lists into one list  (JS spread: [...a, ...b])
## Target picks are keys (see Targets.key): zone_key(r, c), unit_key(r, c), "player:me",
## "player:opp", SKIP. (JS: {cell:[r,c]}, {face:'me'}, null)

const SKIP := ""

## Set by the runner before register().
var runner: TestRunner


## Override: add this suite's tests with test().
func register() -> void:
	pass


func test(test_name: String, fn: Callable) -> void:
	runner.add(test_name, fn)


# ---------- checks ----------

func ok(condition: bool, message: String) -> bool:
	if not condition:
		runner.fail(message)
	return condition


## Equal values. Numbers compare by value, so eq(hp, 97) works for 97.0 too.
func eq(actual: Variant, expected: Variant, message: String) -> bool:
	var same: bool = actual == expected
	if (actual is int or actual is float) and (expected is int or expected is float):
		same = is_equal_approx(float(actual), float(expected))
	if not same:
		var a := JSON.stringify(actual)
		var e := JSON.stringify(expected)
		runner.fail(message if a.length() + e.length() > 80 else "%s (expected %s, got %s)" % [message, e, a])
	return same


# ---------- cards ----------

func g(id: String, p: Dictionary = {}) -> Dictionary:
	return Glyphs.make(id, p)

func v(n: float) -> Dictionary:
	return Glyphs.make("value", {"mode": "num", "num": n})

func ty(side: String, kind: String) -> Array:
	return [g("objtype", {"side": side, "kind": kind})]

func auto(side: String, kind: String) -> Array:
	return [g("auto")] + ty(side, kind)

## pick() = a Target with no Object type (it may pick anything).
func pick(side := "", kind := "") -> Array:
	return [g("manual")] + (ty(side, kind) if side != "" else [])

func opp() -> Array:
	return [g("topp")]

## Summon(Zone, Name, Power, HP). The zone defaults to a random empty zone of mine.
func sum(unit_name := "X", power := 1.0, hp_ := 1.0, zone: Variant = null) -> Array:
	var z: Array = zone if zone != null else auto("mine", "empty")
	return card([g("summon"), z, g("string", {"text": unit_name}), v(power), v(hp_)])

## Magic damage(Target, Damage). The target defaults to the opponent.
func md(n: float, target: Variant = null) -> Array:
	return card([g("magicdmg"), target if target != null else opp(), v(n)])

## One flat node list from nodes and (nested) node lists: card([g("magicdmg"), opp(), v(2)]).
func card(parts: Array) -> Array:
	var out := []
	for part in parts:
		if part is Array:
			out.append_array(card(part))
		else:
			out.append(part)
	return out

func legal(glyphs: Array) -> bool:
	return CardCheck.errors(glyphs).is_empty()

## All of a card's errors in one string ("" = legal).
func errors_text(glyphs: Array) -> String:
	return " | ".join(CardCheck.errors(glyphs))

func sample(card_name: String) -> Array:
	for s in Game.samples():
		if s[0] == card_name:
			return s[1]
	return []


# ---------- playing ----------

## Resolve one card. picks answer its target prompts in order. Returns how many picks
## were left over (0 = every pick was asked for).  (JS: play)
func play(glyphs: Array, picks: Array = []) -> int:
	Game.test_picks = picks.duplicate()
	Game.queue = [Game.mk("Test card", glyphs, "", CardFrames.spell("", [], 1))]  # every spell has HP
	await Game.rules.play_all()
	var left: int = Game.test_picks.size()
	Game.test_picks = null
	return left


# ---------- reading the board ----------

## Everything on the board and both players, as text: equal before and after = nothing
## changed.  (JS: boardSig)
func board_sig() -> String:
	var s := Game.snapshot()
	return JSON.stringify([s.zones, s.players])

func hp(who: String) -> float:
	return Game.players[who].hp

func unit_at(r: int, c: int) -> Unit:
	return Game.board.zone(r, c).first_unit()

## Units sitting directly on a side's zones (not attached ones).  (JS: unitsOn)
func units_on(side: String) -> Array:
	return Game.board.units().filter(func(u): return (u.row >= 2) == (side == "mine"))

func zone_key(r: int, c: int) -> String:
	return "zone:%d:%d" % [r, c]

## The key of the first unit on a zone ("" if none).
func unit_key(r: int, c: int) -> String:
	var u := unit_at(r, c)
	return "obj:%d" % u.object_id if u else ""

## Remove everything from rows r0..r1.
func clear_rows(r0: int, r1: int) -> void:
	for r in range(r0, r1 + 1):
		for c in Game.COLS:
			for o in Game.board.zone(r, c).objects.duplicate():
				Game.board.remove(o)

## Was a log line with this translation key written (muted) during the test?
func logged(key: String) -> bool:
	return Game.test_log_keys.has(key)

## Was this exact log text written?
func logged_text(text: String) -> bool:
	return Game.test_log.has(text)

## The translated text of a key, filled in: what a log line or error message says.
func text(key: String, args: Dictionary = {}) -> String:
	var t := String(TranslationServer.translate(key))
	return t.format(args) if args else t

## Does any of the strings contain `part`?
func any_contains(strings: Array, part: String) -> bool:
	return strings.any(func(s): return part in s)
