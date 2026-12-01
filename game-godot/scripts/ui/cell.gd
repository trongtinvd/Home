class_name BoardCell
extends PanelContainer
## One zone of the board (scenes/ui/cell.tscn). Main.gd makes 20 of these from the scene file
## with instantiate(), like the web version made a <div class="cell"> per zone in render().
##
## A cell does not know about Game: Main.gd hands it the unit to show (show_unit), and the
## cell only reports clicks (the pressed signal). Same idea as Game: data in, signals out.

## Emitted on left click. Phase 8 (manual targeting) uses it.  (JS: cell.onclick = choose(...))
signal pressed(row: int, col: int)

## Background colors by side.  (CSS: .cell.opp / .cell.mine)
const OPP_COLOR := Color("c23c3eff")
const MINE_COLOR := Color("3a408cff")

## Where this cell sits on the board. Set by Main.gd before add_child().
var row := 0
var col := 0


func _ready() -> void:
	# Rows 0-1 are the opponent's, rows 2-3 are mine.
	# The StyleBox comes from cell.tscn and is SHARED by all 20 cells (resources are shared
	# by default), so we duplicate it before changing the color; otherwise every cell would change.
	var style := get_theme_stylebox("panel").duplicate() as StyleBoxFlat
	style.bg_color = OPP_COLOR if row < 2 else MINE_COLOR
	add_theme_stylebox_override("panel", style)
	show_unit(null)


## Show a unit Dictionary {name, atk, hp, max, sh}, or null for an empty zone.
func show_unit(u) -> void:
	if u == null:
		%Unit.hide()
		tooltip_text = Game.NAMES[row] + ": empty zone"
		return
	%Unit.show()
	%UnitName.text = u.name
	%HpBar.max_value = maxf(u.max, 1)  # max 0 would make the bar meaningless
	%HpBar.value = u.hp
	%Power.text = "⚔ " + Glyphs.num_text(u.get("atk", 0))
	%Shield.text = ("🛡 " + Glyphs.num_text(u.sh)) if u.sh else ""
	%Hp.text = "♥ " + Glyphs.num_text(u.hp)
	tooltip_text = "%s\nPower %s   HP %s / %s   Shield %s" % [
		u.name, Glyphs.num_text(u.get("atk", 0)), Glyphs.num_text(u.hp),
		Glyphs.num_text(u.max), Glyphs.num_text(u.sh)]


## Mouse/touch input that lands on this control (its children ignore the mouse, see cell.tscn).
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		pressed.emit(row, col)
		accept_event()  # handled: don't pass the click on to the parents
