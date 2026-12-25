extends Node
## 畫面氛圍（autoload）：時段色調、夜燈、雲影、山嵐、風，以及蝴蝶／螢火蟲這些小生物。
##
## 時間預設跟著故事走——早上出門巡守，巡完是午後，點完記憶燈天色轉黃，
## 寫下約定的時候天黑了、庄裡的燈亮起來。也可以在設定裡固定時段或讓時間自己流動。
## 所有效果都只疊在畫面上，不碰任務、碰撞或存檔；`quality = 0` 時只留色調。

signal clock_changed(hours: float)

const META_PATH := "res://data/maps/world_meta.json"
const MAX_LIGHTS := 24
const LIGHT_COLORS := {
	"warm": Color(1.0, 0.80, 0.52), "red": Color(1.0, 0.50, 0.36), "cool": Color(0.70, 0.86, 1.0),
	"green": Color(0.55, 1.0, 0.62), "white": Color(1.0, 0.96, 0.88),
}
## [時刻, 環境色, 燈光強度, 日光(水面波光用), 雲影, 山嵐]
const KEYS := [
	[5.0, Color(0.42, 0.46, 0.70), 1.0, 0.0, 0.00, 0.30],
	[6.2, Color(0.86, 0.72, 0.76), 0.45, 0.35, 0.04, 0.42],
	[7.2, Color(1.00, 0.92, 0.86), 0.0, 0.8, 0.08, 0.30],
	[9.0, Color(1.00, 0.98, 0.95), 0.0, 1.0, 0.12, 0.06],
	[12.0, Color(1.00, 1.00, 1.00), 0.0, 1.0, 0.14, 0.0],
	[15.5, Color(1.00, 0.97, 0.90), 0.0, 1.0, 0.13, 0.0],
	[17.2, Color(1.00, 0.86, 0.68), 0.0, 0.85, 0.10, 0.0],
	[18.2, Color(0.92, 0.68, 0.62), 0.45, 0.5, 0.06, 0.05],
	[19.2, Color(0.56, 0.52, 0.74), 0.9, 0.15, 0.02, 0.12],
	[20.3, Color(0.40, 0.45, 0.70), 1.0, 0.0, 0.00, 0.16],
	[24.0, Color(0.36, 0.42, 0.68), 1.0, 0.0, 0.00, 0.20],
]

var clock := 9.0
var mode := "story"        # story：跟著故事 / fixed：固定 / cycle：自己流動
var fixed_clock := 12.0
var quality := 1            # 0 精簡（只留色調） 1 完整
var _snap := false
var _auto_quality := false   # 玩家沒自己選過畫質時，跑太慢就自動改精簡
var _slow := 0.0
var _frames := 0
var _window := 0.0
var _layer: CanvasLayer
var _rect: ColorRect
var _mat: ShaderMaterial
var _mist: ColorRect
var _mist_mat: ShaderMaterial
var _glow_layer: CanvasLayer
var _glow_tex: Texture2D
var _prompt_layer: CanvasLayer   # 頭上的互動提示：疊在夜色之上，晚上也看得清楚
var _glows: Array = []      # [{sprite, light}]
var _static_lights: Array = []
var _dynamic: Array = []    # [{node, offset, r, color, power}]
var _scene_id := 0
var _kind := ""            # town / water / ""
var _critters: Node
var _wind_t := 0.0
var _state := {"ambient": Color.WHITE, "lights": 0.0, "daylight": 1.0, "cloud": 0.1, "mist": 0.0}
var surface_rows: PackedStringArray = PackedStringArray()
var surface_origin := Vector2(-16, -656)
var _meta := {}
var focus := {}             # world_meta.json 的 focus：{sunken: [x, y], turtle_island: [x, y]}
var _override := -1.0       # 演出暫時借用的時刻（不寫進設定）
var _halos: Array = []      # [{node, sprite, color, power}] 跟著節點走的光暈

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 100
	_layer = CanvasLayer.new()
	_layer.layer = 1
	_layer.visible = false
	add_child(_layer)
	_mist = ColorRect.new()
	_mist.set_anchors_preset(Control.PRESET_FULL_RECT)
	_mist.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mist_mat = ShaderMaterial.new()
	_mist_mat.shader = preload("res://scripts/fx/mist.gdshader")
	_mist.material = _mist_mat
	_mist.visible = false
	_layer.add_child(_mist)
	_rect = ColorRect.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://scripts/fx/daylight.gdshader")
	_rect.material = _mat
	_layer.add_child(_rect)
	_glow_layer = CanvasLayer.new()
	_glow_layer.layer = 2
	_glow_layer.follow_viewport_enabled = true
	_glow_layer.visible = false
	add_child(_glow_layer)
	_prompt_layer = CanvasLayer.new()
	_prompt_layer.layer = 3
	_prompt_layer.follow_viewport_enabled = true
	add_child(_prompt_layer)
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	grad.colors = PackedColorArray([Color(1, 1, 1, 0.85), Color(1, 1, 1, 0.28), Color(1, 1, 1, 0.0)])
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 64
	gt.height = 64
	_glow_tex = gt
	_load_settings()
	RenderingServer.frame_pre_draw.connect(_pre_draw)

