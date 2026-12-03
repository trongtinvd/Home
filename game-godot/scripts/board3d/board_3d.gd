class_name Board3D
extends Node3D
## The 3D board: table, board base, 20 zone tiles with the objects on them, 8 piles,
## the two hand trays, the two player plates and the action strip with its 5 buttons.
## Every piece comes from the BoardTheme (a .glb) or, when there is no model or it fails
## to load, from a generated placeholder (BoardPieces).
##
## Two views, one camera (set_view / toggle_view):
##   TOP  (default): orthographic, straight down, 18 units tall. The board reads like the
##        layout spec; units are flat tokens with their stats written on them.
##   SIDE: perspective, from behind my back row looking across the board. Units stand up
##        as figures with a floating text. The middle mouse button tilts it (tilt()).
##
## Since 2026-12-03 everything on the board is 3D, and it is clicked in 3D: BoardInput (a
## see-through Control behind the 2D panels) asks pick() what is under the mouse.
## Only the panels (Spells/Log, Inspector/Builder, Hand/Other) and the drawers are 2D;
## they are placed with ui_rect(), which does NOT depend on the camera, so they stay put
## when the view changes.

## Emitted after the view changed (true = side view).
signal view_changed(side: bool)

## Where the theme comes from. Another theme = another .tres here (or set `board_theme`).
const DEFAULT_THEME := "res://art/board_themes/default/default_board_theme.tres"

enum View { TOP, SIDE }

## Heights (top surfaces, see the spec's height table).
const TABLE_T := 0.1
const BASE_T := 0.1
const TILE_T := 0.03
const SLOT_T := 0.08
const CARD_T := 0.01
const STACK_MAX := 0.3
const TRAY_T := 0.05
const PLATE_T := 0.06
const BUTTON_T := 0.08
const BUTTON := Vector2(2.4, 0.8)

## Side view camera: looks at SIDE_TARGET from SIDE_DIST away, SIDE_FOV degrees tall.
## side_pitch = degrees below the horizon (90 would be straight down).
const SIDE_TARGET := Vector3(-1.6, 0.0, 0.4)
const SIDE_DIST := 39.0
const SIDE_FOV := 30.0
## Moves the side picture sideways (units), so the board sits between the two panels.
const SIDE_SHIFT := 1.3
const PITCH_MIN := 20.0
const PITCH_MAX := 85.0
const PITCH_DEFAULT := 50.0

var board_theme: BoardTheme
var camera := Camera3D.new()
var view := View.TOP
var side_pitch := PITCH_DEFAULT

var _tiles: Array = []          # _tiles[row][col] = Node3D
var _zones: Array = []          # _zones[row][col] = ZonePieces3D
var _tile_mode: Array = []      # 0 normal, 1 target, 2 dim
var _tile_flash: Array = []     # running Tween or null
var _piles := {}                # pile id -> {holder, slot, stack, count}
var _trays := {}                # "me" / "opp" -> tray Node3D
var _plates := {}               # "me" / "opp" -> {holder, plate, hp, fill, mark}
var _actions: Array = []        # [{holder, piece, label, enabled}]
var _opp_hand: Label3D
var _flat_labels: Array[Label3D] = []  # texts lying on pieces, tilted toward the side camera
var _hover := {}                # pick info of the piece under the mouse
var _drop_pile: StringName = &""
var _mats := {}                 # shared overlay materials: target, dim, hover, drop


func _ready() -> void:
	if board_theme == null:
		board_theme = load(DEFAULT_THEME) if ResourceLoader.exists(DEFAULT_THEME) else BoardTheme.new()
	var t := board_theme
	_mats = {"target": BoardPieces.overlay(t.target_color), "dim": BoardPieces.overlay(t.dim_color),
			"hover": BoardPieces.overlay(t.hover_color), "drop": BoardPieces.overlay(t.drop_color)}
	_build_camera_and_light()
	_build_board()
	_build_piles()
	_build_trays_and_plates()
	_build_actions()
	_apply_camera()


