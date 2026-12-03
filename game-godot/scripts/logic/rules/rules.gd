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
##
## Card frames (2026-12-03, see CardFrames):
##   - Every spell has HP while it waits on the spell zone (Game.to_queue works it out).
##     A spell that resolves later (lower in the zone) can be hit by Magic damage aimed at
##     it ("spell:<card_id>"); at 0 HP it is COUNTERED: taken off the zone without
##     resolving (a card goes to the graveyard, an ability's spell just disappears).
##   - A unit card is a spell that summons its unit, on the zone picked when it was played
##     (a free zone of my front row). Summon unit(card name, zone) does the same from a node.
##   - Damage on units and spells goes into a ledger, one entry per hit, with its source
##     (the spell-zone entry that was resolving). No healing: Remove damage takes entries
##     off, Gain life gives players HP.
##   - Dead units go to the graveyard too (as a record, not a card).
##
## Triggers (phase 2, 2026-12-04):
##   - emit(event, subject) at summoned, damaged, died, spell_played (a spell enters the spell
##     zone), spell_resolved and countered. Every event goes into Game.history.
##   - Each unit on the board (and a unit that just died, for its own "died") whose trigger
##     has that `when`, whose `scope` (self / ally / enemy / any, seen from the unit) fits the
##     subject and whose condition is non-zero CASTS A SPELL: an entry {from: "ability"} with
##     the trigger's HP and effect, caster = the unit. It waits in Game.pending_triggers.
##   - place_triggers() puts them on the spell zone as soon as possible: right after the
##     spell that is resolving has finished (MTG style), or at once outside a play. Several
##     at once: the player whose turn it is NOT goes first; the player sorts their own (a
##     "sort" request, the UI's sorting zone), the opponent's bot keeps the order they fired in.
##   - In such a spell, This unit and Event subject are bound (Game.bindings). Its targets
##     are picked when it resolves, like any spell's. Resolved or countered, it disappears.
##   - "mine" / "enemy" / You / Opponent are seen from the caster (Targets.perspective). The
##     opponent's choices (targets, Choose, zones) are made by a simple bot: random targets,
##     the first branch of a Choose.
##   - No limit on chains: a trigger that keeps firing itself goes on forever. Avoiding such
##     cards is the card maker's job (user, 2026-12-04).
##
## Activated abilities (phase 3, 2026-12-04): see activated_of / can_activate /
## activated_entry below, and Game.activate.
##
## Passive abilities (phase 4, 2026-12-04): see checkpoint() below. A passive casts nothing;
## while its condition holds, its Stat mod nodes add to units' Power / max HP.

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
## The spell-zone entry (card) that is resolving: the source written into damage ledgers.
var _source: Dictionary = {}
## True while an HP / Power / condition graph is evaluated (eval_stat_graph): nothing asks the
## player (Target picks at random, Choose gives 0) and no log lines are written.
var _no_prompts := false
## Set by eval_stat_graph: Game.game_log stays silent meanwhile.
var quiet := false
## What This unit / Event subject mean right now: {unit, subject} of the triggered spell that
## is resolving (or whose condition is being checked). {} = not in a triggered spell.
var _bound: Dictionary = {}
## True while a passive's effect runs (checkpoint): Stat mod works, one-shot effects don't.
var _passive := false
## True while checkpoint() runs: a unit it kills doesn't start another one.
var _in_checkpoint := false


func _init(g: Node) -> void:
	game = g
	targets = Targets.new(g)


# ---------- play ----------

