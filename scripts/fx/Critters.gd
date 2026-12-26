extends Node2D
## 小生物與飄落物——全部用程式畫（一格＝一個美術像素），不帶素材、不擋路、不影響任務。
##   白天：草地上的蝴蝶、水邊的蜻蜓、偶爾飛過的鳥、樹林邊的落葉、湖面的魚躍水紋
##   夜裡：螢火蟲；石頭土地公旁的紅色火光（長輩說：紅色的火是土地公火，是好的）；
##         走在馬路上時，後面遠遠跟著的綠色火光（綠色的火是鬼火）
## Atmosphere 進場景時建立這個節點，並把疊在夜色之上的發光層交給 glow_layer。

const PX := 2.0
const BUTTERFLY_COLORS := [Color("fff6dc"), Color("f4d66a"), Color("f2a65a"), Color("9fd0f0"), Color("f3b0c8")]

var enabled := true
var glow_layer: CanvasLayer
var _player: Node2D
var _cam: Camera2D
var _glow: Node2D
var _t := 0.0
var _butterflies: Array = []
var _dragonflies: Array = []
var _fireflies: Array = []
var _leaves: Array = []
var _birds: Array = []
var _ripples: Array = []
var _shrine_fires: Array = []
var _ghost := {"on": false, "pos": Vector2.ZERO, "a": 0.0}
var _bird_wait := 9.0
var _ripple_wait := 2.0
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	z_index = 8
	z_as_relative = false
	_rng.randomize()
	_glow = Node2D.new()
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_glow.material = add
	_glow.draw.connect(_draw_glow)
	if glow_layer:
		glow_layer.add_child(_glow)
	else:
		add_child(_glow)
	for l in Atmosphere._static_lights:
		if l.kind == "tudigong" or l.kind == "shrine":
			_shrine_fires.append({"pos": l.pos + Vector2(0, -6), "ph": _rng.randf() * TAU})

func _exit_tree() -> void:
	if is_instance_valid(_glow):
		_glow.queue_free()

func _view() -> Rect2:
	var vp := get_viewport()
	var inv := vp.get_canvas_transform().affine_inverse()
	return Rect2(inv.origin, vp.get_visible_rect().size * inv.get_scale())

func _spot(view: Rect2, kinds: String, margin: float = 120.0, tries: int = 10) -> Vector2:
	for i in range(tries):
		var p := Vector2(_rng.randf_range(view.position.x - margin, view.end.x + margin), _rng.randf_range(view.position.y - margin, view.end.y + margin))
		var s := Atmosphere.surface_at(p)
		if not s.is_empty() and kinds.contains(s):
			return p
	return Vector2.INF

func _process(delta: float) -> void:
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node2D
		if _player == null:
			return
	visible = enabled
	_glow.visible = enabled
	if not enabled:
		return
	_t += delta
	var view := _view()
	var day: float = Atmosphere._state.daylight
	var night: float = Atmosphere._state.lights
	_step_butterflies(delta, view, day)
	_step_dragonflies(delta, view, day)
	_step_fireflies(delta, view, night)
	_step_leaves(delta, view, day)
	_step_birds(delta, view, day)
	_step_ripples(delta, view)
	_step_ghost(delta, night)
	queue_redraw()
	_glow.queue_redraw()

