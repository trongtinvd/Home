class_name Rules
extends RefCounted
## The rules engine: resolves the spell zone.  (JS: play.js, effects.js, expressions.js, targeting.js)
##
## It never waits for animations. It changes the game state right away and tells the UI
## what happened through Game's event stream, with "wait" markers where the UI should
## pause (see Game.emit_event and scripts/ui/event_player.gd). So a whole Play normally
## resolves within one function call, and tests run instantly.
##
## The one thing it does wait for is the player: a Target glyph asks for a pick and the
## code `await`s the answer (choose_target). Every function that may end up there is a
## coroutine (it contains `await`), and its callers `await` it too. When nothing actually
## waits, `await` returns at once.
##
## Every node returns a number (2026-12-03): abilities 1 (success or partial success) or
## 0 (true fail), logic nodes what their rule says, values their value. "True" = non-zero.
## A card has ONE top node; eval_any() runs it, whatever kind it is.
##
## Capsules run another card (looked up by name in CardPools) like a function call, with
## its own Copy-target scope. A call stack (_stack) refuses loops at run time; limits from
## settings.ini cap the depth and the number of calls per Play.

var game: Node
var targets: Targets
## True while Game.reset_board throws away a play that was waiting for a pick: every
## step after an `await` checks it and returns without changing anything.
var aborting := false
## The most recent target picked on the card that is resolving (Copy target reads it).  (JS: CTX.last)
var _last_target: Variant = null
## Names of the cards running right now: the spell zone card first, then each capsule.
var _stack: Array[String] = []
## Capsule calls made during this Play (settings: capsule_max_calls).
var _calls := 0
## True while a premade card (or a card it capsules) runs: it may only capsule premade cards.
var _premade_only := false


func _init(g: Node) -> void:
	game = g
	targets = Targets.new(g)


# ---------- play ----------

## Resolve the spell zone, last in first out.  (JS: playAll)
func play_all() -> void:
	if game.busy or game.over or game.queue.is_empty():
		return
	game.busy = true
	game.play_no += 1
	game.game_log("LOG_PLAY_HEADER", "sys", {"n": game.play_no})
	_calls = 0
	game.state()
	while not game.queue.is_empty() and not game.over:
		var card: Dictionary = game.queue.pop_back()
		game.state()
		game.emit_event({"type": "stack", "card": card, "message": "STACK_RESOLVING"})
		game.game_log("LOG_RESOLVING", "sys", {"card": card.name})
		var bad := CardCheck.errors(card.glyphs, card.name)
		if bad:
			game.game_log("LOG_FIZZLE_ILLEGAL", "hit", {"card": card.name, "error": bad[0]})
		else:
			await run_glyphs(card.glyphs, card.name, card.get("pool", ""))
			if aborting:  # the board was reset during a pick: this card goes to the graveyard
				game.gy.push_back(card)
				game.busy = false
				return
			_chip(-1)
		game.gy.push_back(card)
		game.state()
		_wait(1.0)
	game.busy = false
	if not game.over:
		game.emit_event({"type": "stack", "card": {}, "message": "STACK_EMPTY"})
	game.state()


## Run a card: its one top node. Returns what that node returned.  (JS: runGlyphs)
## pool = "premade" for a card that came from the premade pool (Game.mk(..., "premade")).
func run_glyphs(list: Array, card_name := "", pool := "") -> float:
	_last_target = null
	_stack = [card_name]
	_premade_only = pool == "premade"
	var trees := parse_card(list)
	if trees.is_empty() or game.over or aborting:
		return 0.0
	_chip(trees[0]._i)
	_wait(1.0)
	var r := await eval_any(trees[0])
	_stack = []
	return r


## Turn the flat node list into function-call trees.  (JS: parseCard)
## Each node becomes {id, p, _i (index on the card), args: [input trees, null = missing]}.
## A legal card gives exactly one tree; more trees = leftover nodes (CardCheck's error).
func parse_card(list: Array) -> Array:
	var pos := {"i": 0}  # a Dictionary so _node() can move it forward (ints are copied)
	var out := []
	while pos.i < list.size():
		out.append(_node(list, pos))
	return out


