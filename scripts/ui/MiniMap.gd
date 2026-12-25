extends Control
## 探險手冊裡的小地圖：一格地圖＝一個像素，放大後畫上標記。點標記會顯示名字。

signal picked(text: String)

var texture: Texture2D
var origin := Vector2.ZERO
var marks: Array = []       # [{pos: Vector2(世界座標), kind: player/npc/todo, name: String}]
var places: Array = []      # [[世界座標, 地名]]
var _t := 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_process(true)
	process_mode = Node.PROCESS_MODE_ALWAYS

func _process(delta: float) -> void:
	_t += delta
	queue_redraw()

func _rect() -> Rect2:
	if texture == null:
		return Rect2()
	var ts := texture.get_size()
	var k := minf(size.x / ts.x, size.y / ts.y)
	var draw_size := ts * k
	return Rect2((size - draw_size) * 0.5, draw_size)

func _to_map(world: Vector2) -> Vector2:
	var r := _rect()
	var cell := (world - origin) / 32.0
	return r.position + cell * (r.size.x / texture.get_size().x)

func _draw() -> void:
	if texture == null:
		return
	var r := _rect()
	draw_rect(r.grow(3), Color("d8c69d"))
	draw_texture_rect(texture, r, false)
	var font := get_theme_default_font()
	var fs := int(clampf(r.size.y / 26.0, 10.0, 18.0)) - (2 if Language.locale == "en" else 0)
	for place in places:
		var text := Language.text(place[1])
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var at := _to_map(place[0]) - Vector2(w * 0.5, 0)
		at.x = clampf(at.x, r.position.x + 2, r.end.x - w - 2)
		draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0.1, 0.2, 0.18, 0.75))
		draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("fff6dc"))
	for m in marks:
		var p := _to_map(m.pos)
		match m.kind:
			"player":
				var pulse := 4.0 + 1.5 * sin(_t * 5.0)
				draw_circle(p, pulse + 2.0, Color(1, 1, 1, 0.9))
				draw_circle(p, pulse, Color("2f9e5b"))
			"npc":
				draw_circle(p, 4.5, Color(0.15, 0.2, 0.2, 0.8))
				draw_circle(p, 3.2, Color("ffd766"))
			_:
				draw_circle(p, 3.0, Color(0.15, 0.2, 0.2, 0.7))
				draw_circle(p, 1.9, Color("fffbe9"))

func _gui_input(event: InputEvent) -> void:
	var pos := Vector2.INF
	if event is InputEventMouseButton and event.pressed:
		pos = event.position
	elif event is InputEventMouseMotion:
		pos = event.position
	if pos == Vector2.INF:
		return
	var best := ""
	var best_d := 14.0
	for m in marks:
		var d := _to_map(m.pos).distance_to(pos)
		if d < best_d:
			best_d = d
			best = Language.text(str(m.name))
	if not best.is_empty():
		picked.emit(best)
