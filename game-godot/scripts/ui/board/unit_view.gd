class_name UnitView
extends BoardObjectView
## Draws a Unit snapshot (scenes/board/unit_view.tscn): name, attachments, HP bar,
## power / shield / HP. Colors and font sizes come from the theme (themes/main_theme.tres),
## texts from locale/strings.csv; this script only puts the numbers in.


func _redraw() -> void:
	%UnitName.text = data.name
	%HpBar.max_value = maxf(data.max_hp, 1)  # max 0 would make the bar meaningless
	%HpBar.value = data.hp
	%Power.text = tr("STAT_POWER").format({"v": Glyphs.num_text(data.power)})
	%Shield.text = tr("STAT_SHIELD").format({"v": Glyphs.num_text(data.shield)}) if data.shield else ""
	%Hp.text = tr("STAT_HP").format({"v": Glyphs.num_text(data.hp)})
	_show_attachments()


func tooltip() -> String:
	return tr("UNIT_TOOLTIP").format({
		"name": data.name, "power": Glyphs.num_text(data.power), "hp": Glyphs.num_text(data.hp),
		"max": Glyphs.num_text(data.max_hp), "shield": Glyphs.num_text(data.shield)})
