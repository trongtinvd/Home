extends TestSuite
## Phase 2 (2026-12-04): the event bus, triggers, the sorting order, the opponent's bot,
## This unit / Event subject, and the follow-ups that came with it (the UI's "summon only"
## rule, Summon unit's input order, no hand limit).


# ---------- helpers ----------

## A trigger definition (as on a unit card).
func trig(when: String, scope: String, effect: Array, condition: Array = [], spell_hp := 1.0) -> Dictionary:
	return {"when": when, "scope": scope, "hp": [v(spell_hp)], "condition": condition, "effect": effect}


## Put a unit with these triggers on the board for `side` (no summon: nothing fires).
func put(unit_name: String, r: int, c: int, triggers: Array, side := "me", hp_ := 5.0) -> Unit:
	var u := Game.rules.build_unit(CardFrames.unit(unit_name, 1, hp_, [], triggers), side)
	Game.board.place(u, r, c)
	return u


## A spell card in play.
func spell(card_name: String, glyphs: Array, spell_hp := 1.0) -> Dictionary:
	return Game.mk(card_name, glyphs, "", CardFrames.spell("", [], spell_hp))


func cast(cards: Array, picks: Array = []) -> void:
	Game.test_picks = picks.duplicate()
	for c in cards:
		Game.hand.append(c)
		await Game.to_queue(c)
	Game.test_picks = null


func resolve(picks: Array = []) -> void:
	Game.test_picks = picks.duplicate()
	await Game.rules.play_all()
	Game.test_picks = null


func events(kind: String) -> Array:
	return Game.history.filter(func(e): return e.event == kind)


## The names of these cards in the order they resolved (from the log).
func resolved_order(names: Array) -> Array:
	var out := []
	for t in Game.test_log:
		for nm in names:
			if t == text("LOG_RESOLVING", {"card": nm}):
				out.append(nm)
	return out


func in_gy(card_name: String) -> bool:
	return Game.gy.any(func(c): return c.name == card_name)


## Summon(Zone = a pick, name, 1, hp) on my front row.
func summon_at(unit_name: String, hp_ := 1.0) -> Array:
	return sum(unit_name, 1, hp_, pick())


