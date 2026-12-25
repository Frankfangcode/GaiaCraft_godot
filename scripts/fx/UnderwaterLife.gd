extends Node2D
## 沉村裡的動靜：一群群小魚、從瓦礫縫冒上來的氣泡、玩家的呼吸。全部用程式畫，不擋路。
## Atmosphere 進水底場景時建立。

const PX := 2.0
const FISH := [[Color("cfe9e2"), Color("7fb7b8")], [Color("f0d58a"), Color("c08a4a")], [Color("a8d8e8"), Color("5a8fae")]]

var _layer: CanvasLayer
var _mat: ShaderMaterial
var _schools: Array = []
var _bubbles: Array = []
var _vents: Array = []
var _player: Node2D
var _ghost: Sprite2D
var _t := 0.0
var _breath := 1.0
var _rng := RandomNumberGenerator.new()
var _bounds := Rect2(80, 260, 1490, 480)

func _ready() -> void:
	z_index = 8
	z_as_relative = false
	_rng.randomize()
	_layer = CanvasLayer.new()
	_layer.layer = 1
	add_child(_layer)
	var rect := ColorRect.new()
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://scripts/fx/underwater.gdshader")
	rect.material = _mat
	_layer.add_child(rect)
	for i in range(9):
		_vents.append({"pos": Vector2(_rng.randf_range(_bounds.position.x, _bounds.end.x), _rng.randf_range(_bounds.position.y, _bounds.end.y)), "wait": _rng.randf_range(0.0, 5.0)})
	for i in range(5):
		_schools.append(_new_school(true))
	var ghost := get_parent().get_node_or_null("Ghost_Shadow")
	if ghost:
		_ghost = ghost.get_node_or_null("Sprite2D") as Sprite2D
	RenderingServer.frame_pre_draw.connect(_pre_draw)

func _new_school(anywhere: bool) -> Dictionary:
	var dir := 1.0 if _rng.randf() < 0.5 else -1.0
	var x := _rng.randf_range(_bounds.position.x, _bounds.end.x) if anywhere else (_bounds.position.x - 120.0 if dir > 0 else _bounds.end.x + 120.0)
	var members: Array = []
	for i in range(_rng.randi_range(4, 9)):
		members.append({"off": Vector2(_rng.randf_range(-46, 46), _rng.randf_range(-24, 24)), "ph": _rng.randf() * TAU, "push": Vector2.ZERO})
	return {"pos": Vector2(x, _rng.randf_range(_bounds.position.y, _bounds.end.y)), "dir": dir, "speed": _rng.randf_range(18, 34), "col": FISH[_rng.randi() % FISH.size()], "fish": members, "ph": _rng.randf() * TAU}

func _process(delta: float) -> void:
	_t += delta
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node2D
	for i in range(_schools.size()):
		var s: Dictionary = _schools[i]
		s.pos += Vector2(s.dir * s.speed, sin(_t * 0.5 + s.ph) * 7.0) * delta
		for f in s.fish:
			if is_instance_valid(_player):
				var away: Vector2 = s.pos + f.off + f.push - _player.global_position
				if away.length() < 58.0:
					f.push += away.normalized() * 150.0 * delta
			f.push = f.push.lerp(Vector2.ZERO, delta * 0.9)
		if s.pos.x < _bounds.position.x - 180.0 or s.pos.x > _bounds.end.x + 180.0:
			_schools[i] = _new_school(false)
	for v in _vents:
		v.wait -= delta
		if v.wait <= 0.0:
			v.wait = _rng.randf_range(2.5, 7.0)
			for i in range(_rng.randi_range(2, 5)):
				_bubbles.append({"pos": v.pos + Vector2(_rng.randf_range(-5, 5), i * 9.0), "life": _rng.randf_range(2.0, 3.4), "ph": _rng.randf() * TAU, "big": _rng.randf() < 0.4})
	_breath -= delta
	if _breath <= 0.0 and is_instance_valid(_player):
		_breath = _rng.randf_range(2.2, 3.4)
		for i in range(3):
			_bubbles.append({"pos": _player.global_position + Vector2(5 + i * 2, -26 + i * 7), "life": 1.8, "ph": _rng.randf() * TAU, "big": i == 1})
	for b in _bubbles.duplicate():
		b.life -= delta
		b.pos += Vector2(sin(_t * 4.0 + b.ph) * 8.0, -30.0) * delta
		if b.life <= 0.0:
			_bubbles.erase(b)
	if is_instance_valid(_ghost):
		_ghost.modulate = Color(0.78, 1.0, 1.0, 0.52 + 0.14 * sin(_t * 1.3))
	queue_redraw()

func _pre_draw() -> void:
	var vp := get_viewport()
	if vp == null:
		return
	var inv := vp.get_canvas_transform().affine_inverse()
	_mat.set_shader_parameter("world_origin", inv.origin)
	_mat.set_shader_parameter("world_scale", inv.get_scale())
	_mat.set_shader_parameter("viewport_px", vp.get_visible_rect().size)
	if is_instance_valid(_player):
		_mat.set_shader_parameter("lamp", _player.global_position + Vector2(0, -12))

func _px(p: Vector2, x: float, y: float, w: float, h: float, c: Color) -> void:
	draw_rect(Rect2(p + Vector2(x, y) * PX, Vector2(w, h) * PX), c)

func _draw() -> void:
	for s in _schools:
		for f in s.fish:
			var p: Vector2 = (s.pos + f.off + f.push + Vector2(0, sin(_t * 1.8 + f.ph) * 3.0)).snapped(Vector2(PX, PX))
			var d: float = s.dir
			var body: Color = s.col[0]
			var back: Color = s.col[1]
			_px(p, -2, 0, 5, 1, body)
			_px(p, -1, -1, 3, 1, back)
			_px(p, 1 if d > 0 else -1, 0, 1, 1, Color("20343c"))
			var tail := -3.0 if d > 0 else 3.0
			var wag := 1.0 if sin(_t * 10.0 + f.ph) > 0.0 else -1.0
			_px(p, tail, 0, 1, 1, back)
			_px(p, tail + (-1.0 if d > 0 else 1.0), wag, 1, 1, back)
			_px(p, -2, 6, 4, 1, Color(0.0, 0.1, 0.12, 0.18))
	for b in _bubbles:
		var a := clampf(b.life, 0.0, 1.0) * 0.8
		var q: Vector2 = b.pos.snapped(Vector2(PX, PX))
		if b.big:
			_px(q, 0, -1, 2, 1, Color(0.85, 1, 1, a))
			_px(q, 0, 2, 2, 1, Color(0.6, 0.9, 0.95, a))
			_px(q, -1, 0, 1, 2, Color(0.75, 1, 1, a))
			_px(q, 2, 0, 1, 2, Color(0.6, 0.9, 0.95, a))
		else:
			_px(q, 0, 0, 1, 1, Color(0.85, 1, 1, a))