## Resolve the spell zone, last in first out.  (JS: playAll)
## After each spell, the triggers it set off go onto the spell zone (place_triggers) before
## the next one resolves.
func play_all() -> void:
	if game.busy or game.over or game.queue.is_empty():
		return
	game.busy = true
	game.play_no += 1
	game.game_log("LOG_PLAY_HEADER", "sys", {"n": game.play_no})
	_calls = 0
	for c in game.queue.duplicate():  # cards put there without Game.to_queue (tests) get their HP now
		game.enter_spell_zone(c)
	game.state()
	await place_triggers()
	while not game.queue.is_empty() and not game.over and not aborting:
		var card: Dictionary = game.queue.pop_back()
		_source = card
		_bound = game.bindings.get(card.card_id, {})
		targets.perspective = card.get("caster_side", "me")
		game.state()
		game.emit_event({"type": "stack", "card": card, "message": "STACK_RESOLVING"})
		game.game_log("LOG_RESOLVING", "sys", {"card": card.name})
		var bad := CardFrames.errors(card)
		var resolved := false
		if bad:
			game.game_log("LOG_FIZZLE_ILLEGAL", "hit", {"card": card.name, "error": bad[0]})
		elif CardFrames.is_unit(card):
			await resolve_unit_card(card)
			resolved = true
		else:
			await run_glyphs(card.glyphs, card.name, card.get("pool", ""))
			_chip(-1)
			resolved = true
		if aborting:  # the board was reset during a pick: stop here
			break
		if resolved:
			emit("spell_resolved", card)
		_source = {}
		_bound = {}
		targets.perspective = "me"
		game.bindings.erase(card.card_id)
		_leave_spell_zone(card)
		checkpoint()
		game.state()
		_wait(1.0)
		await place_triggers()
	_source = {}
	_bound = {}
	targets.perspective = "me"
	game.busy = false
	if aborting:
		return
	if not game.over:
		game.emit_event({"type": "stack", "card": {}, "message": "STACK_EMPTY"})
	game.state()


## A spell leaves the spell zone (resolved or countered): a card goes to the graveyard, a
## spell cast by a unit's ability (from = "ability", phase 2) just disappears.
func _leave_spell_zone(card: Dictionary) -> void:
	if card.get("from", "card") == "card":
		game.gy.push_back(card)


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


## Work out an HP / Power / condition graph (CardFrames "value" graphs) to a number. Nothing
## asks the player, nothing is logged, and the play in progress (if any) is left as it was.
## A coroutine like everything here, but it never waits: stat_now() gives the number to
## callers that are not coroutines.
## side: whose point of view (Targets.perspective; "" = as it is now). bound: This unit /
## Event subject for a trigger's condition (null = as it is now).
func eval_stat_graph(list: Array, card_name := "", pool := "", side := "", bound: Variant = null) -> float:
	if list.is_empty():
		return 0.0
	var keep := [_last_target, _stack, _premade_only, _no_prompts, quiet, targets.perspective, _bound]
	if side != "":
		targets.perspective = side
	if bound != null:
		_bound = bound
	_last_target = null
	_stack = [card_name, card_name]  # 2 levels: no chips light up for these nodes
	_premade_only = pool == "premade"
	_no_prompts = true
	quiet = true
	var trees := parse_card(list)
	var r := 0.0
	if not trees.is_empty():
		r = await eval_any(trees[0])
	_last_target = keep[0]
	_stack = keep[1]
	_premade_only = keep[2]
	_no_prompts = keep[3]
	quiet = keep[4]
	targets.perspective = keep[5]
	_bound = keep[6]
	return r


## eval_stat_graph for callers that are not coroutines (Game.to_queue, make_unit). Called by
## name, because GDScript insists on `await` for a direct call; it never waits, so the number
## is there at once.
func stat_now(list: Array, card_name := "", pool := "", side := "", bound: Variant = null) -> float:
	var r: Variant = call("eval_stat_graph", list, card_name, pool, side, bound)
	return float(r) if (r is float or r is int) else 0.0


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
	if _passive and Glyphs.category(inst.id) == "effect":
		return 0.0  # passives change stats only (CardCheck makes this an error)
	match inst.id:
		"statmod": return await stat_mod(inst)
		"summon": return 1.0 if await summon(inst) else 0.0
		"summonunit": return 1.0 if await summon_unit(inst) else 0.0
		"magicdmg": return 1.0 if await magic_damage(inst) else 0.0
		"removedmg": return 1.0 if await remove_damage_node(inst) else 0.0
		"gainlife": return 1.0 if await gain_life(inst) else 0.0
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


## Summon(Zone, Name, Power, HP). Like every summon (2026-12-04), only a free zone of the
## caster's front row will do.
func summon(inst: Dictionary) -> int:
	var tz: Variant = _arg(inst, 0)
	if tz == null:
		game.game_log("LOG_SUMMON_NO_ZONE", "dim")
		return 0
	var limit := front_row_free(_caster_side())
	var t: Variant = await eval_target(tz, Glyphs.name_of("summon"), limit)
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
	if not limit.call(t):
		game.game_log("LOG_SUMMON_BASIC_NOT_FRONT", "dim", {"target": targets.describe(t)})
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
	u.controller = _caster_side()
	game.board.place(u, t.row, t.col)
	game.game_log("LOG_SUMMON_APPEARS", "good",
			{"name": _display_name(nm), "power": Glyphs.num_text(power), "hp": Glyphs.num_text(hp)})
	_flash(t)
	game.state()
	emit("summoned", u)
	checkpoint()  # passives count it; at 0 HP (or less, after passives) it dies right away
	_wait(0.5)
	return 1  # summoned, even if it died at once


