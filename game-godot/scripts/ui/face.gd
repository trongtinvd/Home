class_name PlayerFace
extends PanelContainer
## A player's HP bar (the "Opponent" and "You" panels in Main.tscn). Both panels use this
## same script; the exported "who" property (set in the Inspector) says which player it shows.
##   (JS: faceEl(who))

## Emitted on left click. Phase 8 (manual targeting) uses it.  (JS: f.onclick = choose({face: who}))
signal pressed(who: String)

## Which player: "me" or "opp". @export shows it in the Inspector, so each panel can set its own.
@export_enum("me", "opp") var who: String = "me"

# @onready: look the child nodes up when _ready runs (they don't exist before that).
@onready var _bar: ProgressBar = $Margin/VBox/Row/HpBar
@onready var _hp: Label = $Margin/VBox/Row/Hp


func _ready() -> void:
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE  # let clicks on the bar reach the panel
	# Bar colors live in the theme: green "HpBarMe", red "HpBarOpp".
	_bar.theme_type_variation = &"HpBarMe" if who == "me" else &"HpBarOpp"


## Show HP, max HP and shield.  ProgressBar clamps the value to 0..max by itself.
func show_hp(hp, max_hp, shield) -> void:
	_bar.max_value = maxf(max_hp, 1)
	_bar.value = hp
	_hp.text = tr("FACE_HP").format({"hp": Glyphs.num_text(hp), "max": Glyphs.num_text(max_hp)})
	if shield:
		_hp.text += tr("FACE_SHIELD").format({"v": Glyphs.num_text(shield)})


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		pressed.emit(who)
		accept_event()
