class_name UnitView
extends BoardObjectView
## Draws a Unit (scenes/board/unit_view.tscn): name, attachments, HP bar, power / shield / HP.
## Colors and font sizes come from the theme (themes/main_theme.tres), texts from
## locale/strings.csv; this script only puts the numbers in.


func _redraw() -> void:
	var u := obj as Unit
	%UnitName.text = u.name
	%HpBar.max_value = maxf(u.max_hp, 1)  # max 0 would make the bar meaningless
	%HpBar.value = u.hp
	%Power.text = tr("STAT_POWER").format({"v": Glyphs.num_text(u.power)})
	%Shield.text = tr("STAT_SHIELD").format({"v": Glyphs.num_text(u.shield)}) if u.shield else ""
	%Hp.text = tr("STAT_HP").format({"v": Glyphs.num_text(u.hp)})
	_show_attachments()


func tooltip() -> String:
	var u := obj as Unit
	return tr("UNIT_TOOLTIP").format({
		"name": u.name, "power": Glyphs.num_text(u.power), "hp": Glyphs.num_text(u.hp),
		"max": Glyphs.num_text(u.max_hp), "shield": Glyphs.num_text(u.shield)})