# ---------- units from unit cards (2026-12-03) ----------

## A unit card resolves: the player picks a free zone of the caster's front row now (like any
## target, 2026-12-04) and its unit appears there. No free zone, or skipped: it fails (0).
func resolve_unit_card(card: Dictionary) -> int:
	var free := front_row_free(_caster_side())
	var z: Variant = await choose_target(card.name, {"side": "any", "kind": "zone"}, false, free)
	if aborting:
		return 0
	if z == null or not free.call(z):
		game.game_log("LOG_SUMMON_NO_ZONE_FREE", "dim", {"card": card.name})
		return 0
	make_unit(card, z, card.card_id)
	return 1


## Summon unit(Zone, Card name): summon the unit of a unit card, looked up by name like a
## Capsule. The zone (picked first, 2026-12-04) must be a free zone of the caster's front row.
func summon_unit(inst: Dictionary) -> int:
	var tz: Variant = _arg(inst, 0)
	if tz == null:
		game.game_log("LOG_SUMMON_NO_ZONE", "dim")
		return 0
	var limit := front_row_free(_caster_side())
	var t: Variant = await eval_target(tz, Glyphs.name_of("summonunit"), limit)
	if aborting:
		return 0
	var nm := str(await eval_expr(_arg(inst, 1), "str", "")).strip_edges()
	if aborting:
		return 0
	if t == null or not limit.call(t):
		game.game_log("LOG_SUMMON_NO_ZONE_FREE" if t == null else "LOG_SUMMON_NOT_FRONT", "dim",
				{"card": nm, "target": targets.describe(t)})
		return 0
	var c := CardPools.find(nm, _premade_only) if nm != "" else {}
	if c.is_empty():
		var why := "LOG_CAPSULE_PREMADE_ONLY" if _premade_only and not CardPools.find(nm).is_empty() else "LOG_SUMMON_UNIT_NOT_FOUND"
		game.game_log(why, "dim", {"card": nm})
		return 0
	if not CardFrames.is_unit(c):
		game.game_log("LOG_SUMMON_NOT_UNIT", "dim", {"card": nm})
		return 0
	var bad := CardFrames.errors(c)
	if bad:
		game.game_log("LOG_CAPSULE_ILLEGAL", "dim", {"card": nm, "error": bad[0]})
		return 0
	make_unit(c, t, int(_source.get("card_id", -1)))
	return 1


## Make the unit of unit card `c` on zone z, for the caster, and say so (summoned fires).
func make_unit(c: Dictionary, z: Zone, source_id: int) -> Unit:
	var u := build_unit(c, _caster_side())
	u.source_entry = source_id
	game.board.place(u, z.row, z.col)
	game.game_log("LOG_SUMMON_APPEARS", "good",
			{"name": u.name, "power": Glyphs.num_text(u.power), "hp": Glyphs.num_text(u.max_hp)})
	_flash(z)
	game.state()
	emit("summoned", u)
	checkpoint()  # passives count it; at 0 HP (or less, after passives) it dies right away
	_wait(0.5)
	return u


## A new unit from unit card `c`, controlled by `side`, not placed yet. Its name gets "#n"
## from the second unit made from that card this game (dead ones count too): Cultist,
## Cultist #2, Cultist #3... Its graphs are worked out from `side`'s point of view.
func build_unit(c: Dictionary, side: String) -> Unit:
	var pool: String = c.get("pool", "")
	var power := floorf(stat_now(c.get("power", []), c.name, pool, side))
	var hp := floorf(stat_now(c.get("hp", []), c.name, pool, side))
	var n: int = game.unit_counts.get(c.name, 0) + 1
	game.unit_counts[c.name] = n
	var u := Unit.new(c.name if n == 1 else tr("UNIT_NUMBERED").format({"name": c.name, "n": n}), power, hp)
	u.card_name = c.name
	u.pool = pool
	u.types = c.get("types", []).duplicate()
	for kind in ["triggers", "activate", "passive"]:
		for a in c.get(kind, []):
			u.abilities.append({"kind": {"triggers": "trigger", "activate": "activate"}.get(kind, "passive"),
				"def": a.duplicate(true), "source": "base", "uses": 0})
	u.controller = side
	return u