func _build_camera_and_light() -> void:
	camera.name = "Camera"
	camera.keep_aspect = Camera3D.KEEP_HEIGHT  # always 18 units tall; wider windows see more table
	add_child(camera)
	camera.current = true

	var sun := DirectionalLight3D.new()
	sun.name = "Light"
	sun.rotation_degrees = Vector3(-65, 25, 0)  # a little sideways, so box edges read
	sun.light_energy = 0.9
	sun.shadow_enabled = true  # figures cast shadows in the side view
	add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = board_theme.table_color
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 0.55
	var world_env := WorldEnvironment.new()
	world_env.name = "Environment"
	world_env.environment = env
	add_child(world_env)


func _build_board() -> void:
	var t := board_theme
	# Table: bigger than the screen (bleed), top surface at 0.
	_place(BoardPieces.make(t, &"table", Vector3(60, TABLE_T, 40), t.table_color), Vector2.ZERO, -TABLE_T)
	var b := BoardLayout.BOARD
	_place(BoardPieces.make(t, &"board_base", Vector3(b.size.x, BASE_T, b.size.y), t.board_color),
			BoardLayout.centre(b), 0.0)
	_place(BoardPieces.make(t, &"action_strip", Vector3(b.size.x - 0.4, TILE_T, 1.2), t.strip_color),
			Vector2(BoardLayout.centre(b).x, 0), BASE_T)

	for r in BoardLayout.ROW_Y.size():
		var row_tiles := []
		var row_zones := []
		for c in BoardLayout.TILE_X.size():
			var color := t.tile_opp_color if r < 2 else t.tile_mine_color
			var tile := BoardPieces.make(t, &"zone_tile", Vector3(BoardLayout.TILE, TILE_T, BoardLayout.TILE), color)
			tile.name = "Tile_r%d_c%d" % [r, c]
			var at := BoardLayout.centre(BoardLayout.tile_rect(r, c))
			_place(tile, at, BASE_T)
			var half := BoardLayout.TILE / 2
			BoardPieces.pickable(tile, AABB(Vector3(-half, 0, -half), Vector3(BoardLayout.TILE, TILE_T, BoardLayout.TILE)),
					{"type": "tile", "row": r, "col": c})
			row_tiles.append(tile)
			var zone := ZonePieces3D.new(t, _mats, r, c)
			_place(zone, at, BASE_T + TILE_T)
			row_zones.append(zone)
		_tiles.append(row_tiles)
		_zones.append(row_zones)
		_tile_mode.append([0, 0, 0, 0, 0])
		_tile_flash.append([null, null, null, null, null])


func _build_piles() -> void:
	var t := board_theme
	for id: StringName in BoardLayout.PILES:
		var rect := BoardLayout.pile_rect(id)
		var holder := Node3D.new()
		holder.name = "Pile_" + String(id)
		_place(holder, BoardLayout.centre(rect), 0.0)
		var slot := BoardPieces.make(t, &"pile", Vector3(rect.size.x, SLOT_T, rect.size.y), t.pile_color)
		if BoardLayout.PILES[id][2] == "opp":
			slot.rotation_degrees.y = 180  # the opponent's piles face them
		holder.add_child(slot)
		var stack := BoardPieces.make(t, &"card", Vector3(BoardLayout.CARD.x, CARD_T, BoardLayout.CARD.y), t.card_color)
		stack.name = "Stack"
		stack.position.y = SLOT_T
		holder.add_child(stack)
		var top := SLOT_T + STACK_MAX + 0.02  # texts float just above the tallest stack
		var title := _flat_text(holder, tr("PILE_" + String(id).to_upper()), t.small_size, t.text_color,
				Vector3(0, top, -rect.size.y / 2 + 0.3))
		title.name = "Title"
		var count := _flat_text(holder, "0", t.count_size, t.text_color, Vector3(0, top, 0.15))
		count.name = "Count"
		BoardPieces.pickable(holder, AABB(Vector3(-rect.size.x / 2, 0, -rect.size.y / 2),
				Vector3(rect.size.x, top, rect.size.y)), {"type": "pile", "id": id})
		_piles[id] = {"holder": holder, "slot": slot, "stack": stack, "count": count}
		set_pile_count(id, 0)


