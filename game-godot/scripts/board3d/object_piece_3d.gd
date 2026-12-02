class_name ObjectPiece3D
extends Node3D
## One object on a zone (a unit, a mech hull...), drawn in 3D. It replaces the old 2D
## UnitView / ObjectView cards. It has two looks and shows one at a time:
##   token  (top-down view): a flat plate on the tile with the name, attachments, HP bar
##          and stats written on it, like the old card.
##   figure (side view): a standing model (the theme's summon_figure, or a capsule) with a
##          floating text that always faces the camera (billboard).
## Like the old views it draws a SNAPSHOT (BoardObject.snapshot()), never the live object.
## ZonePieces3D makes, places and removes these; Board3D picks them with the mouse.

const TOKEN_T := 0.06
## A standing summon: 1.8 m tall at the side view's scale (tile 2.6 units = 4 m).
const FIGURE := Vector3(0.46, 1.8 * 2.6 / 4.0, 0.46)
## A model taller than 8 m is scaled down to 8 m (layout spec, side-view scale).
const FIGURE_MAX := 8.0 * 2.6 / 4.0
const OBJECT_FIGURE := Vector3(0.7, 0.35, 0.5)

## The snapshot shown: {object_id, kind, name, side, attachments: [snapshots], ...stats}.
var data: Dictionary
## Which zone it is on (set by ZonePieces3D).
var row := 0
var col := 0

var _theme: BoardTheme
var _mats: Dictionary  # Board3D's shared overlay materials: target, dim, hover
var _footprint := Vector2(2.3, 2.3)
var _token: Node3D
var _figure: Node3D
var _labels: Node3D     # texts of the token (not scaled with it)
var _name: Label3D
var _attach: Label3D
var _power: Label3D
var _shield: Label3D
var _hp: Label3D
var _hp_back: MeshInstance3D
var _hp_fill: MeshInstance3D
var _fig_label: Label3D
var _mark := 0
var _hovered := false
var _side_view := false


func _init(theme: BoardTheme, snapshot: Dictionary, mats: Dictionary) -> void:
	_theme = theme
	_mats = mats
	data = snapshot
	name = "Object_%d" % snapshot.object_id
	_build()


func is_unit() -> bool:
	return data.kind == &"unit"


func _build() -> void:
	var t := _theme
	var mine: bool = data.get("side", "me") == "me"
	# Token: a 1 x 1 piece scaled to the footprint (fit()), so the same model fits one or
	# several objects on a zone.
	var color := (t.unit_mine_color if mine else t.unit_opp_color) if is_unit() else t.object_color
	_token = BoardPieces.make(t, &"unit_token" if is_unit() else &"object_token",
			Vector3(1, TOKEN_T, 1), color)
	_token.name = "Token"
	add_child(_token)
	BoardPieces.pickable(_token, AABB(Vector3(-0.5, 0, -0.5), Vector3(1, TOKEN_T + 0.04, 1)),
			{"type": "object", "piece": self})

	_labels = Node3D.new()
	_labels.name = "TokenTexts"
	add_child(_labels)
	_name = _text(t.name_size, t.text_color)
	_attach = _text(t.small_size, t.dim_text_color)
	_power = _text(t.stat_size, t.power_color)
	_power.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_shield = _text(t.stat_size, t.shield_color)
	_hp = _text(t.stat_size, t.hp_text_color)
	_hp.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hp_back = BoardPieces.slab(Vector3(1, 0.01, 1), t.hp_back_color)
	_hp_fill = BoardPieces.slab(Vector3(1, 0.012, 1), t.hp_mine_color if mine else t.hp_opp_color)
	_labels.add_child(_hp_back)
	_labels.add_child(_hp_fill)

	# Figure for the side view, facing the other side of the board.
	var fig_size := FIGURE if is_unit() else OBJECT_FIGURE
	var fig_color := (t.figure_mine_color if mine else t.figure_opp_color) if is_unit() else t.object_color
	_figure = BoardPieces.make(t, &"summon_figure" if is_unit() else &"object_figure", fig_size,
			fig_color, &"capsule" if is_unit() else &"box")
	_figure.name = "Figure"
	if not mine:
		_figure.rotation_degrees.y = 180
	var height := _clamp_model(_figure, fig_size.y)
	add_child(_figure)
	BoardPieces.pickable(_figure, AABB(Vector3(-0.4, 0, -0.4), Vector3(0.8, height + 0.1, 0.8)),
			{"type": "object", "piece": self})
	_fig_label = BoardPieces.text(t, "", t.name_size, t.text_color)
	_fig_label.rotation = Vector3.ZERO
	_fig_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_fig_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_fig_label.position.y = height + 0.15
	_fig_label.name = "FigureText"
	add_child(_fig_label)
	set_side_view(false)


func _text(height: float, color: Color) -> Label3D:
	var label := BoardPieces.text(_theme, "", height, color)
	_labels.add_child(label)
	return label


## A real model taller than 8 m is scaled down to 8 m. Returns the height to use.
func _clamp_model(fig: Node3D, fallback: float) -> float:
	if fig.get_meta(&"placeholder", true):
		return fallback
	var box := AABB()
	var first := true
	for m in BoardPieces.meshes(fig):
		var b: AABB = m.global_transform * m.get_aabb() if m.is_inside_tree() else m.transform * m.get_aabb()
		box = b if first else box.merge(b)
		first = false
	if first or box.size.y <= 0.0:
		return fallback
	if box.size.y > FIGURE_MAX:
		fig.scale = Vector3.ONE * (FIGURE_MAX / box.size.y)
		return FIGURE_MAX
	return box.size.y