func register() -> void:
	# ---------- follow-ups ----------
	test("Summon-only cards (the UI's full-front-row rule)", func():
		ok(CardFrames.summon_only(Game.mk_card(CardFrames.unit("Pup", 1, 1))), "a unit card")
		ok(CardFrames.summon_only({"name": "Call the Pack", "glyphs": sample("Call the Pack")}), "Call the Pack (And of two Summon unit)")
		ok(CardFrames.summon_only({"name": "Twin Sprites", "glyphs": sample("Twin Sprites")}), "Twin Sprites (And of two Summons)")
		ok(not CardFrames.summon_only({"name": "Fire Bolt", "glyphs": sample("Fire Bolt")}), "Fire Bolt")
		ok(not CardFrames.summon_only({"name": "Fork", "glyphs": sample("Fork")}), "Fork: damage or summon")
		ok(not CardFrames.summon_only({"name": "X", "glyphs": card([g("then"), md(1), sum()])}), "Fire then Summon")
		ok(not CardFrames.summon_only({"name": "X", "glyphs": [v(1)]}), "no pure effect at all")
		SavedCards.save("Pack Call", sample("Call the Pack"), CardFrames.spell("", [], 1))
		ok(CardFrames.summon_only({"name": "X", "glyphs": card([g("capsule"), g("string", {"text": "Pack Call"})])}), "a capsule of a summon-only card")
		ok(not CardFrames.summon_only({"name": "X", "glyphs": card([g("capsule"), g("string", {"mode": "name"}), g("manual")])}), "a capsule named from the board"))

	test("Summon unit takes the zone first, then the card name", func():
		eq(Glyphs.args_of(g("summonunit")).map(func(a): return a[0]), ["tgt", "str"], "inputs")
		var list := card([g("summonunit"), g("manual"), ty("mine", "empty"), g("string", {"text": "Grey Wolf"})])
		eq(CardPools.fixed_name(list, 0), "Grey Wolf", "the name after a 2-node zone")
		eq(CardCheck.errors(list), [], "legal")
		await play(list, [zone_key(2, 0)])
		ok(unit_at(2, 0) != null and unit_at(2, 0).name == "Grey Wolf", "summoned"))

	test("No hand limit", func():
		for i in 20:
			Game.deck.append(spell("Card %d" % i, md(1)))
		for i in 20:
			Game.draw_top()
		eq(Game.hand.size(), 20, "20 cards in hand")
		ok(Game.add_to_hand(spell("One more", md(1))), "and one more"))

	# ---------- the event bus ----------
	test("Events go into the history with their subject", func():
		Game.board.place(Unit.new("Weak", 1, 2), 2, 0)
		await play(card([g("and"), md(2, card([g("manual")])), summon_at("Imp")]), [unit_key(2, 0), zone_key(2, 1)])
		eq(events("spell_played").size(), 1, "spell_played once")
		eq(events("damaged").size(), 1, "damaged once")
		eq(events("died").size(), 1, "died once")
		eq(events("summoned").size(), 1, "summoned once")
		eq(events("spell_resolved").size(), 1, "spell_resolved once")
		eq(events("damaged")[0].subject, "Weak", "subject")
		eq(events("damaged")[0].source.card_name, "Test card", "source = the resolving spell")
		var ids := Game.history.map(func(e): return e.event_id)
		eq(ids, range(1, ids.size() + 1), "numbered in order"))

	test("A countered spell sends countered, not spell_resolved", func():
		var a := spell("Bolt", md(5), 1)
		await cast([a, spell("Snap", md(1, card([g("manual"), ty("any", "spell")])))])
		await resolve(["spell:%d" % a.card_id])
		eq(events("countered").size(), 1, "countered")
		eq(events("spell_resolved").map(func(e): return e.subject), [text("TARGET_SPELL", {"name": "Snap"})], "only Snap resolved"))

	# ---------- triggers ----------
	test("Scope self: a unit's own summon sets it off; the spell it casts resolves and is gone", func():
		SavedCards.save("Hothead", [], CardFrames.unit("Hothead", 1, 3, [], [trig("summoned", "self", md(2))]))
		await play(card([g("summonunit"), pick(), g("string", {"text": "Hothead"})]), [zone_key(2, 0)])
		eq(hp("opp"), 98, "2 damage from its trigger")
		ok(logged("LOG_TRIGGER_FIRES"), "logged")
		ok(not in_gy(text("TRIGGER_ENTRY", {"unit": "Hothead"})), "the triggered spell left no card")
		eq(Game.queue.size(), 0, "spell zone empty"))

	test("Scope ally / enemy / any", func():
		put("Ally watcher", 2, 0, [trig("summoned", "ally", md(1))])
		put("Enemy watcher", 1, 1, [trig("summoned", "enemy", card([g("gainlife"), g("tme"), v(10)]))], "opp")
		put("Any watcher", 3, 0, [trig("summoned", "any", card([g("gainlife"), g("tme"), v(100)]))])
		await play(summon_at("Pup"), [zone_key(2, 1)])
		eq(hp("opp"), 99 + 10, "ally watcher hit the opponent (1), the opponent's enemy watcher gave it 10")
		eq(hp("me"), 200, "any watcher: +100")
		Game.players.opp.hp = 100
		Game.players.me.hp = 100
		Game.history.clear()
		var me_before := hp("me")
		put("Ally watcher 2", 2, 2, [trig("summoned", "ally", md(1))])
		await play(md(0))  # nothing summoned: nothing fires
		eq([hp("opp"), hp("me")], [100.0, me_before], "no event, no trigger"))

	test("Scope ally does not include the unit itself", func():
		SavedCards.save("Lonely", [], CardFrames.unit("Lonely", 1, 3, [], [trig("summoned", "ally", md(1))]))
		await play(card([g("summonunit"), pick(), g("string", {"text": "Lonely"})]), [zone_key(2, 0)])
		eq(hp("opp"), 100, "its own summon is not an ally's"))

	test("A false condition: nothing fires; a true one: it does", func():
		var cond_false := card([g("math2", {"op": "gt"}), g("value", {"mode": "stat", "stat": "hp"}), g("tme"), v(500)])
		put("Picky", 2, 0, [trig("summoned", "ally", md(3), cond_false)])
		await play(summon_at("Pup"), [zone_key(2, 1)])
		eq(hp("opp"), 100, "my HP isn't over 500")
		var cond_true := card([g("math2", {"op": "lt"}), g("value", {"mode": "stat", "stat": "hp"}), g("tme"), v(500)])
		put("Easy", 2, 2, [trig("summoned", "ally", md(3), cond_true)])
		await play(summon_at("Pup 2"), [zone_key(2, 4)])
		eq(hp("opp"), 97, "it fired once"))

	test("The triggered spell gets the trigger's HP and can be countered (then it is gone)", func():
		put("Guard", 2, 0, [trig("spell_played", "enemy", md(5), [], 4)])
		Game.players.opp.hp = 100
		var trig_entries := []
		# An enemy spell enters: a spell cast by the opponent's unit sets my Guard off.
		var foe := spell("Foe spell", md(1))
		foe["caster_side"] = "opp"
		Game.queue.append(foe)
		Game.test_picks = []
		Game.enter_spell_zone(foe)
		await Game.rules.place_triggers()
		Game.test_picks = null
		trig_entries = Game.queue.filter(func(c): return c.get("from") == "ability")
		if not ok(trig_entries.size() == 1, "Guard's spell is on the spell zone"):
			return
		var t: Dictionary = trig_entries[0]
		eq(t.max_hp, 4.0, "HP 4 from the trigger")
		eq(t.caster_side, "me", "cast by me (the Guard is mine)")
		ok(not Game.queue_to_hand(t), "an ability's spell can't go to the hand")
		Game.queue.append(spell("Snap", md(4, card([g("manual"), ty("any", "spell")]))))
		await resolve(["spell:%d" % t.card_id])
		ok(logged("LOG_SPELL_COUNTERED"), "countered")
		ok(not Game.gy.any(func(c): return c.card_id == t.card_id), "gone, not in the graveyard"))

	test("This unit and Event subject are bound in the triggered spell", func():
		# When an ally is damaged: remove that damage (Event subject), and hurt this unit by 1.
		var fx := card([g("and"), g("removedmg"), g("subject"), v(10), md(1, [g("thisunit")])])
		var medic := put("Medic", 2, 0, [trig("damaged", "ally", fx)], "me", 5)
		var buddy := put("Buddy", 2, 1, [], "me", 9)
		await play(md(4, card([g("manual")])), [unit_key(2, 1)])
		eq(buddy.hp, 9.0, "the damage on Buddy was removed")
		eq(medic.hp, 4.0, "This unit took 1")
		ok(logged("LOG_DAMAGE_REMOVED"), "logged"))

	test("This unit / Event subject outside a triggered spell: no target", func():
		await play(md(3, [g("thisunit")]))
		ok(logged("LOG_NOT_BOUND"), "logged")
		eq(hp("opp"), 100, "nothing hit"))

	test("A unit's own \"died\" fires after it left the board (last known information)", func():
		var fx := card([g("magicdmg"), opp(), g("value", {"mode": "stat", "stat": "maxhp"}), g("thisunit")])
		put("Martyr", 2, 0, [trig("died", "self", fx)], "me", 3)
		await play(md(5, card([g("manual")])), [unit_key(2, 0)])
		ok(unit_at(2, 0) == null, "dead")
		eq(hp("opp"), 97, "its trigger read its max HP (3) after death")
		await play(md(1, [g("thisunit")]))  # not bound here: nothing
		eq(hp("opp"), 97, "still 97"))

	test("Effects on a bound unit that left the board fail", func():
		var fx := md(2, [g("thisunit")])
		put("Ghost", 2, 0, [trig("died", "self", fx)], "me", 1)
		await play(md(1, card([g("manual")])), [unit_key(2, 0)])
		ok(logged("LOG_TARGET_GONE"), "gone"))

	test("Triggers enter as soon as the resolving spell is done, before older spells resolve", func():
		put("Echo", 2, 0, [trig("spell_resolved", "ally", card([g("gainlife"), g("tme"), v(1)]))])
		await cast([spell("First", md(10)), spell("Second", md(20))])  # Second is lower: it resolves first
		await resolve()
		var echo := text("TRIGGER_ENTRY", {"unit": "Echo"})
		eq(resolved_order(["First", "Second", echo]), ["Second", echo, "First", echo], "Second, Echo, First, Echo")
		eq(hp("me"), 102, "+1 twice (Echo's own spell is not an ally's: no loop)"))

	test("Several of my triggers at once: I sort them (top goes on first, resolves later)", func():
		put("A", 2, 0, [trig("summoned", "ally", card([g("gainlife"), g("tme"), v(1)]))])
		put("B", 2, 1, [trig("summoned", "ally", card([g("gainlife"), g("tme"), v(2)]))])
		var a_s := text("TRIGGER_ENTRY", {"unit": "A"})
		var b_s := text("TRIGGER_ENTRY", {"unit": "B"})
		await play(summon_at("Pup"), [zone_key(2, 2)])
		eq(resolved_order([a_s, b_s]), [b_s, a_s], "kept in firing order (A then B below): B resolves first")
		Game.test_log.clear()
		Game.test_sorts = [func(entries: Array) -> Array: return [entries[1].card_id, entries[0].card_id]]
		await play(summon_at("Pup 2"), [zone_key(2, 4)])
		eq(resolved_order([a_s, b_s]), [a_s, b_s], "sorted B on top: A resolves first")
		eq(hp("me"), 106, "both ran twice"))

	test("Non-turn player's triggers go on the spell zone first (they resolve later)", func():
		put("Mine", 2, 0, [trig("summoned", "any", card([g("gainlife"), g("tme"), v(1)]))])
		put("Theirs", 1, 1, [trig("summoned", "any", card([g("gainlife"), g("tme"), v(1)]))], "opp")
		var m := text("TRIGGER_ENTRY", {"unit": "Mine"})
		var t := text("TRIGGER_ENTRY", {"unit": "Theirs"})
		Game.turn_player = "me"
		await play(summon_at("Pup"), [zone_key(2, 1)])
		eq(resolved_order([m, t]), [m, t], "my turn: theirs went on first, mine below it resolves first")
		Game.test_log.clear()
		Game.turn_player = "opp"
		await play(summon_at("Pup 2"), [zone_key(2, 2)])
		eq(resolved_order([m, t]), [t, m], "their turn: mine went on first, theirs resolves first")
		eq([hp("me"), hp("opp")], [102.0, 102.0], "each gained 2"))

	test("The opponent's units trigger too; their bot picks targets and sees sides from its side", func():
		# The opponent's unit: when a spell of its enemy (me) resolves, hit "Opponent" for 2
		# (= me, seen from the opponent) and a random "enemy creature" (= mine) for 1.
		var fx := card([g("and"), md(2, opp()), md(1, card([g("manual"), ty("enemy", "creature")]))])
		put("Sentry", 0, 3, [trig("spell_resolved", "enemy", fx)], "opp")
		var squire := unit_at(2, 3)
		await play(md(0))
		eq(hp("me"), 98, "Opponent = me for the opponent's spell")
		eq(hp("opp"), 100, "the opponent didn't hit itself")
		eq(squire.hp, squire.max_hp - 1.0, "the bot picked my only creature (Squire) without asking")
		ok(Game.queue.is_empty(), "done"))

	test("The opponent's bot takes the first branch of a Choose and picks its own zone", func():
		SavedCards.save("Imp spawn", [], CardFrames.unit("Imp spawn", 1, 1))
		var fx := card([g("choose"), card([g("summonunit"), g("manual"), g("string", {"text": "Imp spawn"})]), md(50)])
		put("Summoner", 0, 3, [trig("spell_resolved", "enemy", fx)], "opp")
		await play(md(0))
		var spawn := Game.board.units().filter(func(u): return u.card_name == "Imp spawn")
		if not ok(spawn.size() == 1, "the first branch ran"):
			return
		eq(spawn[0].row, 1, "on the opponent's front row")
		eq(spawn[0].side(), "opp", "controlled by the opponent")
		eq(hp("me"), 100, "the second branch didn't"))

	test("spell_played fires when my card enters the spell zone; its trigger goes right below", func():
		put("Ward", 2, 0, [trig("spell_played", "ally", card([g("gainlife"), g("tme"), v(3)]))])
		var c := spell("Bolt", md(1))
		await cast([c])
		eq(Game.queue.size(), 2, "Bolt and Ward's spell")
		eq(Game.queue[0].card_id, c.card_id, "Bolt on top")
		eq(Game.queue[1].get("from"), "ability", "Ward's spell below it (resolves first)")
		await resolve()
		eq(hp("me"), 103, "+3"))

	test("Premade Herald and Hex Sentry", func():
		var herald := Game.rules.build_unit(CardPools.find("Herald"), "me")
		Game.board.place(herald, 2, 0)
		var sentry := Game.rules.build_unit(CardPools.find("Hex Sentry"), "opp")
		Game.board.place(sentry, 0, 3)
		await play(sample("Call the Pack"))
		eq(hp("me"), 100 + 2 - 1 - 2, "Herald +1 per wolf; Sentry -1 for Call the Pack and -1 for each Herald spell")
		ok(Game.queue.is_empty(), "everything resolved"))
