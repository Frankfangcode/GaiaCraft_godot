extends Node2D
## 遊戲內碰撞筆刷（只在編輯器 F5 / debug build 出現）。
## F1 顯示/隱藏；1 阻擋 2 遮擋 3 阻擋+遮擋 0 清除；[ ] 筆刷大小；
## 左鍵塗、右鍵清除；Ctrl+S 存回 data/maps/<場景>.json。

var active := false
var brush_char := "#"
var brush_size := 1
var _layers: Node2D
var _painting := false
var _erasing := false
var _label: Label

func _ready() -> void:
	_layers = get_parent()
	z_index = 100
	_label = Label.new()
	_label.position = Vector2(8, 8)
	_label.add_theme_color_override("font_color", Color.WHITE)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 4)
	var canvas := CanvasLayer.new()
	canvas.layer = 50
	canvas.add_child(_label)
	add_child(canvas)
	_refresh_label()

func _refresh_label() -> void:
	if not active:
		_label.text = ""
		return
	var names := {"#": "阻擋", "^": "遮擋", "%": "阻擋+遮擋", ".": "清除"}
	_label.text = "碰撞筆刷  筆刷:%s  大小:%d   [1]阻擋 [2]遮擋 [3]兩者 [0]清除  [ ]大小  Ctrl+S 儲存  F1 關閉" % [names[brush_char], brush_size]

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_F1:
				active = not active
				queue_redraw()
				_refresh_label()
				get_viewport().set_input_as_handled()
				return
		if not active:
			return
		match event.keycode:
			KEY_1: brush_char = "#"
			KEY_2: brush_char = "^"
			KEY_3: brush_char = "%"
			KEY_0: brush_char = "."
			KEY_BRACKETLEFT: brush_size = maxi(1, brush_size - 1)
			KEY_BRACKETRIGHT: brush_size = mini(8, brush_size + 1)
			KEY_S:
				if event.ctrl_pressed or event.meta_pressed:
					_layers.save_data()
		_refresh_label()
		get_viewport().set_input_as_handled()
		return
	if not active:
		return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_painting = event.pressed
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_erasing = event.pressed
		if event.pressed:
			_paint_at(get_global_mouse_position())
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and (_painting or _erasing):
		_paint_at(get_global_mouse_position())

func _paint_at(world_pos: Vector2) -> void:
	var c: Vector2i = _layers.world_to_cell(world_pos)
	var ch := "." if _erasing else brush_char
	var r := brush_size - 1
	for y in range(c.y - r, c.y + r + 1):
		for x in range(c.x - r, c.x + r + 1):
			_layers.set_cell_char(x, y, ch)
	_layers.rebuild()
	queue_redraw()

func _process(_delta: float) -> void:
	if active:
		queue_redraw()

func _draw() -> void:
	if not active:
		return
	var cell: int = _layers.cell
	var cam := get_viewport().get_camera_2d()
	var view_rect := Rect2(Vector2.ZERO, Vector2(_layers.grid_w * cell, _layers.grid_h * cell))
	if cam:
		var half := get_viewport_rect().size / cam.zoom * 0.5
		view_rect = Rect2(cam.get_screen_center_position() - half, half * 2).grow(cell)
	var x0 := maxi(0, floori(view_rect.position.x / cell))
	var y0 := maxi(0, floori(view_rect.position.y / cell))
	var x1 := mini(_layers.grid_w, ceili(view_rect.end.x / cell))
	var y1 := mini(_layers.grid_h, ceili(view_rect.end.y / cell))
	for y in range(y0, y1):
		for x in range(x0, x1):
			var ch: String = _layers.get_cell_char(x, y)
			var color := Color.TRANSPARENT
			match ch:
				"#": color = Color(1, 0.2, 0.2, 0.35)
				"^": color = Color(0.2, 0.6, 1, 0.35)
				"%": color = Color(1, 0.4, 1, 0.35)
			if color.a > 0:
				draw_rect(Rect2(x * cell, y * cell, cell, cell), color)
	var m: Vector2i = _layers.world_to_cell(get_global_mouse_position())
	var r := brush_size - 1
	draw_rect(Rect2((m.x - r) * cell, (m.y - r) * cell, brush_size * cell, brush_size * cell), Color.YELLOW, false, 2.0)