func _node(list: Array, pos: Dictionary) -> Dictionary:
	var g: Dictionary = list[pos.i]
	var n := {"id": g.id, "p": g.p, "_i": pos.i, "args": []}
	pos.i += 1
	for a in Glyphs.args_of(g):
		if pos.i < list.size() and Glyphs.fits(a[0], list[pos.i].id):
			n.args.append(_node(list, pos))
		else:
			n.args.append(null)
	return n


# ---------- abilities ----------

## Run any node and get its number: abilities and logic nodes run (execute), values are
## read (eval_expr). A missing node gives 0.
func eval_any(e: Variant) -> float:
	if e == null:
		return 0.0
	if Glyphs.runs(e.id):
		return await execute(e)
	return float(await eval_expr(e, "num", 0.0))


## Run one ability or logic node. Abilities give 1 = success, 0 = fail.  (JS: execute)
func execute(inst: Dictionary) -> float:
	match inst.id:
		"summon": return 1.0 if await summon(inst) else 0.0
		"magicdmg": return 1.0 if await magic_damage(inst) else 0.0
		"then": return await then_node(inst)
		"if": return await if_node(inst)
		"and": return await all_node(inst, true)
		"all": return await all_node(inst, true)
		"any": return await all_node(inst, false)
		"choose": return await choose_node(inst)
	return 0.0


## Run an input of a logic node. Lights its chip when it belongs to the card in the spell
## zone (not to a capsuled card, whose chips aren't shown).
func _child(e: Variant) -> float:
	if e == null:
		return 0.0
	if _stack.size() <= 1 and Glyphs.runs(e.id):
		_chip(e._i)
	return await eval_any(e)


## Summon(Zone, Name, Power, HP)
func summon(inst: Dictionary) -> int:
	var tz: Variant = _arg(inst, 0)
	if tz == null:
		game.game_log("LOG_SUMMON_NO_ZONE", "dim")
		return 0
	var t: Variant = await eval_target(tz, Glyphs.name_of("summon"))
	if aborting:
		return 0
	if t == null:
		game.game_log("LOG_SUMMON_NO_TARGET", "dim")
		return 0
	if not t is Zone:
		game.game_log("LOG_SUMMON_NOT_ZONE", "dim", {"target": targets.describe(t)})
		return 0
	if t.has_unit():
		game.game_log("LOG_SUMMON_OCCUPIED", "dim", {"name": t.first_unit().name})
		return 0
	# Name may be empty; Power and HP round down (put a Math1 "Round up" node in front to round up); no HP minimum
	var nm := str(await eval_expr(_arg(inst, 1), "str", ""))
	var power := floorf(await eval_expr(_arg(inst, 2), "num", 1))
	var hp := floorf(await eval_expr(_arg(inst, 3), "num", 1))
	if aborting:
		return 0
	if t.has_unit():  # a target pick for the name/stats could have let time pass
		game.game_log("LOG_SUMMON_FILLED", "dim")
		return 0
	var u := Unit.new(nm, power, hp)
	game.board.place(u, t.row, t.col)
	game.game_log("LOG_SUMMON_APPEARS", "good",
			{"name": _display_name(nm), "power": Glyphs.num_text(power), "hp": Glyphs.num_text(hp)})
	_flash(t)
	game.state()
	if hp <= 0:  # it enters, then dies right away
		_wait(0.5)
		kill(u)
	_wait(0.5)
	return 1  # summoned, even if it died at once


## Magic damage(Target, Damage)
func magic_damage(inst: Dictionary) -> int:
	var ta: Variant = _arg(inst, 0)
	var va: Variant = _arg(inst, 1)
	if ta == null:
		game.game_log("LOG_MD_NO_TARGET_INPUT", "dim")
		return 0
	var t: Variant = await eval_target(ta, Glyphs.name_of("magicdmg"))
	if aborting:
		return 0
	if t == null:
		game.game_log("LOG_MD_NO_TARGET", "dim")
		return 0
	var victim: Variant = t
	if t is Zone:  # a zone passes the damage to its first unit, like a web "cell"
		victim = t.first_unit()
		if victim == null:
			game.game_log("LOG_MD_EMPTY_ZONE", "dim")
			return 0
	elif t is BoardObject and not t is Unit:
		game.game_log("LOG_MD_NO_HP", "dim", {"name": t.name})
		return 0
	if va == null:
		game.game_log("LOG_MD_NO_DAMAGE_INPUT", "dim")
	var val := maxf(0.0, await eval_expr(va, "num", 0))
	if aborting:
		return 0
	damage(victim, val)
	return 1  # it got to the damage part: success, even for 0 damage