## Show a (newer) snapshot of the same object.
func show_object(d: Dictionary) -> void:
	data = d
	_redraw()


## The space this piece gets on its tile (ZonePieces3D shares the tile between objects).
func fit(footprint: Vector2) -> void:
	_footprint = footprint
	_token.scale = Vector3(footprint.x, 1, footprint.y)
	_redraw()


func _redraw() -> void:
	var t := _theme
	var w := _footprint.x
	var d := _footprint.y
	var y := TOKEN_T + 0.004 + (t.hover_lift if _hovered else 0.0)
	var pad := 0.1
	var top := -d / 2 + pad
	var bottom := d / 2 - pad
	var roomy := d >= 1.6  # room for the attachment line and a taller HP bar
	var attachments: Array = data.get("attachments", [])
	var attach_text := ""
	if attachments:
		var names := PackedStringArray(attachments.map(func(a): return tr("ATTACHMENT").format({"name": a.name})))
		attach_text = "  ".join(names)

	_name.text = BoardPieces.fit(data.name, w - 2 * pad, t.name_size)
	_name.position = Vector3(0, y, top + t.name_size / 2)
	_attach.text = BoardPieces.fit(attach_text if is_unit() else _kind_line(attach_text), w - 2 * pad, t.small_size)
	_attach.visible = _attach.text != "" and (roomy or not is_unit())
	_attach.position = Vector3(0, y, top + t.name_size + 0.05 + t.small_size / 2)

	for label: Label3D in [_power, _shield, _hp]:
		label.visible = is_unit()
	_hp_back.visible = is_unit()
	_hp_fill.visible = is_unit()
	if is_unit():
		var stats_z := bottom - t.stat_size / 2
		_power.text = tr("STAT_POWER").format({"v": Glyphs.num_text(data.power)})
		_power.position = Vector3(-w / 2 + pad, y, stats_z)
		_shield.text = tr("STAT_SHIELD").format({"v": Glyphs.num_text(data.shield)}) if data.shield else ""
		_shield.position = Vector3(0, y, stats_z)
		_hp.text = tr("STAT_HP").format({"v": Glyphs.num_text(data.hp)})
		_hp.position = Vector3(w / 2 - pad, y, stats_z)
		var bar_d := 0.14 if roomy else 0.08
		var bar_w := w - 2 * pad
		var bar_z := stats_z - t.stat_size / 2 - 0.06 - bar_d / 2
		var frac := clampf(data.hp / maxf(data.max_hp, 1.0), 0.0, 1.0)
		_hp_back.scale = Vector3(bar_w, 1, bar_d)
		_hp_back.position = Vector3(0, y - 0.003, bar_z)
		_hp_fill.visible = frac > 0.0
		_hp_fill.scale = Vector3(maxf(bar_w * frac, 0.001), 1, bar_d)
		_hp_fill.position = Vector3(-bar_w / 2 + bar_w * frac / 2, y - 0.002, bar_z)

	_token.position.y = t.hover_lift if _hovered else 0.0
	_fig_label.text = "\n".join(_figure_lines())


## Objects that are not units show their kind ("object") under the name.
func _kind_line(attach_text: String) -> String:
	var line := String(data.kind)
	return line + ("  " + attach_text if attach_text else "")


func _figure_lines() -> PackedStringArray:
	var lines := PackedStringArray([data.name])
	if is_unit():
		var stats := "%s   %s" % [tr("STAT_POWER").format({"v": Glyphs.num_text(data.power)}),
				tr("STAT_HP").format({"v": Glyphs.num_text(data.hp)})]
		if data.shield:
			stats += "   " + tr("STAT_SHIELD").format({"v": Glyphs.num_text(data.shield)})
		lines.append(stats)
	for a in data.get("attachments", []):
		lines.append(tr("ATTACHMENT").format({"name": a.name}))
	return lines


## true = side view: the figure stands, the token is hidden (and the other way round).
func set_side_view(on: bool) -> void:
	_side_view = on
	_token.visible = not on
	_labels.visible = not on
	_figure.visible = on
	_fig_label.visible = on


## Where the figure stands inside the tile (several objects stand side by side).
func set_figure_offset(x: float) -> void:
	_figure.position.x = x
	_fig_label.position.x = x


## 0 = normal, 1 = can be picked (yellow), 2 = can't be picked (dark).
func set_mark(mode: int) -> void:
	_mark = mode
	_apply_overlay()


func set_hovered(on: bool) -> void:
	if _hovered == on:
		return
	_hovered = on
	_apply_overlay()
	_redraw()


func _apply_overlay() -> void:
	var mat: Material = null
	match _mark:
		1: mat = _mats.target
		2: mat = _mats.dim
		_: mat = _mats.hover if _hovered else null
	BoardPieces.set_overlay(_token, mat)
	BoardPieces.set_overlay(_figure, mat)
	BoardPieces.set_overlay(_labels, mat if _mark == 2 else null)  # dim the HP bar too


## The node the mouse hits in the current view (for menus placed next to it).
func visible_body() -> Node3D:
	return _figure if _side_view else _token


## Hover text: same as the old unit card's.
func tooltip() -> String:
	if is_unit():
		return tr("UNIT_TOOLTIP").format({
			"name": data.name, "power": Glyphs.num_text(data.power), "hp": Glyphs.num_text(data.hp),
			"max": Glyphs.num_text(data.max_hp), "shield": Glyphs.num_text(data.shield)})
	return "%s (%s)" % [data.name, data.kind]