func _build_trays_and_plates() -> void:
	var t := board_theme
	for side in ["me", "opp"]:
		var rect := BoardLayout.MY_HAND if side == "me" else BoardLayout.OPP_HAND
		var tray := BoardPieces.make(t, &"hand_tray", Vector3(rect.size.x, TRAY_T, rect.size.y), t.tray_color)
		tray.name = "HandTray_" + side
		_place(tray, BoardLayout.centre(rect), 0.0)
		if side == "opp":
			tray.rotation_degrees.y = 180
		_trays[side] = tray

		var prect := BoardLayout.MY_PLATE if side == "me" else BoardLayout.OPP_PLATE
		var holder := Node3D.new()
		holder.name = "Plate_" + side
		_place(holder, BoardLayout.centre(prect), 0.0)
		var plate := BoardPieces.make(t, &"player_plate", Vector3(prect.size.x, PLATE_T, prect.size.y), t.plate_color)
		if side == "opp":
			plate.rotation_degrees.y = 180
		holder.add_child(plate)
		var y := PLATE_T + 0.004
		_flat_text(holder, tr("FACE_YOU" if side == "me" else "FACE_OPPONENT"), t.name_size, t.text_color,
				Vector3(0, y, -prect.size.y / 2 + 0.35))
		var hp := _flat_text(holder, "", t.small_size, t.dim_text_color, Vector3(0, y, 0.55))
		var bar_w := prect.size.x - 0.3
		var back := BoardPieces.slab(Vector3(bar_w, 0.01, 0.16), t.hp_back_color)
		back.position = Vector3(0, y - 0.003, 0.15)
		holder.add_child(back)
		var fill := BoardPieces.slab(Vector3(1, 0.012, 0.16), t.hp_mine_color if side == "me" else t.hp_opp_color)
		fill.position = Vector3(0, y - 0.002, 0.15)
		holder.add_child(fill)
		BoardPieces.pickable(holder, AABB(Vector3(-prect.size.x / 2, 0, -prect.size.y / 2),
				Vector3(prect.size.x, PLATE_T + 0.05, prect.size.y)), {"type": "plate", "who": side})
		_plates[side] = {"holder": holder, "plate": plate, "hp": hp, "fill": fill, "bar_w": bar_w, "mark": 0}

	_opp_hand = _flat_text(self, tr("OPP_HAND_EMPTY"), t.small_size, t.dim_text_color,
			BoardLayout.to_world(BoardLayout.centre(BoardLayout.OPP_HAND), TRAY_T + 0.004))


func _build_actions() -> void:
	var t := board_theme
	for i in 5:
		var holder := Node3D.new()
		holder.name = "Action_%d" % i
		_place(holder, BoardLayout.centre(BoardLayout.action_rect(i)), BASE_T + TILE_T)
		var piece := BoardPieces.make(t, &"action_button", Vector3(BUTTON.x, BUTTON_T, BUTTON.y), t.button_color)
		holder.add_child(piece)
		var label := _flat_text(holder, "", t.button_size, t.text_color, Vector3(0, BUTTON_T + 0.004, 0))
		BoardPieces.pickable(holder, AABB(Vector3(-BUTTON.x / 2, 0, -BUTTON.y / 2),
				Vector3(BUTTON.x, BUTTON_T + 0.05, BUTTON.y)), {"type": "action", "index": i})
		_actions.append({"holder": holder, "piece": piece, "label": label, "enabled": true})


func _place(node: Node3D, at: Vector2, height: float) -> void:
	node.position = BoardLayout.to_world(at, height)
	add_child(node)


## A text lying on a piece. Remembered, so the side view can tilt it toward the camera.
func _flat_text(parent: Node3D, value: String, height: float, color: Color, at: Vector3) -> Label3D:
	var label := BoardPieces.text(board_theme, value, height, color)
	label.position = at
	label.set_meta(&"base_y", at.y)
	label.set_meta(&"height", height)
	parent.add_child(label)
	_flat_labels.append(label)
	return label


# ---------- views ----------

func set_view(v: View) -> void:
	if v == view:
		return
	view = v
	_apply_camera()
	view_changed.emit(view == View.SIDE)


func toggle_view() -> void:
	set_view(View.TOP if view == View.SIDE else View.SIDE)


func is_side_view() -> bool:
	return view == View.SIDE