## "me" or "opp": who cast the spell that is resolving (a unit's trigger casts for its
## controller; the opponent has no cards yet).
func _caster_side() -> String:
	return _source.get("caster_side", "me")


## A filter for zones: free (no unit) and on `side`'s front row.
func front_row_free(side: String) -> Callable:
	var row := 2 if side == "me" else 1
	return func(t: Variant) -> bool: return t is Zone and t.row == row and not t.has_unit()


## Remove damage(Target, Amount): take damage off a unit's or a spell's ledger, newest first.
## There is no healing: players gain life instead (Gain life).
func remove_damage_node(inst: Dictionary) -> int:
	var ta: Variant = _arg(inst, 0)
	if ta == null:
		game.game_log("LOG_MD_NO_TARGET_INPUT", "dim")
		return 0
	var t: Variant = await eval_target(ta, Glyphs.name_of("removedmg"))
	if aborting or _gone(t):
		return 0
	if t is Zone:
		t = t.first_unit()
		if t == null:
			game.game_log("LOG_MD_EMPTY_ZONE", "dim")
			return 0
	if t == null:
		game.game_log("LOG_MD_NO_TARGET", "dim")
		return 0
	if t is Player:
		game.game_log("LOG_RD_PLAYER", "dim")
		return 0
	if t is BoardObject and not t is Unit:
		game.game_log("LOG_MD_NO_HP", "dim", {"name": t.name})
		return 0
	var amt := floorf(maxf(0.0, await eval_expr(_arg(inst, 1), "num", 0)))
	if aborting:
		return 0
	var removed: float = t.remove_damage(amt) if t is Unit else Ledger.remove(t.damage, amt)
	game.game_log("LOG_DAMAGE_REMOVED", "good", {"name": targets.describe(t), "n": Glyphs.num_text(removed)})
	game.state()
	_wait(0.5)
	return 1


## Gain life(Player, Amount): a player gets HP (no maximum).
func gain_life(inst: Dictionary) -> int:
	var ta: Variant = _arg(inst, 0)
	if ta == null:
		game.game_log("LOG_MD_NO_TARGET_INPUT", "dim")
		return 0
	var t: Variant = await eval_target(ta, Glyphs.name_of("gainlife"))
	if aborting:
		return 0
	if not t is Player:
		game.game_log("LOG_GL_NOT_PLAYER", "dim", {"target": targets.describe(t)})
		return 0
	var amt := floorf(maxf(0.0, await eval_expr(_arg(inst, 1), "num", 0)))
	if aborting:
		return 0
	t.hp += amt
	game.game_log("LOG_YOU_GAIN" if t.who == "me" else "LOG_OPP_GAINS", "good", {"n": Glyphs.num_text(amt)})
	game.state()
	_wait(0.5)
	return 1


## Magic damage(Target, Damage)
func magic_damage(inst: Dictionary) -> int:
	var ta: Variant = _arg(inst, 0)
	var va: Variant = _arg(inst, 1)
	if ta == null:
		game.game_log("LOG_MD_NO_TARGET_INPUT", "dim")
		return 0
	var t: Variant = await eval_target(ta, Glyphs.name_of("magicdmg"))
	if aborting or _gone(t):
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
	if _no_prompts:
		return ""
	if _bot():
		return keys[0]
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
	if CardFrames.is_unit(c):
		game.game_log("LOG_CAPSULE_UNIT", "dim", {"card": nm})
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


## Deal damage to a Unit, a Player or a spell on the spell zone. Rounds down, ignores
## shields.  (JS: damage) Units and spells write it in their ledger, with its source.
func damage(t: Variant, amount: float) -> float:
	var amt := floorf(amount)
	if amt <= 0:
		return 0.0
	if t is Player:
		t.hp -= amt  # player HP can go below 0
		game.game_log("LOG_YOU_TAKE" if t.who == "me" else "LOG_OPP_TAKES", "hit", {"n": Glyphs.num_text(amt)})
		emit("damaged", t)
	elif Targets.is_spell(t):
		var entry := source_info()
		entry["amount"] = amt
		t.damage.append(entry)
		game.game_log("LOG_SPELL_TAKES_DAMAGE", "hit", {"card": t.name, "n": Glyphs.num_text(amt)})
		emit("damaged", t)
		if Targets.spell_stat(t, "hp") <= 0:
			counter(t)
	else:
		var u: Unit = t
		u.take_damage(amt, source_info())
		_flash(game.board.zone(u.row, u.col))
		game.game_log("LOG_TAKES_DAMAGE", "hit", {"name": u.name, "n": Glyphs.num_text(amt)})
		emit("damaged", u)
		if u.hp <= 0:
			kill(u)
	game.state()
	check_over()
	_wait(0.5)
	return amt


