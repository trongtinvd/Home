extends TestSuite
## Phase 4 (2026-12-04): passive abilities. A passive casts nothing: while its condition
## holds, its Stat mod nodes add Power / max HP to units. Rules.checkpoint() works every
## passive out again from scratch (after a spell leaves the spell zone, a summon, a death,
## a board reset, a player action), oldest unit first; later passives see earlier bonuses.
## All units = a group target, only for Stat mod.
##
## The stage: my Squire (2 / 6) at (2,3); the opponent's Goblin (3 / 6) at (1,0), etc.


# ---------- helpers ----------

## A passive definition (as on a unit card).
func pas(effect: Array, condition: Array = []) -> Dictionary:
	return {"condition": condition, "effect": effect}


## Stat mod(Target, Amount). target: node list.
func smod(stat: String, target: Array, amount: Variant) -> Array:
	return card([g("statmod", {"stat": stat}), target, amount if amount is Array else v(amount)])


## All units of a group ("mine" / "enemy" / "all"), without ("exclude") or with This unit.
func group(side := "mine", self_ := "exclude") -> Array:
	return [g("allunits", {"group": side, "self": self_})]


## Put a unit with these passives on the board for `side`, then run a checkpoint.
func put(unit_name: String, r: int, c: int, passives: Array, side := "me", power := 1.0, hp_ := 5.0) -> Unit:
	var u := Game.rules.build_unit(CardFrames.unit(unit_name, power, hp_, [], [], [], passives), side)
	Game.board.place(u, r, c)
	Game.rules.checkpoint()
	return u


## The leader: my other creatures get +1 Power.
func leader(r := 2, c := 0) -> Unit:
	return put("Leader", r, c, [pas(smod("power", group(), 1))])