# ---------------------------------------------------------------- 設定
func _load_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.load("user://preferences.cfg")
	mode = str(cfg.get_value("display", "time_mode", "story"))
	if not mode in ["story", "fixed", "cycle"]:
		mode = "story"
	fixed_clock = float(cfg.get_value("display", "fixed_clock", 12.0))
	quality = int(cfg.get_value("display", "quality", 1))
	_auto_quality = not cfg.has_section_key("display", "quality") and not "--script" in OS.get_cmdline_args()

func save_settings() -> void:
	if "--script" in OS.get_cmdline_args():
		return
	var cfg := ConfigFile.new()
	cfg.load("user://preferences.cfg")
	cfg.set_value("display", "time_mode", mode)
	cfg.set_value("display", "fixed_clock", fixed_clock)
	cfg.set_value("display", "quality", quality)
	cfg.save("user://preferences.cfg")

func set_mode(value: String, hours: float = -1.0) -> void:
	mode = value
	if hours >= 0.0:
		fixed_clock = hours
	save_settings()

## 每 4 秒量一次；連續兩次低於 26 fps 就改成精簡（不寫進設定，下次開還是從完整開始）
func _watch_speed(delta: float) -> void:
	if not _auto_quality or quality == 0 or get_tree().paused or SceneChanger.is_transitioning or delta > 0.5:
		return
	_window += delta
	_frames += 1
	if _window < 4.0:
		return
	_slow = _slow + 1.0 if _frames / _window < 26.0 else 0.0
	_window = 0.0
	_frames = 0
	if _slow >= 2.0:
		quality = 0
		if is_instance_valid(_critters):
			_critters.set("enabled", false)

func set_quality(value: int) -> void:
	_auto_quality = false
	quality = clampi(value, 0, 1)
	save_settings()
	if _critters:
		_critters.set("enabled", quality > 0)

## 直接指定時刻（演出、截圖用）。snap = 不要慢慢轉過去。
func set_clock(hours: float, snap: bool = false) -> void:
	mode = "fixed"
	fixed_clock = hours
	if snap:
		clock = hours
		_snap = true

## 演出（結局、標題畫面）暫時指定時刻；release_clock() 之後回到玩家原本的設定。
func hold_clock(hours: float, snap: bool = false) -> void:
	_override = hours
	if snap:
		clock = hours
		_snap = true

func release_clock() -> void:
	_override = -1.0

func is_night() -> bool:
	return _state.lights > 0.6