## Where damage comes from right now: the spell-zone entry that is resolving, and the
## capsules on the way ({} outside a play).
func source_info() -> Dictionary:
	if _source.is_empty():
		return {}
	return {"card_id": _source.card_id, "card_name": _source.name, "via": _stack.slice(1),
		"entry_id": _source.card_id, "play_no": game.play_no}


## A spell on the spell zone dropped to 0 HP: it leaves without resolving.
func counter(card: Dictionary) -> void:
	for i in game.queue.size():
		if game.queue[i].card_id == card.card_id:
			game.queue.remove_at(i)
			break
	game.game_log("LOG_SPELL_COUNTERED", "hit", {"card": card.name})
	emit("countered", card)
	game.bindings.erase(card.card_id)
	_leave_spell_zone(card)
	game.state()


## A unit dies: what was attached to it drops onto its zone (a sword stays behind), and it
## goes to the graveyard as a record {card_id, kind: "unit", name, card_name, object_id,
## damage, glyphs: []} (not a card: it can't go back to the hand).
func kill(u: Unit) -> void:
	for a in u.attachments.duplicate():  # duplicate: drop() changes the list
		game.board.drop(a)
	game.board.remove(u)
	game.gy.push_back({"card_id": game.next_card_id(), "kind": "unit", "name": u.name, "card_name": u.card_name,
		"object_id": u.object_id, "damage": u.damage.duplicate(true), "glyphs": []})
	game.game_log("LOG_DIES", "hit", {"name": _display_name(u.name)})
	game.state()
	emit("died", u, [u])  # it isn't on the board any more, but its own "died" still fires
	checkpoint()  # its passives stop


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
## limit (optional): only targets it says yes to may be picked (Summon unit: free zones of the
## front row). Fixed targets (You, Opponent, Copy target) are returned as they are: check them.
func eval_target(e: Variant, for_name: String, limit := Callable()) -> Variant:
	if e == null:
		return null
	var t: Variant = null
	match e.id:
		"tme":  # You / Opponent: seen from the caster
			t = game.players[targets.perspective]
		"topp":
			t = game.players[Targets.other(targets.perspective)]
		"thisunit", "subject":  # bound in a spell cast by a unit's trigger (phase 2) or activated ability (phase 3)
			t = _bound.get("unit" if e.id == "thisunit" else "subject")
			if t == null:
				game.game_log("LOG_NOT_BOUND", "dim", {"node": Glyphs.name_of(e.id)})
		"copyt":
			game.game_log("LOG_COPY_TARGET", "dim", {"target": targets.describe(_last_target)})
			return _last_target
		"allunits":  # a group: only Stat mod reads it (all_units)
			game.game_log("LOG_GROUP_ONLY_STATMOD", "dim")
			return null
		_:
			var ty: Variant = _arg(e, 0)
			var f: Dictionary = ty.p.duplicate() if ty else {"side": "any", "kind": "any"}
			t = await choose_target(for_name, f, e.id == "auto", limit)
	if t != null:
		_last_target = t
	return t


## Pick a target that fits f: at random, from Game.test_picks, or by asking the player.  (JS: chooseTarget)
func choose_target(for_name: String, f: Dictionary, random: bool, limit := Callable()) -> Variant:
	var pool := targets.candidates(f)
	if limit.is_valid():
		pool = pool.filter(limit)
	var type_text := Glyphs.type_label(f)
	if pool.is_empty():
		game.game_log("LOG_NO_VALID_TARGET", "dim", {"name": for_name, "type": type_text})
		return null
	if random or _no_prompts or _bot():  # HP / Power graphs never ask: a Target picks at random there
		return pool.pick_random()
	if game.test_picks != null:  # tests answer the prompts in order ("" = skip)  (JS: TEST_PICKS)
		while true:
			if game.test_picks.is_empty():
				return null
			var k: String = game.test_picks.pop_front()
			if k == "":
				return null
			var t: Variant = targets.from_key(k)
			if targets.matches(t, f) and (not limit.is_valid() or limit.call(t)):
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
		"istype":
			var for_name := Glyphs.name_of("istype")
			var t: Variant = await eval_target(_arg(e, 0), for_name)
			var sp := str(await eval_expr(_arg(e, 1), "str", ""))
			if t is Zone:
				t = t.first_unit()
			v = 1.0 if t is Unit and Species.any_is_a(t.types, sp) else 0.0
			game.game_log("LOG_ISTYPE", "dim", {"target": targets.describe(t), "species": sp, "v": _num3(v)})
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