# ---------------------------------------------------------------- 蝴蝶
func _step_butterflies(delta: float, view: Rect2, day: float) -> void:
	var want := 7 if day > 0.55 else 0
	while _butterflies.size() < want:
		var p := _spot(view, "gt", 60.0)
		if p == Vector2.INF:
			break
		_butterflies.append({"pos": p, "goal": p, "wait": 0.0, "col": BUTTERFLY_COLORS[_rng.randi() % BUTTERFLY_COLORS.size()], "ph": _rng.randf() * TAU, "h": _rng.randf_range(8.0, 18.0)})
	var far := view.grow(260.0)
	for b in _butterflies.duplicate():
		if not far.has_point(b.pos) or (want == 0 and _rng.randf() < delta * 0.8):
			_butterflies.erase(b)
			continue
		b.wait -= delta
		if b.wait <= 0.0 or b.pos.distance_to(b.goal) < 6.0:
			b.goal = b.pos + Vector2(_rng.randf_range(-70, 70), _rng.randf_range(-50, 50))
			b.wait = _rng.randf_range(1.2, 3.5)
		# 玩家走近就飛開
		var away: Vector2 = b.pos - _player.global_position
		if away.length() < 40.0:
			b.goal = b.pos + away.normalized() * 80.0
		var dir: Vector2 = (b.goal - b.pos)
		if dir.length() > 1.0:
			b.pos += dir.normalized() * 34.0 * delta
		b.pos += Vector2(sin(_t * 9.0 + b.ph), cos(_t * 7.0 + b.ph * 1.3)) * 14.0 * delta

# ---------------------------------------------------------------- 蜻蜓（水邊）
func _step_dragonflies(delta: float, view: Rect2, day: float) -> void:
	var want := 3 if day > 0.6 else 0
	while _dragonflies.size() < want:
		var p := _spot(view, "sw", 40.0, 6)
		if p == Vector2.INF:
			break
		_dragonflies.append({"pos": p, "goal": p, "wait": 0.5, "ph": _rng.randf() * TAU})
	var far := view.grow(260.0)
	for d in _dragonflies.duplicate():
		if not far.has_point(d.pos) or want == 0:
			_dragonflies.erase(d)
			continue
		d.wait -= delta
		if d.wait <= 0.0:
			var g: Vector2 = d.pos + Vector2(_rng.randf_range(-90, 90), _rng.randf_range(-60, 60))
			if "sw".contains(Atmosphere.surface_at(g)) and not Atmosphere.surface_at(g).is_empty():
				d.goal = g
			d.wait = _rng.randf_range(0.5, 1.8)
		d.pos = d.pos.move_toward(d.goal, 150.0 * delta)

# ---------------------------------------------------------------- 螢火蟲
func _step_fireflies(delta: float, view: Rect2, night: float) -> void:
	var want := int(26 * clampf((night - 0.45) / 0.5, 0.0, 1.0))
	while _fireflies.size() < want:
		var p := _spot(view, "gfst", 140.0)
		if p == Vector2.INF:
			break
		_fireflies.append({"pos": p, "vel": Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(5, 13), "ph": _rng.randf() * TAU, "rate": _rng.randf_range(0.8, 1.7)})
	var far := view.grow(300.0)
	for f in _fireflies.duplicate():
		if not far.has_point(f.pos) or _fireflies.size() > want:
			_fireflies.erase(f)
			continue
		f.vel = f.vel.rotated(sin(_t * 0.7 + f.ph) * delta * 1.4)
		f.pos += f.vel * delta + Vector2(0, sin(_t * 1.9 + f.ph) * 4.0 * delta)

# ---------------------------------------------------------------- 落葉
func _step_leaves(delta: float, view: Rect2, day: float) -> void:
	var want := 6 if day > 0.3 else 2
	while _leaves.size() < want:
		var p := _spot(view, "f", 80.0, 5)
		if p == Vector2.INF:
			break
		_leaves.append({"pos": p + Vector2(0, -40), "life": _rng.randf_range(3.5, 6.0), "ph": _rng.randf() * TAU, "col": [Color("7fb45a"), Color("c8a24a"), Color("d9793f"), Color("5d9a58")][_rng.randi() % 4]})
	for l in _leaves.duplicate():
		l.life -= delta
		if l.life <= 0.0:
			_leaves.erase(l)
			continue
		l.pos += Vector2(14.0 + sin(_t * 2.3 + l.ph) * 16.0, 17.0) * delta

