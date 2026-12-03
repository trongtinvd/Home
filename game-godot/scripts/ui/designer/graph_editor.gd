class_name GraphEditor
extends Node
## Edits ONE node list of the card being designed (2026-12-03): a spell's effect, its HP, a
## unit's Power, an ability's condition... The rows are ChainNodeViews, indented by
## CardCheck.analyze() like before; this is the part of the old CardDesigner that drew the
## chain, now one per graph. CardDesigner builds the sections and owns the card.
##
## `list` is the card's own Array (the designer's card holds it), so adding / moving /
## removing here changes the card directly.

## The list changed (a node added, moved, removed, a dropdown changed).
signal changed
## The player clicked this graph or added to it: palette clicks go here from now on.
signal activated(editor: GraphEditor)

const ChainNodeScene := preload("res://scenes/designer/chain_node_view.tscn")

## Every editor gets an id, so a row dragged from one graph can be dropped into another.
static var _next_id := 1
static var _by_id := {}

var id := 0
var list: Array = []
## "effect", "value" or "passive" (CardCheck mode).
var mode := "effect"
## Not allowed to stay empty (shown in the empty hint).
var required := true
## Called for the card name (capsule checks need it).
var card_name := func() -> String: return ""

var box: VBoxContainer
var _empty: Label
var _rows: Array[ChainNodeView] = []


func _init(nodes: Array, graph_mode := "effect", must_have := true) -> void:
	id = _next_id
	_next_id += 1
	list = nodes
	mode = graph_mode
	required = must_have
	box = VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 6)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.custom_minimum_size = Vector2(0, 34)
	_empty = Label.new()
	_empty.theme_type_variation = &"ChainEmpty"
	_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_empty.custom_minimum_size = Vector2(60, 0)
	_empty.mouse_filter = Control.MOUSE_FILTER_PASS
	box.add_child(_empty)
	box.set_drag_forwarding(Callable(), _can_drop_on_box, _drop_on_box)
	_empty.set_drag_forwarding(Callable(), _can_drop_on_box, _drop_on_box)
	box.gui_input.connect(_on_box_input)
	_empty.gui_input.connect(_on_box_input)
	_by_id[id] = weakref(self)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_by_id.erase(id)


func add_node(node_id: String, at := -1) -> void:
	list.insert(list.size() if at < 0 else at, Glyphs.make(node_id))
	activated.emit(self)
	_changed()


## Move the node at `from` so it lands where `at` pointed BEFORE it was taken out.
func move_node(from: int, at: int) -> void:
	var g: Dictionary = list.pop_at(from)
	list.insert(at - 1 if from < at else at, g)
	_changed()


func remove_node(i: int) -> void:
	list.remove_at(i)
	_changed()


func _changed() -> void:
	render()
	changed.emit()


## Rebuild the rows from `list` (cheap: a graph has a handful of nodes).
func render() -> void:
	for row in _rows:
		box.remove_child(row)
		row.queue_free()
	_rows.clear()
	var analysis := CardCheck.analyze(list, card_name.call(), "", mode)
	for i in list.size():
		var row: ChainNodeView = ChainNodeScene.instantiate()
		box.add_child(row)
		row.graph_id = id
		row.show_node(list[i], i, analysis[i])
		# Deferred: these handlers rebuild the rows, which frees the row sending the signal.
		row.remove_pressed.connect(remove_node, CONNECT_DEFERRED)
		row.changed.connect(func(_i): _changed(), CONNECT_DEFERRED)
		row.drop_requested.connect(_insert, CONNECT_DEFERRED)
		row.gui_input.connect(_on_box_input)
		_rows.append(row)
	_empty.visible = list.is_empty()
	_empty.text = tr("GRAPH_EMPTY_REQUIRED" if required else "GRAPH_EMPTY_OPTIONAL")
	_empty.theme_type_variation = &"ChainEmpty"


func _on_box_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed:
		activated.emit(self)


# ---------- drag & drop ----------

func _can_drop_on_box(_at: Vector2, data: Variant) -> bool:
	return ChainNodeView.accepts(data)


func _drop_on_box(_at: Vector2, data: Variant) -> void:
	_insert(data, list.size())


## A palette node, a row of this graph, or a row of another graph (it moves over).
func _insert(data: Dictionary, at: int) -> void:
	activated.emit(self)
	if data.type == "glyph":
		add_node(data.id, at)
	elif data.type == "chain":
		var from_id: int = data.get("graph", id)
		if from_id == id:
			move_node(data.index, at)
			return
		var ref: WeakRef = _by_id.get(from_id)
		var other: GraphEditor = ref.get_ref() if ref else null
		if other == null or data.index >= other.list.size():
			return
		var g: Dictionary = other.list.pop_at(data.index)
		other._changed()
		list.insert(at, g)
		_changed()


## Drop markers during a drag (CardDesigner._process calls this every frame).
func update_drop_marks(hovered: Control, ok: bool) -> void:
	for row in _rows:
		if not ok or hovered == null or not (hovered == row or row.is_ancestor_of(hovered)):
			row.drop_side = ""
	var over_box := ok and (hovered == box or hovered == _empty)
	if over_box and not _rows.is_empty():
		_rows.back().drop_side = "after"
	_empty.theme_type_variation = &"ChainEmptyOver" if over_box else &"ChainEmpty"


func clear_drop_marks() -> void:
	for row in _rows:
		row.drop_side = ""
	_empty.theme_type_variation = &"ChainEmpty"