# ---------- triggers (phase 2, 2026-12-04) ----------

## Something happened. It goes into Game.history, and every unit with a matching trigger
## casts its spell (into Game.pending_triggers; place_triggers puts them on the spell zone).
## extra: units that listen though they are not on the board (a unit that just died).
## Value graphs (HP, conditions) never set anything off: nothing happens while `quiet`.
func emit(event: String, subject: Variant, extra: Array = []) -> void:
	if quiet or aborting:
		return
	game.history.append({"event_id": game.history.size() + 1, "event": event, "subject": targets.describe(subject),
		"subject_key": targets.key(subject), "source": source_info(), "play_no": game.play_no})
	var listeners: Array = game.board.all_objects().filter(func(o): return o is Unit)
	for u in extra:
		if not listeners.has(u):
			listeners.append(u)
	for u: Unit in listeners:
		for a in u.abilities:
			if a.kind != "trigger" or a.def.get("when") != event:
				continue
			if not _in_scope(u, a.def.get("scope", "self"), subject):
				continue
			var bound := {"unit": u, "subject": subject}
			var cond: Array = a.def.get("condition", [])
			if not cond.is_empty() and stat_now(cond, u.card_name, u.pool, u.side(), bound) == 0.0:
				continue
			game.pending_triggers.append(_trigger_entry(u, a.def, bound, event))
			game.game_log("LOG_TRIGGER_FIRES", "sys", {"unit": u.name, "when": CardFrames.when_text(event)})


## Does the event's subject fit a trigger's scope, seen from unit u?
##   self   u itself, or a spell u cast
##   ally   anything else on u's side (units, spells, its player)
##   enemy  anything on the other side
##   any    everything
func _in_scope(u: Unit, scope: String, subject: Variant) -> bool:
	var is_self: bool = (subject is Unit and subject == u) \
			or (Targets.is_spell(subject) and int(subject.get("caster_object", -1)) == u.object_id)
	var side := targets.side_of(subject)
	match scope:
		"self": return is_self
		"ally": return not is_self and side == u.side()
		"enemy": return side != "" and side != u.side()
		"any": return true
	return false


## The spell a trigger casts: a spell-zone entry like a card's, from "ability", with the
## trigger's HP and effect. This unit / Event subject go into Game.bindings.
func _trigger_entry(u: Unit, def: Dictionary, bound: Dictionary, event: String) -> Dictionary:
	var c := {"card_id": game.next_card_id(), "name": tr("TRIGGER_ENTRY").format({"unit": u.name}),
		"glyphs": Glyphs.clone(def.get("effect", [])), "frame": CardFrames.SPELL, "hp": Glyphs.clone(def.get("hp", [])),
		"from": "ability", "caster_side": u.side(), "caster_object": u.object_id, "when": event, "skippable": false}
	if u.pool != "":
		c["pool"] = u.pool
	game.bindings[c.card_id] = bound
	return c


## Put the waiting triggered spells on the spell zone, below what is there (they resolve
## first). The player whose turn it is NOT goes first. My own are sorted by me when there
## are two or more (or one I may skip); the bot keeps the opponent's in the order they fired.
## Spells entering set off spell_played, so this repeats until nothing is waiting.
func place_triggers() -> void:
	while not game.pending_triggers.is_empty() and not aborting and not game.over:
		var batch: Array = game.pending_triggers
		game.pending_triggers = []
		for side in [Targets.other(game.turn_player), game.turn_player]:
			var mine: Array = batch.filter(func(c): return c.caster_side == side)
			if mine.is_empty():
				continue
			var order := mine
			if side == "me" and (mine.size() > 1 or mine.any(func(c): return c.get("skippable", false))):
				order = await sort_entries(mine)
				if aborting:
					return
			for c in order:
				game.queue.push_back(c)
				game.game_log("LOG_TRIGGER_ENTERS", "sys", {"card": c.name})
				game.enter_spell_zone(c)
			game.state()
			_wait(0.5)


