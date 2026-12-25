extends Control
## 探險手冊裡的地圖：整張永安縮小，畫上地名與標記。點標記會顯示名字，點地名可以選那個地方。

signal picked(text: String)
signal place_picked(id: String)

var texture: Texture2D
var origin := Vector2.ZERO
var marks: Array = []       # [{pos: Vector2(世界座標), kind: player/npc/todo, name: String}]
var places: Array = []      # [{id, pos: 世界座標, name, label: 平常就寫出名字, been: 走過了沒}]
var cells := Vector2.ONE    # 地圖有幾格
var chosen := ""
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
	return r.position + cell * (r.size / cells)

func _draw() -> void:
	if texture == null:
		return
	var r := _rect()
	draw_rect(r.grow(3), Color("d8c69d"))
	draw_texture_rect(texture, r, false)
	var font := get_theme_default_font()
	var fs := int(clampf(r.size.y / 26.0, 10.0, 18.0)) - (2 if Language.locale == "en" else 0)
	for place in places:
		var p := _to_map(place.pos)
		var on: bool = place.id == chosen
		var tip := 7.0 if on else (5.6 if place.been else 4.6)
		var gem := PackedVector2Array([p + Vector2(0, -tip), p + Vector2(tip, 0), p + Vector2(0, tip), p + Vector2(-tip, 0)])
		draw_colored_polygon(gem, Color("ffc23d") if place.been else Color(0.86, 0.90, 0.86, 0.75))
		gem.append(gem[0])
		draw_polyline(gem, Color(0.12, 0.18, 0.16, 0.9), 1.2, true)
	var used: Array[Rect2] = []
	for pass_on in [true, false]:      # 選到的地名先寫，其他的不要疊上去
		for place in places:
			var on: bool = place.id == chosen
			if on != pass_on or not (on or place.label):
				continue
			var text := Language.text(place.name)
			var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var at := _to_map(place.pos) + Vector2(-w * 0.5, -7.0)
			at.x = clampf(at.x, r.position.x + 2, r.end.x - w - 2)
			at.y = maxf(at.y, r.position.y + fs)
			var box := Rect2(at - Vector2(0, fs), Vector2(w, fs + 2))
			var clash := false
			for u in used:
				clash = clash or u.intersects(box)
			if clash:
				at.y += fs + 14.0
				box.position.y += fs + 14.0
				clash = false
				for u in used:
					clash = clash or u.intersects(box)
				if clash:
					continue
			used.append(box)
			draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, Color(0.06, 0.14, 0.12, 0.85))
			draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("ffe9a8") if on else Color("fff6dc"))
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
	var press := false
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		pos = event.position
		press = true
	elif event is InputEventMouseMotion:
		pos = event.position
	if pos == Vector2.INF:
		return
	if press:
		var hit := place_at(pos)
		if not hit.is_empty():
			chosen = hit
			place_picked.emit(hit)
			return
	var best := ""
	var best_d := 14.0
	for m in marks:
		var d := _to_map(m.pos).distance_to(pos)
		if d < best_d:
			best_d = d
			best = Language.text(str(m.name))
	if not best.is_empty() and (press or chosen.is_empty()):
		picked.emit(best)

## 點到哪個地名（名字寫在標記上面，所以往上多給一點範圍）
func place_at(pos: Vector2) -> String:
	var best := ""
	var best_d := 24.0
	for place in places:
		var p := _to_map(place.pos)
		var d := minf(p.distance_to(pos), (p + Vector2(0, -12)).distance_to(pos))
		if d < best_d:
			best_d = d
			best = place.id
	return best