func time_name() -> String:
	if clock < 6.0 or clock >= 19.6:
		return "夜晚"
	if clock < 8.0:
		return "清晨"
	if clock < 11.0:
		return "上午"
	if clock < 14.0:
		return "中午"
	if clock < 17.0:
		return "午後"
	if clock < 18.6:
		return "黃昏"
	return "入夜"

## 故事進度決定現在幾點：巡守一路做到午後，記憶燈把天色推向黃昏，寫下約定時入夜。
func story_clock() -> float:
	if not SaveGame.session_active:
		return 9.5
	if not Journey.letter.is_empty():
		return 20.3
	var p := clampf(QuestManager.stage, 0, 7) / 7.0 * 0.6 + Journey.lit_count() / 6.0 * 0.4
	var c := lerpf(7.3, 17.6, clampf(p, 0.0, 1.0))
	if Journey.letter_unlocked():
		c = maxf(c, 18.2)
	return c

# ---------------------------------------------------------------- 燈
## 會動的燈（玩家手上的燈、記憶燈）。node 消失時自動移除。
func add_light(node: Node2D, radius: float, color: String = "warm", offset: Vector2 = Vector2.ZERO, always: bool = false) -> void:
	_dynamic.append({"node": node, "offset": offset, "r": radius, "color": color, "always": always})

func remove_light(node: Node2D) -> void:
	_dynamic = _dynamic.filter(func(d): return d.node != node)

## 跟著節點走的柔光（疊在夜色之上）。power：1 = 只有晚上亮；always = 白天也亮。
func add_halo(node: Node2D, radius: float, color: String = "warm", offset: Vector2 = Vector2.ZERO, always: bool = false) -> void:
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	var s := Sprite2D.new()
	s.texture = _glow_tex
	s.material = add
	s.scale = Vector2.ONE * radius / 32.0
	s.modulate = Color(0, 0, 0, 1)
	_glow_layer.add_child(s)
	_halos.append({"node": node, "sprite": s, "color": color, "offset": offset, "always": always})

func surface_at(world: Vector2) -> String:
	if surface_rows.is_empty():
		return ""
	var c := ((world - surface_origin) / 32.0).floor()
	if c.y < 0 or c.y >= surface_rows.size() or c.x < 0 or c.x >= surface_rows[int(c.y)].length():
		return ""
	return surface_rows[int(c.y)][int(c.x)]

# ---------------------------------------------------------------- 每幀
func _process(delta: float) -> void:
	var scene := get_tree().current_scene
	var sid := scene.get_instance_id() if scene else 0
	if sid != _scene_id:
		_scene_id = sid
		_enter_scene(scene)
	if _kind.is_empty():
		return
	_watch_speed(delta)
	var target := clock
	match ("hold" if _override >= 0.0 else mode):
		"hold":
			target = _override
		"story":
			target = story_clock()
		"fixed":
			target = fixed_clock
		"cycle":
			target = clock + delta / 42.0
			if target >= 21.6:
				target = 5.2
				_snap = true
	if _snap or (mode == "cycle" and _override < 0.0):
		clock = target
		_snap = false
	elif not is_equal_approx(clock, target):
		clock = move_toward(clock, target, delta * maxf(0.35, absf(target - clock) * 0.45))
	_sample()
	_wind_t += delta
	var gust := 0.85 + 0.45 * sin(_wind_t * 0.21) * sin(_wind_t * 0.13 + 1.7) + 0.25 * sin(_wind_t * 0.057)
	RenderingServer.global_shader_parameter_set("gaia_wind", clampf(gust, 0.3, 1.6) if quality > 0 else 0.0)
	RenderingServer.global_shader_parameter_set("gaia_daylight", _state.daylight if _kind == "town" else 1.0)

func _sample() -> void:
	var before: float = _state.lights
	_state = sample_at(clock)
	if absf(before - _state.lights) > 0.0001:
		clock_changed.emit(clock)

