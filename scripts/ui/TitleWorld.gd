extends SubViewportContainer
## 標題畫面背後那個「活的永安」：直接把大地圖放進小視窗，鏡頭慢慢掃過幾個地方。
## 天色跟著存檔走——新旅程是清晨；走完結局的人，回到標題會看到夜裡的湖和漂著的記憶燈。

const MAP := "res://scenes/maps/WorldMap.tscn"
const LANTERN := preload("res://scripts/story/LakeLantern.gd")
const GLOW_LIGHTS := 24
## [鏡頭起點, 鏡頭終點]
const VISTAS := [
	[Vector2(1500, 3120), Vector2(1880, 3260)],
	[Vector2(1000, 1960), Vector2(1260, 1800)],
	[Vector2(1500, 860), Vector2(1240, 1040)],
	[Vector2(2050, 1560), Vector2(2380, 1620)],
	[Vector2(3300, 1000), Vector2(3160, 1240)],
]
const SECONDS := 15.0

var _view: SubViewport
var _cam: Camera2D
var _mat: ShaderMaterial
var _mist: ShaderMaterial
var _shade: ColorRect
var _index := 0
var _t := 0.0
var _clock := 6.9
var _lights: Array = []
var _halos: Array = []
var _night := 0.0

func _ready() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_view = SubViewport.new()
	_view.disable_3d = true
	_view.handle_input_locally = false
	_view.gui_disable_input = true
	_view.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	add_child(_view)
	var map: Node2D = load(MAP).instantiate()
	_view.add_child(map)
	_cam = Camera2D.new()
	_view.add_child(_cam)
	_cam.make_current()
	var base := map.get_node_or_null("Base") as Sprite2D
	if base and base.texture:
		var size_px := base.texture.get_size() * base.scale
		_cam.limit_left = int(base.position.x)
		_cam.limit_top = int(base.position.y)
		_cam.limit_right = int(base.position.x + size_px.x)
		_cam.limit_bottom = int(base.position.y + size_px.y)
	var ended: bool = SaveGame.snapshot.get("flags", {}).get("finale_seen", false) == true
	_clock = 20.3 if ended else 6.9
	var look: Dictionary = Atmosphere.sample_at(_clock)
	_night = look.lights
	var layer := CanvasLayer.new()
	layer.layer = 1
	_view.add_child(layer)
	_mist = ShaderMaterial.new()
	_mist.shader = preload("res://scripts/fx/mist.gdshader")
	_mist.set_shader_parameter("amount", look.mist)
	_mist.set_shader_parameter("tint", Vector3(0.62, 0.70, 0.86) if ended else Vector3(0.92, 0.94, 0.90))
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://scripts/fx/daylight.gdshader")
	_mat.set_shader_parameter("ambient", Vector3(look.ambient.r, look.ambient.g, look.ambient.b))
	_mat.set_shader_parameter("cloud_strength", look.cloud)
	_mat.set_shader_parameter("light_power", look.lights)
	_mat.set_shader_parameter("vignette", 0.25)
	for m in [_mist, _mat]:
		var rect := ColorRect.new()
		rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rect.material = m
		layer.add_child(rect)
	if ended:
		_add_night(map)
	_shade = ColorRect.new()
	_shade.color = Color(0.03, 0.07, 0.08, 1.0)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shade)
	RenderingServer.global_shader_parameter_set("gaia_daylight", look.daylight)
	RenderingServer.global_shader_parameter_set("gaia_wind", 0.9)

func _add_night(map: Node) -> void:
	var glow := CanvasLayer.new()
	glow.layer = 2
	glow.follow_viewport_enabled = true
	_view.add_child(glow)
	for l in Atmosphere.meta().get("lights", []):
		_lights.append({"pos": Vector2(l.x, l.y), "r": float(l.r), "color": str(l.color)})
	var floats := Node2D.new()
	map.add_child(floats)
	for p in Finale.lantern_spots(9):
		var lantern := Node2D.new()
		lantern.set_script(LANTERN)
		lantern.set("standalone", true)
		lantern.position = p
		floats.add_child(lantern)
		_lights.append({"pos": p + Vector2(0, -6), "r": 54.0, "color": "warm"})
	for l in _lights:
		var s := Atmosphere.make_glow(l.r * 0.7, l.color, _night * 0.4)
		s.position = l.pos
		glow.add_child(s)

func _process(delta: float) -> void:
	_t += delta
	if _t >= SECONDS:
		_t = 0.0
		_index = (_index + 1) % VISTAS.size()
	var v: Array = VISTAS[_index]
	_cam.position = (v[0] as Vector2).lerp(v[1], _t / SECONDS)
	_shade.color.a = maxf(1.0 - _t / 1.4, (_t - SECONDS + 1.2) / 1.2)
	_shade.visible = _shade.color.a > 0.0
	var inv := _view.get_canvas_transform().affine_inverse()
	var px := Vector2(_view.size)
	for m in [_mat, _mist]:
		m.set_shader_parameter("world_origin", inv.origin)
		m.set_shader_parameter("world_scale", inv.get_scale())
		m.set_shader_parameter("viewport_px", px)
	if _night > 0.01:
		var near := Rect2(inv.origin, px * inv.get_scale()).grow(160.0)
		var pos: Array = []
		var col: Array = []
		for l in _lights:
			if pos.size() < GLOW_LIGHTS and near.has_point(l.pos):
				var c: Color = Atmosphere.LIGHT_COLORS.get(l.color, Color.WHITE)
				pos.append(Vector3(l.pos.x, l.pos.y, l.r))
				col.append(Vector3(c.r, c.g, c.b))
		_mat.set_shader_parameter("light_count", pos.size())
		while pos.size() < GLOW_LIGHTS:
			pos.append(Vector3(0, 0, 1))
			col.append(Vector3.ZERO)
		_mat.set_shader_parameter("light_pos", pos)
		_mat.set_shader_parameter("light_col", col)