## Tilt the side camera by `degrees` (positive = more from above). Middle mouse drag.
func tilt(degrees: float) -> void:
	if view != View.SIDE:
		return
	side_pitch = clampf(side_pitch + degrees, PITCH_MIN, PITCH_MAX)
	_apply_camera()


func _apply_camera() -> void:
	var side := view == View.SIDE
	if side:
		camera.projection = Camera3D.PROJECTION_PERSPECTIVE
		camera.fov = SIDE_FOV
		var p := deg_to_rad(side_pitch)
		camera.position = SIDE_TARGET + Vector3(0, sin(p), cos(p)) * SIDE_DIST
		camera.look_at(SIDE_TARGET, Vector3.UP)
		camera.h_offset = SIDE_SHIFT
		camera.near = 0.5
		camera.far = 120.0
	else:
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		camera.size = BoardLayout.SCREEN.size.y
		camera.position = Vector3(0, 20, 0)
		camera.rotation_degrees = Vector3(-90, 0, 0)  # straight down; screen up = -Z = layout +y
		camera.h_offset = 0.0
		camera.near = 1.0
		camera.far = 40.0
	# Flat texts lean toward the camera in the side view (lie flat when it looks straight
	# down), lifted by what the lean pushes below their surface.
	var pitch := deg_to_rad(side_pitch if side else 90.0)
	for label in _flat_labels:
		label.rotation.x = -pitch
		label.position.y = label.get_meta(&"base_y") + label.get_meta(&"height") * 0.5 * cos(pitch)
	for row in _zones:
		for zone: ZonePieces3D in row:
			zone.set_side_view(side)
	_trays.me.visible = not side  # my hand is the 2D tray at the bottom of the screen


# ---------- where things are on the screen ----------

## A layout rectangle (y up) as a screen rectangle in canvas coordinates, for the 2D
## panels. Fixed: it is where the TOP view draws that rectangle, whatever the camera does.
## (KEEP_HEIGHT: 18 units always fill the height; the centre of the screen is (0, 0).)
func ui_rect(r: Rect2) -> Rect2:
	var s := get_viewport().get_visible_rect().size
	var ppu := pixels_per_unit()
	return Rect2(Vector2(s.x / 2 + r.position.x * ppu, s.y / 2 - r.end.y * ppu), r.size * ppu)


## Screen pixels per layout unit for the 2D panels (depends on the window height).
func pixels_per_unit() -> float:
	return get_viewport().get_visible_rect().size.y / BoardLayout.SCREEN.size.y


## Where a layout rectangle lands on the screen through the CURRENT camera.
func screen_rect(r: Rect2, height := 0.0) -> Rect2:
	var a := camera.unproject_position(BoardLayout.to_world(Vector2(r.position.x, r.end.y), height))
	var b := camera.unproject_position(BoardLayout.to_world(Vector2(r.end.x, r.position.y), height))
	return Rect2(a, b - a).abs()


## A 3D point on the screen (canvas coordinates).
func screen_point(world: Vector3) -> Vector2:
	return camera.unproject_position(world)


## The screen rectangle around a pickable node's click box (menus open next to it).
func node_screen_rect(node: Node3D) -> Rect2:
	var box: AABB = node.get_meta(&"pick_box")
	var out := Rect2()
	for i in 8:
		var p := screen_point(node.global_transform * box.get_endpoint(i))
		out = Rect2(p, Vector2.ZERO) if i == 0 else out.expand(p)
	return out


## What is under the screen point `at`: the pick info of the nearest hit
## ({"type": "tile" | "object" | "pile" | "plate" | "action", ...} plus "node"), or {}.
## The mouse ray is tested against every pickable's box (BoardPieces.pickable), in the
## box's own coordinates, so turned or scaled pieces work too.
func pick(at: Vector2) -> Dictionary:
	var from := camera.project_ray_origin(at)
	var dir := camera.project_ray_normal(at)
	var best := {}
	var best_t := INF
	for node: Node3D in get_tree().get_nodes_in_group(BoardPieces.PICK_GROUP):
		if not is_ancestor_of(node) or not node.is_visible_in_tree():
			continue
		var inv := node.global_transform.affine_inverse()
		var t := _ray_box(inv * from, inv.basis * dir, node.get_meta(&"pick_box"))
		if t >= 0.0 and t < best_t:
			best_t = t
			best = node.get_meta(&"pick").duplicate()
			best["node"] = node
	return best