# ---------------------------------------------------------------- 飛鳥
func _step_birds(delta: float, view: Rect2, day: float) -> void:
	_bird_wait -= delta
	if _bird_wait <= 0.0 and day > 0.4 and _birds.is_empty():
		_bird_wait = _rng.randf_range(18.0, 36.0)
		var left := _rng.randf() < 0.5
		var y := _rng.randf_range(view.position.y + 30.0, view.end.y - 120.0)
		var n := _rng.randi_range(3, 6)
		for i in range(n):
			var off := Vector2(-(i * 16.0 + _rng.randf_range(0, 6)) * (1.0 if left else -1.0), absf(i - n * 0.4) * 9.0 + _rng.randf_range(-3, 3))
			_birds.append({"pos": Vector2(view.position.x - 30.0 if left else view.end.x + 30.0, y) + off, "dir": 1.0 if left else -1.0, "ph": _rng.randf() * TAU})
	for b in _birds.duplicate():
		b.pos += Vector2(96.0 * b.dir, -9.0) * delta
		if b.pos.x < view.position.x - 200.0 or b.pos.x > view.end.x + 200.0:
			_birds.erase(b)

# ---------------------------------------------------------------- 魚躍水紋
func _step_ripples(delta: float, view: Rect2) -> void:
	_ripple_wait -= delta
	if _ripple_wait <= 0.0:
		_ripple_wait = _rng.randf_range(1.6, 4.5)
		var p := _spot(view, "w", 0.0, 8)
		if p != Vector2.INF:
			_ripples.append({"pos": p.snapped(Vector2(PX, PX)), "age": 0.0})
	for r in _ripples.duplicate():
		r.age += delta
		if r.age > 1.8:
			_ripples.erase(r)

# ---------------------------------------------------------------- 馬路上的綠色火光
func _step_ghost(delta: float, night: float) -> void:
	var on_road := night > 0.8 and Atmosphere.surface_at(_player.global_position) == "r"
	if on_road and not _ghost.on:
		_ghost.on = true
		_ghost.pos = _player.global_position + Vector2(-230.0, -6.0)
	if not on_road:
		_ghost.on = false
	_ghost.a = move_toward(_ghost.a, 1.0 if _ghost.on else 0.0, delta * 0.7)
	if _ghost.a > 0.0:
		# 遠遠跟著，玩家回頭走近牠就退
		var want: Vector2 = _player.global_position + Vector2(-190.0, -6.0)
		if _player.get("facing") == Vector2.LEFT:
			want = _player.global_position + Vector2(-300.0, -6.0)
		_ghost.pos = _ghost.pos.lerp(want, delta * 0.9)
		if _ghost.a > 0.6 and SaveGame.session_active and not QuestManager.flag("stamp_green_fire") \
				and not DialogueManager.is_active and not SceneChanger.is_transitioning and not Finale.playing and not get_tree().paused \
				and not (is_instance_valid(_player.get("navigator")) and _player.navigator.active):
			Passport.award("green_fire")
			DialogueManager.say("（遠遠的，有一點綠色的光跟在後面。）\n長輩說：綠色的火是鬼火，紅色的火是土地公火，是好的。\n以前晚上的北宜公路沒有路燈，綠色的火會跟在車子後面跑，遇到對向來車又折回去。\n不是螢火蟲——到底是什麼，長輩自己也說不準。")

func _rect(p: Vector2, w: float, h: float, c: Color) -> void:
	draw_rect(Rect2(p.snapped(Vector2(PX, PX)), Vector2(w, h) * PX), c)