## The player puts triggered spells in order (top = onto the spell zone first, so it resolves
## later). Tests answer from Game.test_sorts. Returns the entries in order, without the ones
## skipped (only skippable ones can be).
func sort_entries(entries: Array) -> Array:
	if game.test_picks != null:
		if game.test_sorts.is_empty():
			return entries
		var ids: Variant = game.test_sorts.pop_front()  # card_ids, or a Callable(entries) -> card_ids
		return _apply_order(entries, ids.call(entries) if ids is Callable else ids, [])
	var no_keys: Array[String] = []
	var request := TargetRequest.new(tr("SORT_PROMPT"), no_keys, {})
	request.kind = "sort"
	request.entries = entries.map(func(c): return c.duplicate(true))
	game.choosing = request
	game.emit_event({"type": "choose", "request": request})
	var answer: String = await request.chosen
	if aborting or answer == "":
		return entries
	return _apply_order(entries, request.order, request.trashed)


func _apply_order(entries: Array, ids: Array, trashed: Array) -> Array:
	var out := []
	for id in ids:
		for c in entries:
			if c.card_id == int(id) and not out.has(c):
				out.append(c)
	for c in entries:
		if out.has(c):
			continue
		if c.get("skippable", false) and trashed.any(func(id): return int(id) == c.card_id):
			game.game_log("LOG_TRIGGER_SKIPPED", "dim", {"card": c.name})
			game.bindings.erase(c.card_id)
		else:
			out.append(c)  # a trigger can't be skipped: it goes last
	return out


# ---------- activated abilities (phase 3, 2026-12-04) ----------
# The player clicks their unit, picks one of its activated abilities from the menu beside it,
# and the spell it casts goes STRAIGHT onto the spell zone (below the waiting ones, so it
# resolves first), like a card dropped there: no sorting zone. Any time the game isn't busy,
# even while spells wait. No limit on uses (no turns or costs yet). The bot doesn't activate.

## Unit u's activated ability instances, in card order.
func activated_of(u: Unit) -> Array:
	return u.abilities.filter(func(a): return a.kind == "activate")


## Can u use activated ability number `index` now? Its condition (empty = always), worked out
## silently from u's side, with This unit = u.
func can_activate(u: Unit, index: int) -> bool:
	var list := activated_of(u)
	if index < 0 or index >= list.size():
		return false
	var cond: Array = list[index].def.get("condition", [])
	return cond.is_empty() or stat_now(cond, u.card_name, u.pool, u.side(), {"unit": u}) != 0.0


## The spell an activated ability casts: like a trigger's (from "ability", gone when it
## resolves or is countered), named "{unit}: {ability}". This unit is bound; Event subject isn't.
func activated_entry(u: Unit, index: int) -> Dictionary:
	var inst: Dictionary = activated_of(u)[index]
	var def: Dictionary = inst.def
	inst["uses"] = int(inst.get("uses", 0)) + 1
	var c := {"card_id": game.next_card_id(),
		"name": tr("ACTIVATED_ENTRY").format({"unit": u.name, "ability": ability_name(def, index)}),
		"glyphs": Glyphs.clone(def.get("effect", [])), "frame": CardFrames.SPELL, "hp": Glyphs.clone(def.get("hp", [])),
		"from": "ability", "caster_side": u.side(), "caster_object": u.object_id, "activated": true}
	if u.pool != "":
		c["pool"] = u.pool
	game.bindings[c.card_id] = {"unit": u}
	return c


## An activated ability's name, or "Ability n" when it has none.
static func ability_name(def: Dictionary, index: int) -> String:
	var nm: String = def.get("name", "")
	return nm if nm.strip_edges() != "" else TranslationServer.translate("ABILITY_UNNAMED").format({"n": index + 1})


# ---------- passive abilities (phase 4, 2026-12-04) ----------
# A passive = {condition, effect}. It casts no spell. At every CHECKPOINT (after a spell
# leaves the spell zone, a summon, a death, a board reset and each player action) the whole
# board is worked out again from scratch:
#   1. every unit's bonuses go back to 0;
#   2. units in a fixed order, oldest first (object_id), each passive in card order: if its
#      condition (empty = always) is non-zero, its effect runs and each Stat mod adds its
#      amount to its targets' bonus. Later passives SEE earlier ones' bonuses (user,
#      2026-12-04), so the order matters; one pass, so no passive can loop;
#   3. units at 0 HP or less (max HP went down) die; their passives stop, so it starts over.
# Conditions and effects are worked out silently (no prompts, no log lines, no triggers);
# afterwards one log line per unit whose Power / max HP changed.