## Distance along the ray to the box (slab test), or -1 when it misses.
static func _ray_box(o: Vector3, d: Vector3, box: AABB) -> float:
	var t_min := -INF
	var t_max := INF
	for k in 3:
		if absf(d[k]) < 1e-9:
			if o[k] < box.position[k] or o[k] > box.end[k]:
				return -1.0
			continue
		var t1 := (box.position[k] - o[k]) / d[k]
		var t2 := (box.end[k] - o[k]) / d[k]
		t_min = maxf(t_min, minf(t1, t2))
		t_max = minf(t_max, maxf(t1, t2))
	if t_max < maxf(t_min, 0.0):
		return -1.0
	return maxf(t_min, 0.0)


# ---------- what main.gd calls ----------

func tile(row: int, col: int) -> Node3D:
	return _tiles[row][col]


func zone(row: int, col: int) -> ZonePieces3D:
	return _zones[row][col]


## Draw the objects of every zone from Game.snapshot().zones.
func show_zones(zones: Array) -> void:
	for z in zones:
		_zones[z.row][z.col].show_zone(z)


## mode 0 = normal, 1 = can be picked (yellow), 2 = can't be picked (dark).
func set_tile_mark(row: int, col: int, mode: int) -> void:
	_tile_mode[row][col] = mode
	if _tile_flash[row][col] == null:
		BoardPieces.set_overlay(_tiles[row][col], _mode_material(mode))


func _mode_material(mode: int) -> Material:
	return [null, _mats.target, _mats.dim][mode]


## Light the tile up and fade back (Game "flash" events, e.g. damage).
func flash_tile(row: int, col: int) -> void:
	var running: Tween = _tile_flash[row][col]
	if running:
		running.kill()
	var mat := BoardPieces.overlay(board_theme.flash_color)
	BoardPieces.set_overlay(_tiles[row][col], mat)
	var tw := create_tween()
	_tile_flash[row][col] = tw
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.45)
	tw.finished.connect(func():
		_tile_flash[row][col] = null
		BoardPieces.set_overlay(_tiles[row][col], _mode_material(_tile_mode[row][col])))


## A player snapshot {hp, max_hp, shield} on that player's plate.
func show_player(who: String, p: Dictionary) -> void:
	var plate: Dictionary = _plates[who]
	var text: String = tr("FACE_HP").format({"hp": Glyphs.num_text(p.hp), "max": Glyphs.num_text(p.max_hp)})
	if p.shield:
		text += tr("FACE_SHIELD").format({"v": Glyphs.num_text(p.shield)})
	plate.hp.text = text
	var frac := clampf(p.hp / maxf(p.max_hp, 1.0), 0.0, 1.0)
	var fill: MeshInstance3D = plate.fill
	fill.visible = frac > 0.0
	fill.scale.x = maxf(plate.bar_w * frac, 0.001)
	fill.position.x = -plate.bar_w / 2 + plate.bar_w * frac / 2


## Target marks on a player plate (same modes as tiles).
func set_plate_mark(who: String, mode: int) -> void:
	_plates[who].mark = mode
	_refresh_overlay({"type": "plate", "who": who})


## Stack height and count show how many cards a pile holds (stack hidden when empty).
func set_pile_count(id: StringName, n: int) -> void:
	var pile: Dictionary = _piles.get(id, {})
	if pile.is_empty():
		return
	pile.stack.visible = n > 0
	pile.stack.scale.y = clampf(n * CARD_T, CARD_T, STACK_MAX) / CARD_T
	pile.count.text = str(n)


func pile_count(id: StringName) -> String:
	return _piles[id].count.text


## Highlight a pile while a hand card is dragged over it (&"" = none).
func set_drop_pile(id: StringName) -> void:
	if id == _drop_pile:
		return
	var old := _drop_pile
	_drop_pile = id
	if old:
		_refresh_overlay({"type": "pile", "id": old})
	if id:
		_refresh_overlay({"type": "pile", "id": id})