## Then(A, B): B only runs if A gave non-zero. 1 if both did.
func then_node(inst: Dictionary) -> float:
	var r1 := await _then_run(_arg(inst, 0))
	if game.over or aborting:
		return 1.0 if r1 != 0 else 0.0
	if r1 == 0:
		game.game_log("LOG_THEN_FIRST_FAILED", "dim")
		return 0.0
	var r2 := await _then_run(_arg(inst, 1))
	if aborting:
		return 0.0
	game.game_log("LOG_THEN_BOTH" if r2 != 0 else "LOG_THEN_SECOND_FAILED", "dim")
	return 1.0 if r2 != 0 else 0.0


func _then_run(e: Variant) -> float:
	if e == null:
		game.game_log("LOG_THEN_MISSING", "dim")
		return 0.0
	return await _child(e)


## If(Condition, A, B): the condition runs once, then only one branch. Returns what that
## branch returned (a missing branch gives 0; "do nothing but succeed" = Value 1 there).
func if_node(inst: Dictionary) -> float:
	var c := await _child(_arg(inst, 0))
	if game.over or aborting:
		return 0.0
	var yes := c != 0
	game.game_log("LOG_IF", "dim", {"v": _num3(c), "branch": tr("IF_BRANCH_TRUE" if yes else "IF_BRANCH_FALSE")})
	var branch: Variant = _arg(inst, 1 if yes else 2)
	if branch == null:
		game.game_log("LOG_LOGIC_MISSING", "dim", {"node": Glyphs.name_of("if")})
		return 0.0
	return await _child(branch)


## And(A, B) / All(...) (need_all = true) and Any(...) (need_all = false): every input runs,
## whatever the others gave. 1 if all of them (or at least one) gave non-zero.
func all_node(inst: Dictionary, need_all: bool) -> float:
	var good := 0
	for e in inst.args:
		if game.over or aborting:
			break
		if e == null:
			game.game_log("LOG_LOGIC_MISSING", "dim", {"node": Glyphs.name_of(inst.id)})
			continue
		var r: float = await _child(e)
		if r != 0:
			good += 1
	if aborting:
		return 0.0
	var n: int = inst.args.size()
	var all_good: bool = good == n if need_all else good > 0
	game.game_log("LOG_ALL_RESULT", "dim", {"node": Glyphs.name_of(inst.id), "good": good, "n": n,
			"result": tr("RESULT_TRUE" if all_good else "RESULT_FALSE")})
	return 1.0 if all_good else 0.0


## Choose(A, B): the player picks which one runs. Returns what it returned; skipped = 0.
func choose_node(inst: Dictionary) -> float:
	var branches := [_arg(inst, 0), _arg(inst, 1)]
	var keys: Array[String] = []
	var labels := {}
	for k in 2:
		var key := "branch:%d" % k
		keys.append(key)
		labels[key] = tr("CHOOSE_OPTION").format({"n": k + 1, "what": summary(branches[k])})
	var key := await choose_branch(tr("CHOOSE_PROMPT").format({"card": _stack.back() if _stack else ""}), keys, labels)
	if aborting:
		return 0.0
	if key == "":
		game.game_log("LOG_CHOOSE_SKIPPED", "dim")
		return 0.0
	var picked: Variant = branches[keys.find(key)]
	game.game_log("LOG_CHOOSE", "dim", {"what": labels[key]})
	if picked == null:
		game.game_log("LOG_LOGIC_MISSING", "dim", {"node": Glyphs.name_of("choose")})
		return 0.0
	return await _child(picked)


## A short text for a node and its direct inputs: "Magic damage (Opponent, Value 4)".
func summary(e: Variant) -> String:
	if e == null:
		return tr("CHOOSE_NOTHING")
	var parts := []
	for a in e.args:
		if a != null:
			parts.append(Glyphs.label(a))
	var text := Glyphs.label(e)
	return text if parts.is_empty() else tr("NODE_DETAIL").format({"node": text, "detail": ", ".join(PackedStringArray(parts))})