func _draw() -> void:
	if not enabled:
		return
	for b in _butterflies:
		var flap := sin(_t * 20.0 + b.ph) > 0.0
		var p: Vector2 = b.pos + Vector2(0, -b.h)
		draw_rect(Rect2((b.pos + Vector2(0, 2)).snapped(Vector2(PX, PX)), Vector2(PX * 2, PX)), Color(0, 0.1, 0.05, 0.22))
		_rect(p, 1, 1, Color("3a3a50"))
		if flap:
			_rect(p + Vector2(-PX, -PX), 1, 2, b.col)
			_rect(p + Vector2(PX, -PX), 1, 2, b.col)
		else:
			_rect(p + Vector2(-PX * 2, 0), 2, 1, b.col)
			_rect(p + Vector2(PX, 0), 2, 1, b.col)
	for d in _dragonflies:
		var p2: Vector2 = d.pos + Vector2(0, -12)
		_rect(p2, 3, 1, Color("2f6f8a"))
		if sin(_t * 40.0 + d.ph) > 0.0:
			_rect(p2 + Vector2(PX, -PX), 1, 1, Color(0.9, 1.0, 1.0, 0.7))
			_rect(p2 + Vector2(PX, PX), 1, 1, Color(0.9, 1.0, 1.0, 0.7))
	for l in _leaves:
		var c: Color = l.col
		c.a = clampf(l.life, 0.0, 1.0)
		_rect(l.pos, 2 if sin(_t * 5.0 + l.ph) > 0.0 else 1, 1, c)
	for b in _birds:
		var up := sin(_t * 9.0 + b.ph) > 0.0
		var c2 := Color(0.16, 0.2, 0.26, 0.85)
		_rect(b.pos, 1, 1, c2)
		_rect(b.pos + Vector2(-PX, -PX if up else PX), 1, 1, c2)
		_rect(b.pos + Vector2(PX, -PX if up else PX), 1, 1, c2)
		_rect(b.pos + Vector2(-PX * 2, (-PX if up else PX) * 2.0), 1, 1, c2)
		_rect(b.pos + Vector2(PX * 2, (-PX if up else PX) * 2.0), 1, 1, c2)
	for r in _ripples:
		var k: float = r.age / 1.8
		var col := Color(0.86, 1.0, 0.94, (1.0 - k) * 0.7)
		var rad: float = 3.0 + k * 9.0
		for i in range(10):
			var a := TAU * i / 10.0
			if i % 2 == int(r.age * 3.0) % 2:
				continue
			_rect(r.pos + Vector2(cos(a) * rad * PX, sin(a) * rad * PX * 0.5), 1, 1, col)
		if r.age < 0.25:
			_rect(r.pos + Vector2(0, -PX * 2), 1, 2, Color(0.9, 1.0, 0.96, 0.9))

func _glow_dot(p: Vector2, c: Color, a: float, halo: float) -> void:
	if a <= 0.01:
		return
	var q := p.snapped(Vector2(PX, PX))
	_glow.draw_circle(q + Vector2(PX, PX) * 0.5, halo, Color(c.r, c.g, c.b, 1.0) * (a * 0.10))
	_glow.draw_circle(q + Vector2(PX, PX) * 0.5, halo * 0.5, Color(c.r, c.g, c.b, 1.0) * (a * 0.16))
	_glow.draw_rect(Rect2(q, Vector2(PX, PX)), Color(c.r, c.g, c.b, 1.0) * a)

func _draw_glow() -> void:
	if not enabled:
		return
	var night: float = Atmosphere._state.lights
	for f in _fireflies:
		var a: float = pow(maxf(0.0, sin(_t * f.rate + f.ph)), 2.0)
		_glow_dot(f.pos + Vector2(0, -10), Color(0.80, 1.0, 0.42), a * clampf(night * 1.3, 0.0, 1.0), 9.0)
	for s in _shrine_fires:
		var a2: float = night * (0.65 + 0.35 * sin(_t * 5.0 + s.ph))
		_glow_dot(s.pos + Vector2(sin(_t * 1.7 + s.ph) * 5.0, -14.0 + sin(_t * 2.3 + s.ph) * 3.0), Color(1.0, 0.36, 0.22), a2, 12.0)
	if _ghost.a > 0.01:
		var gp: Vector2 = _ghost.pos + Vector2(sin(_t * 1.3) * 8.0, -16.0 + sin(_t * 2.1) * 5.0)
		_glow_dot(gp, Color(0.35, 1.0, 0.55), _ghost.a * (0.7 + 0.3 * sin(_t * 6.0)), 14.0)
		_glow_dot(gp + Vector2(-14, 6), Color(0.35, 1.0, 0.55), _ghost.a * 0.5 * (0.6 + 0.4 * sin(_t * 4.3 + 1.0)), 9.0)