## An action strip button: its text (translation key) and whether it can be pressed.
func set_action(i: int, text_key: String, enabled: bool) -> void:
	var a: Dictionary = _actions[i]
	a.label.text = tr(text_key)
	a.enabled = enabled
	a.label.modulate = board_theme.text_color if enabled else board_theme.dim_text_color
	_refresh_overlay({"type": "action", "index": i})


func action_enabled(i: int) -> bool:
	return _actions[i].enabled


func action_text(i: int) -> String:
	return _actions[i].label.text


## Press animation of an action button: sinks and comes back up.
func press_action(i: int) -> void:
	var piece: Node3D = _actions[i].piece
	var tw := create_tween()
	tw.tween_property(piece, "position:y", -0.05, 0.06)
	tw.tween_property(piece, "position:y", 0.0, 0.1)


func set_opp_hand_count(n: int) -> void:
	_opp_hand.text = tr("OPP_HAND_EMPTY") if n == 0 else tr("OPP_HAND_TITLE") + " " + tr("COUNT").format({"n": n})


## Slide a hand tray toward its screen edge by `units` (0 = raised).
func set_tray_offset(side: String, units: float) -> void:
	var rect := BoardLayout.MY_HAND if side == "me" else BoardLayout.OPP_HAND
	var dir := -1.0 if side == "me" else 1.0
	_trays[side].position = BoardLayout.to_world(BoardLayout.centre(rect) + Vector2(0, dir * units), 0.0)


## The piece under the mouse (a pick() result, or {}): it lifts a little and brightens.
func set_hover(info: Dictionary) -> void:
	if _same(info, _hover):
		return
	var old := _hover
	_hover = info
	_refresh_overlay(old)
	_refresh_overlay(info)


func hovered() -> Dictionary:
	return _hover


## Two pick infos are the same piece when their keys match.
static func _key(info: Dictionary) -> String:
	match info.get("type"):
		"object": return "o%d" % info.piece.get_instance_id() if is_instance_valid(info.piece) else ""
		"tile": return "t%d_%d" % [info.row, info.col]
		"pile": return "p" + String(info.id)
		"plate": return "w" + info.who
		"action": return "a%d" % info.index
	return ""


static func _same(a: Dictionary, b: Dictionary) -> bool:
	return _key(a) == _key(b)


func _is_hovered(info: Dictionary) -> bool:
	return not _hover.is_empty() and _key(info) != "" and _key(info) == _key(_hover)


## Recompute the overlay and lift of one piece from its state: marks > drop > hover.
func _refresh_overlay(info: Dictionary) -> void:
	if info.is_empty():
		return
	var lift := board_theme.hover_lift
	var hov := _is_hovered(info)
	match info.get("type"):
		"object":
			# The piece may be freed already (its unit died or the board was reset while the
			# mouse was on it). Check BEFORE putting it in a typed variable: assigning a freed
			# object to an ObjectPiece3D variable is itself the error.
			var piece: Variant = info.get("piece")
			if is_instance_valid(piece):
				(piece as ObjectPiece3D).set_hovered(hov)
		"action":
			var a: Dictionary = _actions[info.index]
			var mat: Material = _mats.dim if not a.enabled else (_mats.hover if hov else null)
			BoardPieces.set_overlay(a.piece, mat)
			a.holder.position.y = BASE_T + TILE_T + (lift if hov and a.enabled else 0.0)
		"pile":
			var p: Dictionary = _piles[info.id]
			var mat: Material = _mats.drop if info.id == _drop_pile else (_mats.hover if hov else null)
			BoardPieces.set_overlay(p.slot, mat)
			BoardPieces.set_overlay(p.stack, mat)
			p.holder.position.y = lift if hov else 0.0
		"plate":
			var pl: Dictionary = _plates[info.who]
			var mat: Material = _mode_material(pl.mark) if pl.mark else (_mats.hover if hov else null)
			BoardPieces.set_overlay(pl.plate, mat)
			pl.holder.position.y = lift if hov else 0.0


## Hover text of whatever a pick() found.
func tooltip(info: Dictionary) -> String:
	match info.get("type"):
		"tile":
			return _zones[info.row][info.col].tooltip()
		"object":
			return info.piece.tooltip()
		"pile":
			return tr("PILE_TOOLTIP")
	return ""