## Ask the player to pick one of `keys` (a Choose node), through the same "choose" event and
## Game.choose_target() as a target pick. Tests answer from Game.test_picks. "" = skipped.
func choose_branch(prompt: String, keys: Array[String], labels: Dictionary) -> String:
	if game.test_picks != null:
		while true:
			if game.test_picks.is_empty():
				return ""
			var k: String = game.test_picks.pop_front()
			if k == "" or k in keys:
				return k
			game.game_log("LOG_NOT_VALID_CHOICE", "dim")
	var request := TargetRequest.new(prompt, keys, labels)
	request.kind = "branch"
	game.choosing = request
	game.emit_event({"type": "choose", "request": request})
	var key: String = await request.chosen
	return key


# ---------- capsules ----------

## Capsule(Name): run the card with that name from the card pools and give back what its
## top node gave. Its own Copy target scope: it sees no target picked outside it, and its
## picks don't leak out. Refused (0, with a log line) when the card isn't found, is illegal,
## is already running (a loop), or a limit from settings.ini is reached.
func capsule(e: Dictionary) -> float:
	var nm := str(await eval_expr(_arg(e, 0), "str", "")).strip_edges()
	if aborting:
		return 0.0
	if nm == "":
		game.game_log("LOG_CAPSULE_NO_NAME", "dim")
		return 0.0
	var c := CardPools.find(nm, _premade_only)
	if c.is_empty():
		var why := "LOG_CAPSULE_PREMADE_ONLY" if _premade_only and not CardPools.find(nm).is_empty() else "LOG_CAPSULE_NOT_FOUND"
		game.game_log(why, "dim", {"card": nm})
		return 0.0
	if nm in _stack:
		game.game_log("LOG_CAPSULE_LOOP", "dim", {"card": nm})
		return 0.0
	var max_depth := int(Settings.number("rules", "capsule_max_depth", 32))
	if _stack.size() > max_depth:  # _stack = the spell zone card + one name per capsule level
		game.game_log("LOG_CAPSULE_TOO_DEEP", "dim", {"card": nm, "max": max_depth})
		return 0.0
	var max_calls := int(Settings.number("rules", "capsule_max_calls", 1000))
	if _calls >= max_calls:
		game.game_log("LOG_CAPSULE_TOO_MANY", "dim", {"card": nm, "max": max_calls})
		return 0.0
	var bad := CardCheck.errors(c.glyphs, c.name, c.pool)
	if bad:
		game.game_log("LOG_CAPSULE_ILLEGAL", "dim", {"card": nm, "error": bad[0]})
		return 0.0
	_calls += 1
	game.game_log("LOG_CAPSULE_RUN", "sys", {"card": nm, "depth": _stack.size()})
	var keep_target: Variant = _last_target
	var keep_premade := _premade_only
	_last_target = null
	_premade_only = _premade_only or c.pool == "premade"
	_stack.append(nm)
	var trees := parse_card(c.glyphs)
	var r := 0.0
	if not trees.is_empty():
		r = await eval_any(trees[0])
	_stack.pop_back()
	_last_target = keep_target
	_premade_only = keep_premade
	if aborting:
		return 0.0
	game.game_log("LOG_CAPSULE_RESULT", "dim", {"card": nm, "v": _num3(r)})
	return r


## Deal damage to a Unit or a Player. Rounds down, ignores shields.  (JS: damage)
func damage(t: Variant, amount: float) -> float:
	var amt := floorf(amount)
	if amt <= 0:
		return 0.0
	if t is Player:
		t.hp -= amt  # player HP can go below 0
		game.game_log("LOG_YOU_TAKE" if t.who == "me" else "LOG_OPP_TAKES", "hit", {"n": Glyphs.num_text(amt)})
	else:
		var u: Unit = t
		u.hp -= amt
		_flash(game.board.zone(u.row, u.col))
		game.game_log("LOG_TAKES_DAMAGE", "hit", {"name": u.name, "n": Glyphs.num_text(amt)})
		if u.hp <= 0:
			kill(u)
	game.state()
	check_over()
	_wait(0.5)
	return amt


## A unit dies: what was attached to it drops onto its zone (a sword stays behind).
func kill(u: Unit) -> void:
	for a in u.attachments.duplicate():  # duplicate: drop() changes the list
		game.board.drop(a)
	game.board.remove(u)
	game.game_log("LOG_DIES", "hit", {"name": _display_name(u.name)})
	game.state()