func register() -> void:
	test("All units (my others) +1 Power: my other creatures get it; the leader and enemies don't", func():
		var l := leader()
		var squire := unit_at(2, 3)
		eq(squire.power, 3.0, "Squire 2 + 1")
		eq(squire.base_power, 2.0, "its base stays 2")
		eq(squire.bonus.power, 1.0, "bonus +1")
		eq(l.power, 1.0, "the leader leaves itself out")
		eq(unit_at(1, 0).power, 3.0, "the enemy Goblin is untouched")
		ok(logged("LOG_PASSIVE_STATS"), "the change is logged"))

	test("Include it: All units with This unit gives the leader the bonus too", func():
		var l := put("Leader", 2, 0, [pas(smod("power", group("mine", "include"), 1))])
		eq(l.power, 2.0, "leader 1 + 1")
		eq(unit_at(2, 3).power, 3.0, "Squire 2 + 1"))

	test("Recomputed, not stacked: more checkpoints keep the same bonus", func():
		leader()
		for i in 3:
			Game.rules.checkpoint()
		eq(unit_at(2, 3).power, 3.0, "still +1"))

	test("When the unit with the passive dies, its bonus goes away", func():
		leader()
		eq(unit_at(2, 3).power, 3.0, "+1 while it lives")
		await play(md(10, pick()), [unit_key(2, 0)])
		eq(unit_at(2, 0), null, "the leader died")
		eq(unit_at(2, 3).power, 2.0, "Squire back to 2"))

	test("A unit summoned later gets the bonus at once", func():
		leader()
		await play(sum("Wolf", 2, 3, [g("manual"), ty("mine", "empty")]), [zone_key(2, 1)])
		var wolf := unit_at(2, 1)
		ok(wolf != null, "summoned")
		eq(wolf.power, 3.0, "Wolf 2 + 1"))

	test("A max HP passive keeps a 0-HP summon alive (passives count before the death check)", func():
		put("Warden", 2, 0, [pas(smod("maxhp", group(), 1))])
		await play(sum("Ghost", 1, 0, [g("manual"), ty("mine", "empty")]), [zone_key(2, 1)])
		var ghost := unit_at(2, 1)
		ok(ghost != null, "the Ghost lives")
		if ghost:
			eq(ghost.hp, 1.0, "HP 0 + 1"))

	test("The condition decides: only while it is non-zero", func():
		# +2 Power to This unit while my hand isn't empty.
		var cond := card([g("math2", {"op": "gt"}), g("value", {"mode": "hand"}), v(0)])
		var u := put("Scholar", 2, 0, [pas(smod("power", [g("thisunit")], 2), cond)])
		eq(u.power, 1.0, "empty hand: no bonus")
		Game.run_action({"type": "add_to_hand", "card": Game.mk("Spark", md(1), "", CardFrames.spell("", [], 1))})
		eq(u.power, 3.0, "a card in hand: +2 (checked after the player action)")
		Game.hand.clear()
		Game.rules.checkpoint()
		eq(u.power, 1.0, "empty again: gone"))

	test("Lowering max HP below the damage taken kills; others just lose max HP", func():
		var squire := unit_at(2, 3)
		squire.take_damage(2)
		var frail := put("Frail", 2, 1, [], "me", 1, 3)
		frail.take_damage(1)
		# An enemy unit: its "enemy" is my side. My creatures get −3 max HP.
		put("Blight", 0, 0, [pas(smod("maxhp", group("enemy"), -3))], "opp")
		eq(squire.max_hp, 3.0, "Squire 6 − 3")
		eq(squire.hp, 1.0, "3 − 2 damage: alive")
		ok(unit_at(2, 1) == null, "Frail (3 − 3, 1 damage) died")
		ok(Game.gy.any(func(c): return c.get("name") == "Frail"), "it went to the graveyard")
		ok(logged("LOG_DIES"), "its death is logged"))

	test("Fixed order, oldest first: a later passive sees an earlier one's bonus", func():
		# A: This unit +2 Power. B: This unit + (greatest Power among my creatures).
		var a_def := pas(smod("power", [g("thisunit")], 2))
		var b_def := pas(smod("power", [g("thisunit")], [g("groupstat", {"group": "mine", "agg": "max", "stat": "power"})]))
		var a := put("A", 2, 0, [a_def])
		var b := put("B", 2, 1, [b_def])
		eq(a.power, 3.0, "A 1 + 2")
		eq(b.power, 4.0, "B is newer: it sees A at 3 -> 1 + 3")
		clear_rows(2, 3)
		Game.board.place(Unit.new("Squire", 2, 6), 2, 3)
		var b2 := put("B", 2, 1, [b_def])
		var a2 := put("A", 2, 0, [a_def])
		eq(b2.power, 3.0, "B is older now: it sees A at 1, the Squire at 2 -> 1 + 2")
		eq(a2.power, 3.0, "A still 1 + 2"))

	test("The opponent's passive sees 'mine' from its own side", func():
		put("Banner", 0, 0, [pas(smod("power", group("mine", "include"), 1))], "opp")
		eq(unit_at(1, 0).power, 4.0, "their Goblin 3 + 1")
		eq(unit_at(2, 3).power, 2.0, "my Squire untouched"))

	test("Stat mod on a player does nothing (players have no Power)", func():
		var u := put("Lord", 2, 1, [pas(smod("power", [g("tme")], 5))])
		eq(u.power, 1.0, "the unit itself: nothing")
		eq(unit_at(2, 3).power, 2.0, "the Squire: nothing"))

	test("A one-shot effect in a passive does nothing at run time (and is illegal)", func():
		var before := hp("opp")
		var u := put("Bad", 2, 0, [pas(md(5))])
		ok(u != null, "placed")
		eq(hp("opp"), before, "no damage")
		var c := CardFrames.unit("Bad", 1, 1, [], [], [], [pas(md(5))])
		ok(not CardFrames.errors(c).is_empty(), "the card is illegal"))

	test("CardCheck: Stat mod only in passives; passives take no one-shot effects or picks; All units only in Stat mod", func():
		var good := smod("power", group(), 1)
		ok(CardCheck.errors(good, "", "", "passive").is_empty(), "Stat mod on All units: legal in a passive")
		ok(not CardCheck.errors(good).is_empty(), "illegal in a spell")
		ok(not CardCheck.errors(good, "", "", "value").is_empty(), "illegal in a value graph")
		ok(not CardCheck.errors(md(1), "", "", "passive").is_empty(), "Magic damage: illegal in a passive")
		ok(not CardCheck.errors(smod("power", pick(), 1), "", "", "passive").is_empty(), "a Target pick: illegal in a passive")
		var in_md := card([g("magicdmg"), group("enemy"), v(1)])
		ok(any_contains(Array(CardCheck.errors(in_md)), text("CHECK_GROUP_ONLY_STATMOD")), "All units in Magic damage: error")
		var c := CardFrames.unit("Leader", 1, 4, [], [], [], [pas(good)])
		ok(CardFrames.errors(c).is_empty(), "a unit card with that passive is legal")
		ok(CardFrames.errors(CardFrames.spell("S", good)).size() > 0, "a spell made of it isn't"))

	test("Stat mod in a spell: the card is illegal and fizzles", func():
		await play(smod("power", [g("tme")], 1))
		ok(logged("LOG_FIZZLE_ILLEGAL"), "fizzled"))

	test("The snapshot carries base stats and the bonus (the Inspector shows them)", func():
		leader()
		var d := unit_at(2, 3).snapshot()
		eq(d.power, 3.0, "power with passives")
		eq(d.base_power, 2.0, "base power")
		eq(d.bonus.power, 1.0, "bonus"))

	test("Premade Pack Leader and Oathkeeper", func():
		var pl := Game.rules.build_unit(CardPools.find("Pack Leader"), "me")
		Game.board.place(pl, 2, 0)
		Game.rules.checkpoint()
		eq(unit_at(2, 3).power, 3.0, "Pack Leader: Squire +1")
		eq(pl.power, 2.0, "not itself")
		var ok_ := Game.rules.build_unit(CardPools.find("Oathkeeper"), "me")
		Game.board.place(ok_, 2, 1)
		Game.rules.checkpoint()
		eq(ok_.max_hp, 4.0, "my HP at the start (20 or more): no bonus")
		Game.players.me.hp = 10
		Game.rules.checkpoint()
		eq(ok_.max_hp, 7.0, "my HP below 20: +3 max HP")
		ok(CardFrames.errors(CardPools.find("Pack Leader")).is_empty() and CardFrames.errors(CardPools.find("Oathkeeper")).is_empty(),
				"both legal"))
