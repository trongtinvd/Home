class_name PlayerFace
extends PanelContainer
## A player's HP bar (the "Opponent" and "You" panels in Main.tscn). Both panels use this
## same script; the exported "who" property (set in the Inspector) says which player it shows.
##   (JS: faceEl(who))

## Emitted on left click: main.gd uses it to pick this player as a target.  (JS: f.onclick = choose({face: who}))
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


## Show a player snapshot {hp, max_hp, shield} (Player.snapshot).
## ProgressBar clamps the value to 0..max by itself.
func show_player(p: Dictionary) -> void:
	_bar.max_value = maxf(p.max_hp, 1)
	_bar.value = p.hp
	_hp.text = tr("FACE_HP").format({"hp": Glyphs.num_text(p.hp), "max": Glyphs.num_text(p.max_hp)})
	if p.shield:
		_hp.text += tr("FACE_SHIELD").format({"v": Glyphs.num_text(p.shield)})


## While a target is being picked: yellow border if this player can be picked
## (variation FaceTarget), faded if not. on = false, dim = false: normal look.
func set_target_marks(on: bool, dim: bool) -> void:
	theme_type_variation = &"FaceTarget" if on else &""
	modulate.a = 0.35 if dim else 1.0


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		pressed.emit(who)
		accept_event()
