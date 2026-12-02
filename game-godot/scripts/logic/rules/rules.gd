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
## Every ability returns 1 (success or partial success) or 0 (true fail).

var game: Node
var targets: Targets
## True while Game.reset_board throws away a play that was waiting for a pick: every
## step after an `await` checks it and returns without changing anything.
var aborting := false
## The most recent target picked on the card that is resolving (Copy target reads it).  (JS: CTX.last)
var _last_target: Variant = null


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
	game.state()
	while not game.queue.is_empty() and not game.over:
		var card: Dictionary = game.queue.pop_back()
		game.state()
		game.emit_event({"type": "stack", "card": card, "message": "STACK_RESOLVING"})
		game.game_log("LOG_RESOLVING", "sys", {"card": card.name})
		var bad := CardCheck.errors(card.glyphs)
		if bad:
			game.game_log("LOG_FIZZLE_ILLEGAL", "hit", {"card": card.name, "error": bad[0]})
		else:
			await run_glyphs(card.glyphs)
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


## Run a card's abilities in order.  (JS: runGlyphs)
func run_glyphs(list: Array) -> void:
	_last_target = null
	for inst in parse_card(list):
		if game.over or aborting:
			break
		_chip(inst._i)
		_wait(1.0)
		if Glyphs.category(inst.id) == "effect":
			await execute(inst, true)
		else:
			game.game_log("LOG_NODE_UNUSED", "dim", {"node": Glyphs.name_of(inst.id)})


## Turn the flat node list into function-call trees.  (JS: parseCard)
## Each node becomes {id, p, _i (index on the card), args: [input trees, null = missing]}.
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

## Run one ability: 1 = success, 0 = fail.  (JS: execute)
func execute(inst: Dictionary, top: bool) -> int:
	var r := 0
	match inst.id:
		"summon": r = await summon(inst)
		"magicdmg": r = await magic_damage(inst)
		"then": r = await then_node(inst, top)
	return 1 if r else 0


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
	# Name may be empty; Power and HP round down (put a Round node in front to round up); no HP minimum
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


## Then(A, B)
func then_node(inst: Dictionary, top: bool) -> int:
	var r1 := await _then_run(_arg(inst, 0), top)
	if game.over or aborting:
		return r1
	if not r1:
		game.game_log("LOG_THEN_FIRST_FAILED", "dim")
		return 0
	var r2 := await _then_run(_arg(inst, 1), top)
	if aborting:
		return 0
	game.game_log("LOG_THEN_BOTH" if r2 else "LOG_THEN_SECOND_FAILED", "dim")
	return 1 if r2 else 0


func _then_run(e: Variant, top: bool) -> int:
	if e == null:
		game.game_log("LOG_THEN_MISSING", "dim")
		return 0
	if top:
		_chip(e._i)
	return await execute(e, top)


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
		"round":
			var a: float = await eval_expr(_arg(e, 0), "num", 0)
			match e.p.get("mode"):
				"down": v = floorf(a)
				"near": v = floorf(a + 0.5)  # .5 always rounds up, like JS Math.round
				_: v = ceilf(a)
			game.game_log("LOG_ROUND", "dim", {"mode": Glyphs.round_text(e.p.get("mode")),
					"a": _num3(a), "v": Glyphs.num_text(v)})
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
	game.emit_event({"type": "chip", "index": index})

func _flash(z: Zone) -> void:
	game.emit_event({"type": "flash", "zone": [z.row, z.col]})
