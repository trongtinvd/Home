extends TestSuite
## The card designer's editing (phase 9). Needs the designer from the screen
## (runner.context.designer); without one these tests pass without checking anything.
## Each test puts the designer's card back the way it was.


func register() -> void:
	test("Designer: add, move and remove nodes", func():
		var d: CardDesigner = runner.context.get("designer")
		if d == null:
			return
		var keep := d.current_card()
		d.clear()
		d.add_node("magicdmg")
		d.add_node("value")
		d.add_node("topp", 1)  # between the two
		eq(d.design.map(func(n): return n.id), ["magicdmg", "topp", "value"], "inserted at 1")
		ok(d.current_card().glyphs.size() == 3 and legal(d.design), "a legal Magic damage")
		d.move_node(2, 0)  # value to the top (lands where index 0 pointed)
		eq(d.design.map(func(n): return n.id), ["value", "magicdmg", "topp"], "moved up")
		d.move_node(0, 3)  # back to the end: index 3 is "after the last one"
		eq(d.design.map(func(n): return n.id), ["magicdmg", "topp", "value"], "moved down")
		ok(not d._add_hand.disabled, "legal: Add to hand is on")
		d.remove_node(2)
		eq(d.design.map(func(n): return n.id), ["magicdmg", "topp"], "removed")
		ok(d._add_hand.disabled, "no damage value now, illegal: Add to hand is off")
		_restore(d, keep))

	test("Designer: current card is a copy with the typed name", func():
		var d: CardDesigner = runner.context.get("designer")
		if d == null:
			return
		var keep := d.current_card()
		d.load_card({"name": "Fire Bolt", "glyphs": sample("Fire Bolt")})
		var c := d.current_card()
		eq(c.name, "Fire Bolt", "name")
		c.glyphs[2].p.num = 99
		eq(d.design[2].p.num, 4, "editing the copy leaves the design alone")
		d.clear()
		ok(d.current_card().is_empty(), "empty chain: no card")
		_restore(d, keep))


func _restore(d: CardDesigner, keep: Dictionary) -> void:
	if keep.is_empty():
		d.clear()
	else:
		d.load_card(keep)