## 某個時刻的天色（標題畫面也用）
func sample_at(hours: float) -> Dictionary:
	var prev: Array = KEYS[0]
	var next: Array = KEYS[KEYS.size() - 1]
	for k in KEYS:
		if k[0] <= hours:
			prev = k
		else:
			next = k
			break
	var span: float = maxf(0.001, next[0] - prev[0])
	var t := clampf((hours - prev[0]) / span, 0.0, 1.0)
	t = t * t * (3.0 - 2.0 * t)
	return {
		"ambient": (prev[1] as Color).lerp(next[1], t), "lights": lerpf(prev[2], next[2], t),
		"daylight": lerpf(prev[3], next[3], t), "cloud": lerpf(prev[4], next[4], t), "mist": lerpf(prev[5], next[5], t),
	}

func meta() -> Dictionary:
	if _meta.is_empty() and FileAccess.file_exists(META_PATH):
		var data = JSON.parse_string(FileAccess.get_file_as_string(META_PATH))
		if data is Dictionary:
			_meta = data
			surface_rows = PackedStringArray(_meta.get("surface", []))
			var o = _meta.get("origin", [-16, -656])
			surface_origin = Vector2(o[0], o[1])
			focus = _meta.get("focus", {})
	return _meta

## 把「Z 聊聊」這類提示放到夜色之上；主人離開場景時一起收掉。位置照樣用世界座標。
func lift_prompt(label: Control, host: Node) -> void:
	_prompt_layer.add_child(label)
	host.tree_exiting.connect(label.queue_free)
	host.visibility_changed.connect(func():
		if is_instance_valid(label) and not host.is_visible_in_tree():
			label.visible = false)

func make_glow(radius: float, color: String, strength: float) -> Sprite2D:
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	var s := Sprite2D.new()
	s.texture = _glow_tex
	s.material = add
	s.scale = Vector2.ONE * radius / 32.0
	var c: Color = LIGHT_COLORS.get(color, LIGHT_COLORS.warm)
	s.modulate = Color(c.r * strength, c.g * strength, c.b * strength, 1.0)
	return s

func _enter_scene(scene: Node) -> void:
	for g in _glows + _halos:
		if is_instance_valid(g.sprite):
			g.sprite.queue_free()
	_glows.clear()
	_halos.clear()
	_static_lights.clear()
	_dynamic.clear()
	_critters = null
	_kind = ""
	if scene == null or scene.get_node_or_null("Player") == null:
		_layer.visible = false
		_glow_layer.visible = false
		return
	_kind = "town" if scene.scene_file_path == SaveGame.TOWN else "water"
	_layer.visible = true
	_glow_layer.visible = _kind == "town"
	if mode == "story":
		clock = story_clock()
	if _kind != "town":
		if quality > 0:
			var life := Node2D.new()
			life.name = "UnderwaterLife"
			life.set_script(preload("res://scripts/fx/UnderwaterLife.gd"))
			scene.add_child(life)
		return
	for l in meta().get("lights", []):
		_static_lights.append({"pos": Vector2(l.x, l.y), "r": float(l.r), "color": str(l.color), "kind": str(l.kind)})
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	for l in _static_lights:
		var s := Sprite2D.new()
		s.texture = _glow_tex
		s.material = add
		s.position = l.pos
		s.scale = Vector2.ONE * (l.r / 32.0) * (0.55 if l.kind == "window" else 0.8)
		s.modulate = Color(0, 0, 0, 0)
		_glow_layer.add_child(s)
		_glows.append({"sprite": s, "light": l})
	var player := scene.get_node("Player") as Node2D
	add_light(player, 88.0, "white", Vector2(0, -14))
	var critters := Node2D.new()
	critters.name = "Critters"
	critters.set_script(preload("res://scripts/fx/Critters.gd"))
	critters.set("glow_layer", _glow_layer)
	critters.set("enabled", quality > 0)
	scene.add_child(critters)
	_critters = critters

