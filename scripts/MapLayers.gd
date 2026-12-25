@tool
extends Node2D
## 手繪地圖的資料層：底圖沿用原始 JPEG，碰撞與「畫在玩家上方」的遮擋層來自
## res://data/maps/<場景名>.json（16px 格子，字元 . 可走、# 阻擋、^ 遮擋、% 阻擋+遮擋）。
##
## 遮擋層不需要第二張美術檔：複製底圖 Sprite2D，用 shader 只顯示 ^/% 格子，
## 放在玩家的 z_index 之上，樹冠與屋頂就會蓋過角色。

@export var base_sprite_path: NodePath = NodePath("../MapBackground")
@export var data_path: String = ""            # 空白 = res://data/maps/<場景根節點名>.json
@export var overlay_z_index: int = 1
@export var enable_debug_painter: bool = true
## 編輯器裡把碰撞格畫出來（紅＝阻擋、藍點＝遮擋）。只在編輯器顯示，遊戲執行時不畫。
@export var editor_show_grid: bool = true:
	set(v):
		editor_show_grid = v
		if Engine.is_editor_hint():
			_editor_reload()
## 改過 JSON 後，勾一下這個重新讀取（會自動彈回）。
@export var editor_reload: bool = false:
	set(v):
		if v and Engine.is_editor_hint():
			_editor_reload()

const CHAR_FREE := "."
const CHAR_BLOCK := "#"
const CHAR_OVERLAY := "^"
const CHAR_BOTH := "%"

var cell: int = 16
var grid_w: int = 0
var grid_h: int = 0
var rows: PackedStringArray = PackedStringArray()

var _base: Sprite2D
var _body: StaticBody2D
var _overlay: Sprite2D
var _mask_image: Image
var _mask_tex: ImageTexture

func _ready() -> void:
	if Engine.is_editor_hint():
		_editor_reload()
		return
	_base = get_node_or_null(base_sprite_path) as Sprite2D
	if _base == null:
		push_error("MapLayers: 找不到底圖 Sprite2D：%s" % base_sprite_path)
		return
	if data_path.is_empty():
		data_path = "res://data/maps/%s.json" % get_parent().name
	if not _load_data():
		return
	_build_collision()
	_build_overlay()
	if enable_debug_painter and OS.is_debug_build():
		var painter_script := load("res://scripts/MapPainter.gd")
		if painter_script:
			var painter := Node2D.new()
			painter.name = "MapPainter"
			painter.set_script(painter_script)
			add_child(painter)

func _load_data() -> bool:
	if not FileAccess.file_exists(data_path):
		push_warning("MapLayers: 沒有碰撞資料 %s，地圖將沒有碰撞。" % data_path)
		return false
	var text := FileAccess.get_file_as_string(data_path)
	var data = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY or not data.has("rows"):
		push_error("MapLayers: %s 格式錯誤" % data_path)
		return false
	cell = int(data.get("cell", 16))
	grid_w = int(data.get("w", 0))
	grid_h = int(data.get("h", 0))
	rows = PackedStringArray(data["rows"])
	if grid_h == 0:
		grid_h = rows.size()
	if grid_w == 0 and grid_h > 0:
		grid_w = rows[0].length()
	return true

func is_blocked(cx: int, cy: int) -> bool:
	if cx < 0 or cy < 0 or cy >= rows.size() or cx >= rows[cy].length():
		return true
	var c := rows[cy][cx]
	return c == CHAR_BLOCK or c == CHAR_BOTH

func is_overlay(cx: int, cy: int) -> bool:
	if cx < 0 or cy < 0 or cy >= rows.size() or cx >= rows[cy].length():
		return false
	var c := rows[cy][cx]
	return c == CHAR_OVERLAY or c == CHAR_BOTH

func get_cell_char(cx: int, cy: int) -> String:
	if cx < 0 or cy < 0 or cy >= rows.size() or cx >= rows[cy].length():
		return CHAR_BLOCK
	return rows[cy][cx]

func set_cell_char(cx: int, cy: int, ch: String) -> void:
	if cx < 0 or cy < 0 or cy >= rows.size() or cx >= rows[cy].length():
		return
	var row := rows[cy]
	rows[cy] = row.substr(0, cx) + ch + row.substr(cx + 1)

## 世界座標 → 格子座標（底圖左上角為原點）。
func world_to_cell(world_pos: Vector2) -> Vector2i:
	var local := world_pos - _base.global_position
	return Vector2i(floori(local.x / cell), floori(local.y / cell))

func rebuild() -> void:
	_build_collision()
	if _overlay == null and _has_overlay_cells():
		_build_overlay()
	else:
		_update_mask()

func _has_overlay_cells() -> bool:
	for row in rows:
		if row.contains(CHAR_OVERLAY) or row.contains(CHAR_BOTH):
			return true
	return false

func save_data() -> bool:
	var data := {
		"cell": cell,
		"w": grid_w,
		"h": grid_h,
		"legend": {".": "free", "#": "blocked", "^": "overlay", "%": "blocked+overlay"},
		"rows": Array(rows),
	}
	var path := data_path
	if not OS.has_feature("editor"):
		path = "user://%s" % data_path.get_file()
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_error("MapLayers: 無法寫入 %s" % path)
		return false
	f.store_string(JSON.stringify(data))
	f.close()
	print("MapLayers: 已儲存 ", path)
	return true

# --- 碰撞：把阻擋格子合併成矩形，掛在一個 StaticBody2D 下 -------------------