## Win / lose.  (JS: checkOver)
func check_over() -> void:
	if game.over:
		return
	if game.players.opp.hp <= 0:
		game.over = true
		game.game_log("LOG_OPP_DEFEATED", "good")
		game.emit_event({"type": "stack_message", "message": "STACK_OPP_DEFEATED"})
	if game.players.me.hp <= 0:
		game.over = true
		game.game_log("LOG_YOU_DEFEATED", "hit")
		game.emit_event({"type": "stack_message", "message": "STACK_YOU_DEFEATED"})


# ---------- targets ----------

## Evaluate a target node: a Zone, BoardObject, Player, or null.  (JS: evalTgt)
## for_name = who is asking, for the prompt ("Magic damage").
func eval_target(e: Variant, for_name: String) -> Variant:
	if e == null:
		return null
	var t: Variant = null
	match e.id:
		"tme":
			t = game.players.me
		"topp":
			t = game.players.opp
		"copyt":
			game.game_log("LOG_COPY_TARGET", "dim", {"target": targets.describe(_last_target)})
			return _last_target
		_:
			var ty: Variant = _arg(e, 0)
			var f: Dictionary = ty.p.duplicate() if ty else {"side": "any", "kind": "any"}
			t = await choose_target(for_name, f, e.id == "auto")
	if t != null:
		_last_target = t
	return t


## Pick a target that fits f: at random, from Game.test_picks, or by asking the player.  (JS: chooseTarget)
func choose_target(for_name: String, f: Dictionary, random: bool) -> Variant:
	var pool := targets.candidates(f)
	var type_text := Glyphs.type_label(f)
	if pool.is_empty():
		game.game_log("LOG_NO_VALID_TARGET", "dim", {"name": for_name, "type": type_text})
		return null
	if random:
		return pool.pick_random()
	if game.test_picks != null:  # tests answer the prompts in order ("" = skip)  (JS: TEST_PICKS)
		while true:
			if game.test_picks.is_empty():
				return null
			var k: String = game.test_picks.pop_front()
			if k == "":
				return null
			var t: Variant = targets.from_key(k)
			if targets.matches(t, f):
				return t
			game.game_log("LOG_NOT_VALID_TARGET", "dim", {"type": type_text})
	# Ask the player. The UI only lets them pick one of these keys.
	var keys: Array[String] = []
	var labels := {}
	for t in pool:
		var k := targets.key(t)
		keys.append(k)
		labels[k] = targets.describe(t)
	var prompt := tr("TARGET_PROMPT").format({"name": for_name, "type": type_text})
	var request := TargetRequest.new(prompt, keys, labels)
	game.choosing = request
	game.emit_event({"type": "choose", "request": request})
	var key: String = await request.chosen  # <- the play stops here until the player answers
	return targets.from_key(key) if key != "" else null


# ---------- values ----------

## Evaluate a value tree. want = "num" or "str".  (JS: evalExpr)
func eval_expr(e: Variant, want: String, fallback: Variant) -> Variant:
	if e == null:
		return fallback
	var v: Variant
	match e.id:
		"value":
			v = await eval_value(e)
		"string":
			var p: Dictionary = e.p
			if p.get("mode") == "text":
				v = str(p.get("text", ""))
			elif p.get("mode") == "name":
				var for_name := tr("NODE_DETAIL").format({"node": Glyphs.name_of("string"), "detail": tr("STRING_DETAIL_NAME")})
				v = targets.name_of(await eval_target(_arg(e, 0), for_name))
			else:
				v = ""
			game.game_log("LOG_STRING", "dim", {"label": Glyphs.string_label(p), "v": v})
		"groupstat":
			v = eval_group(e.p)
		"math1":
			var a: float = await eval_expr(_arg(e, 0), "num", 0)
			v = _math1(e.p.get("op"), a)
			game.game_log("LOG_MATH1", "dim", {"op": Glyphs.op1_text(e.p.get("op")), "a": _num3(a), "v": _num3(v)})
		"capsule":
			v = await capsule(e)
		"math2":
			var a: float = await eval_expr(_arg(e, 0), "num", 0)
			var b: float = await eval_expr(_arg(e, 1), "num", 0)
			v = _math(e.p.get("op"), a, b)
			game.game_log("LOG_MATH", "dim", {"a": Glyphs.num_text(a), "op": Glyphs.OPS.get(e.p.get("op"), "?"),
					"b": Glyphs.num_text(b), "v": _num3(v)})
		_:
			return fallback
	if want == "num":  # a String never turns into a number
		return float(v) if (v is float or v is int) and not is_nan(float(v)) else 0.0
	return _num3(v) if (v is float or v is int) else str(v)