func _pre_draw() -> void:
	if _kind.is_empty() or not _layer.visible:
		return
	var vp := get_viewport()
	if vp == null:
		return
	var inv := vp.get_canvas_transform().affine_inverse()
	var size := vp.get_visible_rect().size
	var origin := inv.origin
	var scale := inv.get_scale()
	var town := _kind == "town"
	var power: float = _state.lights if town else 0.0
	_mat.set_shader_parameter("ambient", Vector3(_state.ambient.r, _state.ambient.g, _state.ambient.b) if town else Vector3.ONE)
	_mat.set_shader_parameter("cloud_strength", _state.cloud if (town and quality > 0) else 0.0)
	_mat.set_shader_parameter("world_origin", origin)
	_mat.set_shader_parameter("world_scale", scale)
	_mat.set_shader_parameter("viewport_px", size)
	_mat.set_shader_parameter("light_power", power)
	_mat.set_shader_parameter("vignette", 0.10 + 0.22 * power if town else 0.0)
	var mist_amount: float = _state.mist if (town and quality > 0) else 0.0
	_mist.visible = mist_amount > 0.01
	if _mist.visible:
		_mist_mat.set_shader_parameter("amount", mist_amount)
		_mist_mat.set_shader_parameter("world_origin", origin)
		_mist_mat.set_shader_parameter("world_scale", scale)
		_mist_mat.set_shader_parameter("viewport_px", size)
		var night: float = clampf(1.0 - _state.daylight, 0.0, 1.0)
		_mist_mat.set_shader_parameter("tint", Vector3(0.88, 0.94, 0.93).lerp(Vector3(0.62, 0.70, 0.86), night))
	# 燈：只送畫面附近的，最多 MAX_LIGHTS 盞
	var pos: Array = []
	var col: Array = []
	if power > 0.001:
		var view := Rect2(origin, size * scale).grow(180.0)
		var candidates: Array = []
		for l in _static_lights:
			if view.has_point(l.pos):
				candidates.append([l.pos, l.r, l.color, 1.0])
		for d in _dynamic.duplicate():
			if not is_instance_valid(d.node):
				_dynamic.erase(d)
				continue
			if d.node.is_inside_tree() and d.node.visible:
				candidates.append([d.node.global_position + d.offset, d.r, d.color, 1.0])
		for c in candidates.slice(0, MAX_LIGHTS):
			pos.append(Vector3(c[0].x, c[0].y, c[1]))
			var lc: Color = LIGHT_COLORS.get(c[2], LIGHT_COLORS.warm)
			col.append(Vector3(lc.r, lc.g, lc.b))
	var n := pos.size()
	while pos.size() < MAX_LIGHTS:
		pos.append(Vector3(0, 0, 1))
		col.append(Vector3.ZERO)
	_mat.set_shader_parameter("light_count", n)
	_mat.set_shader_parameter("light_pos", pos)
	_mat.set_shader_parameter("light_col", col)
	for h in _halos.duplicate():
		if not is_instance_valid(h.node):
			if is_instance_valid(h.sprite):
				h.sprite.queue_free()
			_halos.erase(h)
			continue
		var hc: Color = LIGHT_COLORS.get(h.color, LIGHT_COLORS.warm)
		var ha: float = (1.0 if h.always else power) * 0.5 * h.node.modulate.a
		h.sprite.global_position = h.node.global_position + h.offset
		h.sprite.modulate = Color(hc.r * ha, hc.g * ha, hc.b * ha, 1.0)
		h.sprite.visible = ha > 0.01 and h.node.is_visible_in_tree()
	# 燈泡本身的光暈
	for g in _glows:
		var lc: Color = LIGHT_COLORS.get(g.light.color, LIGHT_COLORS.warm)
		var a := power * (0.34 if g.light.kind == "window" else 0.42)
		g.sprite.modulate = Color(lc.r * a, lc.g * a, lc.b * a, 1.0)
		g.sprite.visible = a > 0.01