## Work out every passive on the board again (see above). Safe to call any time.
func checkpoint() -> void:
	if _in_checkpoint or aborting:
		return
	_in_checkpoint = true
	var changed := false
	while true:
		var units: Array = game.board.all_objects().filter(func(o): return o is Unit)
		units.sort_custom(func(a, b): return a.object_id < b.object_id)
		var before := {}
		for u: Unit in units:
			before[u] = [u.power, u.max_hp, u.bonus.duplicate()]
			u.bonus = {"power": 0.0, "maxhp": 0.0}  # direct: no `changed` signal yet
		for u: Unit in units:
			for a in u.abilities:
				if a.kind == "passive":
					_run_passive(u, a.def)
		for u: Unit in units:
			if u.bonus != before[u][2]:
				u.changed.emit()
			if u.power != before[u][0] or u.max_hp != before[u][1]:
				changed = true
				game.game_log("LOG_PASSIVE_STATS", "sys", {"name": u.name, "power": Glyphs.num_text(u.power),
						"hp": Glyphs.num_text(u.hp), "max": Glyphs.num_text(u.max_hp)})
		var dead: Array = units.filter(func(u): return u.hp <= 0)
		if dead.is_empty() or aborting:
			break
		for u in dead:
			kill(u)  # inside a checkpoint: no new one; the loop goes round again
		changed = true
	_in_checkpoint = false
	if changed:
		game.state()


## One passive of unit u: its condition, then (if non-zero) its effect, both silently, from
## u's side, with This unit = u.
func _run_passive(u: Unit, def: Dictionary) -> void:
	var bound := {"unit": u}
	var cond: Array = def.get("condition", [])
	if not cond.is_empty() and stat_now(cond, u.card_name, u.pool, u.side(), bound) == 0.0:
		return
	var eff: Array = def.get("effect", [])
	if eff.is_empty():
		return
	var keep := _passive
	_passive = true
	stat_now(eff, u.card_name, u.pool, u.side(), bound)
	_passive = keep


## Stat mod(Target, Amount): while the passive holds, its target(s) get Amount (rounded
## down; may be negative) more of the chosen stat (Power or max HP). The target may be All
## units (a group), This unit, a zone (its first unit)... Gives 1 if at least one unit got
## it. Outside a passive it does nothing (0).
func stat_mod(inst: Dictionary) -> float:
	if not _passive:
		game.game_log("LOG_STATMOD_NOT_PASSIVE", "dim")
		return 0.0
	var stat: String = inst.p.get("stat", "power")
	if not stat in ["power", "maxhp"]:
		return 0.0
	var ta: Variant = _arg(inst, 0)
	if ta == null:
		return 0.0
	var units: Array = []
	if ta.id == "allunits":
		units = all_units(ta.p)
	else:
		var t: Variant = await eval_target(ta, Glyphs.name_of("statmod"))
		if t is Zone:
			t = t.first_unit()
		if t is Unit and game.board.all_objects().has(t):
			units = [t]
	if units.is_empty():
		return 0.0
	var amt := floorf(await eval_expr(_arg(inst, 1), "num", 0))
	for u: Unit in units:
		var b := u.bonus.duplicate()
		b[stat] = float(b.get(stat, 0.0)) + amt
		u.bonus = b
	return 1.0


## All units: every creature of a group ("mine" / "enemy" / "all", seen from the caster),
## attached ones too; p.self = "exclude" leaves This unit out.
func all_units(p: Dictionary) -> Array:
	var out := targets.creatures(p.get("group", "mine"))
	if p.get("self", "exclude") == "exclude":
		var me: Variant = _bound.get("unit")
		out = out.filter(func(u): return u != me)
	return out


## Is the opponent's bot making this choice? (The caster of what resolves is the opponent.)
func _bot() -> bool:
	return targets.perspective == "opp"


## A bound target (This unit, Event subject) that has left: a dead unit, a spell that is off
## the spell zone. Its stats can still be read; effects on it fail.
func _gone(t: Variant) -> bool:
	var gone := false
	if t is BoardObject:
		gone = not game.board.all_objects().has(t)
	elif Targets.is_spell(t):
		gone = not game.queue.any(func(c): return c.card_id == t.card_id)
	if gone:
		game.game_log("LOG_TARGET_GONE", "dim", {"target": targets.describe(t)})
	return gone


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