func _math(op: String, a: float, b: float) -> float:
	var v := 0.0
	match op:
		"add": v = a + b
		"sub": v = a - b
		"mul": v = a * b
		"div": v = 0.0 if b == 0 else a / b
		"mod": v = 0.0 if b == 0 else fmod(a, b)
		"pow": v = pow(a, b)
		"log": v = 0.0 if (a <= 0 or b <= 0 or b == 1) else log(a) / log(b)
		"min": v = minf(a, b)
		"max": v = maxf(a, b)
		"gt": v = 1.0 if a > b else 0.0
		"lt": v = 1.0 if a < b else 0.0
		"eq": v = 1.0 if absf(a - b) <= Settings.number("rules", "equal_epsilon", 0.0001) else 0.0
		"step": v = 1.0 if b >= a else 0.0  # a = edge, like GLSL step(edge, x)
	return v if is_finite(v) else 0.0


## Math1: Not (0 -> 1, anything else -> 0), 1 − x, and the old Round node's modes.
func _math1(op: String, a: float) -> float:
	var v := 0.0
	match op:
		"not": v = 1.0 if a == 0 else 0.0
		"oneminus": v = 1.0 - a
		"down": v = floorf(a)
		"near": v = floorf(a + 0.5)  # .5 always rounds up, like JS Math.round
		"up": v = ceilf(a)
	return v if is_finite(v) else 0.0


## Value node.  (JS: evalValue)
func eval_value(e: Dictionary) -> float:
	var p: Dictionary = e.p
	var out := 0.0
	match p.get("mode"):
		"num": out = float(p.get("num", 0))
		"stat":
			var stat: String = p.get("stat", "hp")
			var t: Variant = await eval_target(_arg(e, 0),
					tr("NODE_DETAIL").format({"node": Glyphs.name_of("value"), "detail": Glyphs.stat_name(stat)}))
			out = targets.read_stat(t, stat)
		"hand": out = game.hand.size()
		"gy": out = game.gy.size()
		"mine": out = targets.creatures("mine").size()
		"enemy": out = targets.creatures("enemy").size()
	game.game_log("LOG_VALUE", "dim", {"label": Glyphs.value_label(p), "v": Glyphs.num_text(out)})
	return out


## Group stat: one stat of every creature in a group, combined.  (JS: evalGroup)
func eval_group(p: Dictionary) -> float:
	var vals: Array = targets.creatures(p.get("group", "enemy")).map(
			func(u: Unit): return u.get_stat(p.get("stat", "power")))
	var out := 0.0
	if p.get("agg") == "count":
		out = vals.size()
	elif vals:
		match p.get("agg"):
			"max": out = vals.max()
			"min": out = vals.min()
			_:
				var total: float = vals.reduce(func(acc, x): return acc + x, 0.0)
				out = total if p.get("agg") == "sum" else total / vals.size()
	var key := "LOG_GROUP_STAT" if (vals or p.get("agg") == "count") else "LOG_GROUP_STAT_EMPTY"
	game.game_log(key, "dim", {"label": Glyphs.group_label(p), "v": _num3(out)})
	return out


# ---------- helpers ----------

## Input k of a parsed node, or null if it's missing.
func _arg(inst: Dictionary, k: int) -> Variant:
	return inst.args[k] if k < inst.args.size() else null


## A number rounded to 3 decimals, as text: 0.3333 -> "0.333", 4.0 -> "4".  (JS: +v.toFixed(3))
func _num3(v: Variant) -> String:
	return Glyphs.num_text(snappedf(float(v), 0.001))


func _display_name(nm: String) -> String:
	return nm if nm != "" else tr("NAMELESS_CREATURE")


# Events for the UI (see Game.emit_event).
func _wait(steps: float) -> void:
	game.emit_event({"type": "wait", "time": steps})

func _chip(index: int) -> void:
	if _stack.size() > 1:
		return  # inside a capsule: these indices belong to another card
	game.emit_event({"type": "chip", "index": index})

func _flash(z: Zone) -> void:
	game.emit_event({"type": "flash", "zone": [z.row, z.col]})
