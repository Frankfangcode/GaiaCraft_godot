@tool
extends EditorPlugin
## 編輯器碰撞格筆刷：選 MapLayers 節點 → 上方工具列選模式 → 在地圖上左鍵畫、右鍵清除 → 儲存。

const MODE_BLOCK := 0
const MODE_OVERLAY := 1
const MODE_BOTH := 2
const MODE_ERASE := 3

var _target: Node2D
var _toolbar: HBoxContainer
var _mode: OptionButton
var _size: SpinBox
var _hint: Label
var _painting := false
var _erasing := false
var _dirty := false

func _enter_tree() -> void:
	_toolbar = HBoxContainer.new()
	var title := Label.new()
	title.text = " 碰撞筆刷："
	_toolbar.add_child(title)
	_mode = OptionButton.new()
	_mode.add_item("阻擋（紅）", MODE_BLOCK)
	_mode.add_item("遮擋（藍點）", MODE_OVERLAY)
	_mode.add_item("阻擋＋遮擋", MODE_BOTH)
	_mode.add_item("清除", MODE_ERASE)
	_toolbar.add_child(_mode)
	var size_label := Label.new()
	size_label.text = " 筆刷："
	_toolbar.add_child(size_label)
	_size = SpinBox.new()
	_size.min_value = 1
	_size.max_value = 12
	_size.value = 2
	_toolbar.add_child(_size)
	var save := Button.new()
	save.text = "儲存 JSON"
	save.pressed.connect(_save)
	_toolbar.add_child(save)
	var reload := Button.new()
	reload.text = "重新載入"
	reload.pressed.connect(func(): if _target: _target.call("_editor_reload"); _dirty = false; _update_hint())
	_toolbar.add_child(reload)
	_hint = Label.new()
	_toolbar.add_child(_hint)
	_update_hint()
	add_control_to_container(CONTAINER_CANVAS_EDITOR_MENU, _toolbar)
	_toolbar.visible = false

func _exit_tree() -> void:
	remove_control_from_container(CONTAINER_CANVAS_EDITOR_MENU, _toolbar)
	_toolbar.queue_free()

func _handles(object: Object) -> bool:
	return object is Node2D and object.has_method("set_cell_char") and object.has_method("_editor_reload")

func _edit(object: Object) -> void:
	_target = object as Node2D
	if _target and _target.get("rows") != null and (_target.get("rows") as PackedStringArray).is_empty():
		_target.call("_editor_reload")
	_update_hint()

func _make_visible(visible: bool) -> void:
	_toolbar.visible = visible
	if not visible:
		_painting = false

func _update_hint() -> void:
	if _hint == null:
		return
	_hint.text = "   左鍵畫、右鍵清除，畫完按「儲存 JSON」" + ("   ●未儲存" if _dirty else "")

func _forward_canvas_gui_input(event: InputEvent) -> bool:
	if _target == null or not _target.is_inside_tree():
		return false
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT:
			_painting = mb.pressed
			_erasing = mb.button_index == MOUSE_BUTTON_RIGHT
			if mb.pressed:
				_paint_at(mb.position)
			return true
		return false
	if event is InputEventMouseMotion and _painting:
		_paint_at((event as InputEventMouseMotion).position)
		return true
	return false

func _paint_at(screen_pos: Vector2) -> void:
	var xform: Transform2D = _target.get_viewport_transform() * _target.get_global_transform()
	var local: Vector2 = xform.affine_inverse() * screen_pos
	var base: Node2D = _target.get_node_or_null(_target.get("base_sprite_path")) as Node2D
	if base == null:
		return
	var cell: int = int(_target.get("cell"))
	var rel: Vector2 = local - base.position
	var cx := floori(rel.x / cell)
	var cy := floori(rel.y / cell)
	var r := int(_size.value) - 1
	var mode := _mode.get_selected_id()
	for y in range(cy - r, cy + r + 1):
		for x in range(cx - r, cx + r + 1):
			var cur: String = _target.call("get_cell_char", x, y)
			_target.call("set_cell_char", x, y, _apply(cur, mode))
	_target.queue_redraw()
	_dirty = true
	_update_hint()

func _apply(cur: String, mode: int) -> String:
	var blocked := cur == "#" or cur == "%"
	var overlay := cur == "^" or cur == "%"
	if _erasing:
		match mode:
			MODE_OVERLAY: overlay = false
			MODE_BLOCK: blocked = false
			_: blocked = false; overlay = false
	else:
		match mode:
			MODE_BLOCK: blocked = true
			MODE_OVERLAY: overlay = true
			MODE_BOTH: blocked = true; overlay = true
			MODE_ERASE: blocked = false; overlay = false
	if blocked and overlay:
		return "%"
	if blocked:
		return "#"
	if overlay:
		return "^"
	return "."

func _save() -> void:
	if _target == null:
		return
	if _target.call("save_data"):
		_dirty = false
		_update_hint()
		EditorInterface.get_resource_filesystem().scan()