func _build_collision() -> void:
	if _body:
		_body.queue_free()
	_body = StaticBody2D.new()
	_body.name = "Collision"
	_body.collision_layer = 1
	_body.collision_mask = 0
	add_child(_body)

	# 貪婪合併：先橫向找連續段，再往下延伸相同段。
	var used := {}
	var rect_count := 0
	for y in range(grid_h):
		var x := 0
		while x < grid_w:
			if not is_blocked(x, y) or used.has(Vector2i(x, y)):
				x += 1
				continue
			var x2 := x
			while x2 + 1 < grid_w and is_blocked(x2 + 1, y) and not used.has(Vector2i(x2 + 1, y)):
				x2 += 1
			var y2 := y
			while y2 + 1 < grid_h and _row_run_blocked(x, x2, y2 + 1, used):
				y2 += 1
			for yy in range(y, y2 + 1):
				for xx in range(x, x2 + 1):
					used[Vector2i(xx, yy)] = true
			var shape := CollisionShape2D.new()
			var rect := RectangleShape2D.new()
			rect.size = Vector2((x2 - x + 1) * cell, (y2 - y + 1) * cell)
			shape.shape = rect
			shape.position = _base.position + Vector2(x * cell, y * cell) + rect.size * 0.5
			_body.add_child(shape)
			rect_count += 1
			x = x2 + 1

func _row_run_blocked(x1: int, x2: int, y: int, used: Dictionary) -> bool:
	for xx in range(x1, x2 + 1):
		if not is_blocked(xx, y) or used.has(Vector2i(xx, y)):
			return false
	return true

# --- 遮擋層：同一張底圖 + 遮罩 shader --------------------------------------------

const OVERLAY_SHADER := """
shader_type canvas_item;
uniform sampler2D mask_tex : filter_nearest, repeat_disable;
uniform vec2 grid_size = vec2(1.0, 1.0);
uniform float cell_tex_px = 1.0;

void fragment() {
	vec2 tex_px = UV / TEXTURE_PIXEL_SIZE;
	vec2 cell_pos = floor(tex_px / cell_tex_px);
	vec2 mask_uv = (cell_pos + vec2(0.5)) / grid_size;
	float m = texture(mask_tex, mask_uv).r;
	if (m < 0.5) {
		discard;
	}
	COLOR = texture(TEXTURE, UV) * COLOR;
}
"""

func _build_overlay() -> void:
	if _overlay:
		_overlay.queue_free()
		_overlay = null
	# 圖塊地圖沒有遮擋格（樹冠靠 y 排序），就不要多畫一張整張地圖。
	if not _has_overlay_cells():
		return
	_mask_image = Image.create(grid_w, grid_h, false, Image.FORMAT_R8)
	_mask_tex = ImageTexture.create_from_image(_mask_image)
	_update_mask()

	var shader := Shader.new()
	shader.code = OVERLAY_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("mask_tex", _mask_tex)
	mat.set_shader_parameter("grid_size", Vector2(grid_w, grid_h))
	mat.set_shader_parameter("cell_tex_px", float(cell) / _base.scale.x)

	_overlay = Sprite2D.new()
	_overlay.name = "Overlay"
	_overlay.texture = _base.texture
	_overlay.centered = _base.centered
	_overlay.offset = _base.offset
	_overlay.position = _base.position
	_overlay.scale = _base.scale
	_overlay.texture_filter = _base.texture_filter
	_overlay.z_index = overlay_z_index
	_overlay.material = mat
	add_child(_overlay)

func _update_mask() -> void:
	if _mask_image == null:
		return
	for y in range(grid_h):
		for x in range(grid_w):
			_mask_image.set_pixel(x, y, Color.WHITE if is_overlay(x, y) else Color.BLACK)
	_mask_tex.update(_mask_image)

# --- 編輯器預覽：把格子畫在場景視圖上（不建碰撞、不建遮擋層） -------------------

func _editor_reload() -> void:
	_base = get_node_or_null(base_sprite_path) as Sprite2D
	var path := data_path
	if path.is_empty() and get_parent():
		path = "res://data/maps/%s.json" % get_parent().name
	data_path = path
	rows = PackedStringArray()
	if _base and FileAccess.file_exists(path):
		var data = JSON.parse_string(FileAccess.get_file_as_string(path))
		if typeof(data) == TYPE_DICTIONARY and data.has("rows"):
			cell = int(data.get("cell", 16))
			rows = PackedStringArray(data["rows"])
			grid_h = rows.size()
			grid_w = rows[0].length() if grid_h > 0 else 0
	queue_redraw()

func _draw() -> void:
	if not Engine.is_editor_hint() or not editor_show_grid or _base == null or rows.is_empty():
		return
	var origin: Vector2 = _base.position
	var blocked := Color(1.0, 0.15, 0.15, 0.35)
	var overlay := Color(0.2, 0.5, 1.0, 0.9)
	for y in range(grid_h):
		var row := rows[y]
		var x := 0
		while x < grid_w:
			var c := row[x]
			if c == CHAR_BLOCK or c == CHAR_BOTH:
				var x2 := x
				while x2 + 1 < grid_w and (row[x2 + 1] == CHAR_BLOCK or row[x2 + 1] == CHAR_BOTH):
					x2 += 1
				draw_rect(Rect2(origin + Vector2(x * cell, y * cell), Vector2((x2 - x + 1) * cell, cell)), blocked, true)
				x = x2 + 1
			else:
				x += 1
	for y in range(grid_h):
		for x in range(grid_w):
			var c := rows[y][x]
			if c == CHAR_OVERLAY or c == CHAR_BOTH:
				draw_rect(Rect2(origin + Vector2(x * cell + 5, y * cell + 5), Vector2(6, 6)), overlay, true)
