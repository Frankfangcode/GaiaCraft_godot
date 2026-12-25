extends Node
## 完結篇（autoload：Finale）。
## 寫下約定、讀完阿公的信之後：入夜的湖面漂起這一趟點亮的記憶燈，接結尾字幕與製作名單。
## 字幕依教學任務設計稿第 20 站；製作名單不放任何人名、校名或隊名。
## 演出只動鏡頭與畫面疊層，不改任務進度；看過之後湖上的燈會留著，晚上才亮。

signal finished

const FieldTheme = preload("res://scripts/FieldTheme.gd")
const UIKit = preload("res://scripts/ai/UIKit.gd")
const LANTERN := preload("res://scripts/story/LakeLantern.gd")
const NEXT_STEP_NAMES := ["生態", "茶", "文史"]

var playing := false
var time_scale := 1.0        # 測試用：調小就跑得快
var _advance := false
var _skip := false
var _layer: CanvasLayer
var _check := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func should_play() -> bool:
	return not Journey.letter.is_empty() and not QuestManager.flag("finale_seen")

func _process(delta: float) -> void:
	_check += delta
	if _check < 0.6 or playing:
		return
	_check = 0.0
	var scene := get_tree().current_scene
	if scene == null or scene.scene_file_path != SaveGame.TOWN or not QuestManager.flag("finale_seen"):
		return
	if scene.get_node_or_null("LakeLanterns") == null:
		_spawn_lanterns(scene, false)

func _unhandled_input(event: InputEvent) -> void:
	if not playing:
		return
	if event.is_action_pressed("ui_cancel"):
		_skip = true
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("interact") or (event is InputEventMouseButton and event.pressed) or (event is InputEventScreenTouch and event.pressed):
		_advance = true
		get_viewport().set_input_as_handled()

func _wait(seconds: float) -> void:
	var left := seconds * time_scale
	_advance = false
	while left > 0.0 and not _skip and not _advance:
		await get_tree().process_frame
		left -= get_process_delta_time()
	_advance = false

# ---------------------------------------------------------------- 湖上的燈
func lantern_spots(count: int) -> Array:
	Atmosphere.meta()
	var c: Array = Atmosphere.focus.get("sunken", [5216, 3616])
	var center := Vector2(c[0], c[1])
	var out: Array = []
	var i := 0
	while out.size() < count and i < 400:
		var r := 30.0 + 40.0 * sqrt(float(i))
		var a := i * 2.399963
		var p := (center + Vector2(cos(a) * r * 1.35 + 11.0 * sin(i * 5.1), sin(a) * r * 0.62 + 9.0 * cos(i * 3.7))).snapped(Vector2(2, 2))
		i += 1
		if Atmosphere.surface_at(p) == "w" and Atmosphere.surface_at(p + Vector2(0, 24)) == "w":
			out.append(p)
	return out

func _spawn_lanterns(scene: Node, animate: bool) -> Node2D:
	var old := scene.get_node_or_null("LakeLanterns")
	if old:
		old.name = "LakeLanternsOld"
		old.queue_free()
	var root := Node2D.new()
	root.name = "LakeLanterns"
	scene.add_child(root)
	var count := clampi(Journey.lit_count(), 1, 6) + 10
	var spots := lantern_spots(count)
	for i in range(spots.size()):
		var l := Node2D.new()
		l.set_script(LANTERN)
		l.position = spots[i]
		root.add_child(l)
		if animate:
			l.set("lit", 0.0)
			l.modulate.a = 0.0
			var from: Vector2 = spots[i] + Vector2(randf_range(-30, 30), -70.0)
			if Atmosphere.surface_at(from) == "w":
				l.position = from
			var tw := l.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			tw.tween_interval((0.5 + i * 0.45) * time_scale)
			tw.tween_property(l, "modulate:a", 1.0, 0.8 * time_scale)
			tw.parallel().tween_property(l, "lit", 1.0, 1.6 * time_scale)
			tw.parallel().tween_property(l, "position", spots[i], 9.0 * time_scale)
	return root

# ---------------------------------------------------------------- 演出
func captions() -> Array:
	var lines: Array = ["1979 年，翡翠水庫動工。", "碧山村 406 戶、1100 人，被迫遷村。", "他們每年清明，還是會回來。"]
	var lit := Journey.lit_count()
	if lit > 0:
		lines.append("今天，你和阿公點亮了 %d 盞記憶燈。" % lit)
	var step := int(QuestManager.flag("next_step_choice", 0))
	if step >= 1 and step <= 3:
		lines.append("你說，永安的下一步，先從「%s」開始。" % NEXT_STEP_NAMES[step - 1])
	lines.append("而永安，還在。")
	return lines

func credits() -> Array:
	return [
		["title", "水底寮的約定"], ["sub", "完結版"], ["gap", ""],
		["head", "故事與田野"], ["line", "永安長輩的口述記憶"], ["line", "社區的巡守、茶與文史紀錄"], ["gap", ""],
		["head", "美術素材"], ["line", "LimeZu「Modern Exteriors」「Modern Farm」"], ["line", "Cute Fantasy 角色素材"], ["line", "地景、光影與小生物由程式繪製"], ["gap", ""],
		["head", "地圖"], ["line", "道路、水庫岸線、步道與地名：© OpenStreetMap contributors（ODbL）"], ["line", "山的高度：Terrain Tiles（SRTM 等公開高程資料）"], ["line", "聚落的房子為遊戲放大重畫，位置是示意"], ["gap", ""],
		["head", "字型"], ["line", "Noto Sans TC（SIL Open Font License）"], ["gap", ""],
		["head", "引擎"], ["line", "Godot Engine"], ["gap", ""],
		["head", "AI"], ["line", "阿公的對話、圖鑑卡與信，由 AI 依田野資料生成"], ["line", "連不上的時候，遊戲會改用事先寫好的版本"], ["gap", ""],
		["head", "永安護照"], ["line", "%d / %d 枚" % [Passport.count(), Passport.total()]], ["gap", ""],
		["title", "謝謝你走完這一趟。"],
	]

func play() -> void:
	var scene := get_tree().current_scene
	if playing or scene == null or scene.scene_file_path != SaveGame.TOWN:
		return
	var player := scene.get_node_or_null("Player") as CharacterBody2D
	var camera := player.get_node_or_null("Camera2D") as Camera2D if player else null
	if camera == null:
		return
	playing = true
	_skip = false
	player.set_physics_process(false)
	TouchControls.set_cinematic_mode(true)
	Passport.toasts_enabled = false
	var hidden: Array = []
	for autoload in [QuestHUD, GameFeel, LanguageMenu, FieldBook]:
		for child in autoload.get_children():
			if child is CanvasLayer and child.visible:
				child.visible = false
				hidden.append(child)
	MusicManager.fade_to(-14.0, 2.0)
	Atmosphere.hold_clock(20.3)

	_layer = CanvasLayer.new()
	_layer.layer = 40
	add_child(_layer)
	var vp := get_viewport().get_visible_rect().size
	var bars: Array = []
	for top in [true, false]:
		var bar := ColorRect.new()
		bar.color = Color(0.02, 0.04, 0.06)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.size = Vector2(vp.x, 44)
		bar.position = Vector2(0, -44 if top else vp.y)
		_layer.add_child(bar)
		bars.append(bar)
		create_tween().tween_property(bar, "position:y", 0.0 if top else vp.y - 44.0, 1.2 * time_scale)
	var hint := Label.new()
	hint.text = Language.text("輕觸畫面，看下一句" if TouchControls.enabled else "Z 下一句　·　Esc 略過")
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.45))
	hint.position = Vector2(12, vp.y - 30)
	_layer.add_child(hint)
	var skip := UIKit.button("略過", false, 13)
	skip.modulate.a = 0.7
	skip.size = Vector2(58, 30)
	skip.position = Vector2(vp.x - 70.0, vp.y - 38.0)
	skip.pressed.connect(func(): _skip = true)
	_layer.add_child(skip)

	# 鏡頭移到湖面
	var c: Array = Atmosphere.focus.get("sunken", [5216, 3616])
	var zoom0 := camera.zoom
	var half := vp * 0.5 / (zoom0 * 0.7)
	var target := Vector2(c[0], c[1] - 40.0)
	target.x = clampf(target.x, camera.limit_left + half.x, camera.limit_right - half.x)
	target.y = clampf(target.y, camera.limit_top + half.y, camera.limit_bottom - half.y)
	var move := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	move.tween_property(camera, "offset", target - player.global_position, 4.0 * time_scale)
	move.parallel().tween_property(camera, "zoom", zoom0 * 0.7, 4.0 * time_scale)
	await _wait(3.2)
	_spawn_lanterns(scene, true)
	GameFeel.play_cue("success")
	await _wait(3.0)
	var drift := create_tween()
	drift.tween_property(camera, "offset", target - player.global_position + Vector2(46, -18), 40.0 * time_scale)

	# 字幕
	var caption := Label.new()
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption.add_theme_font_size_override("font_size", 22)
	caption.add_theme_color_override("font_color", Color("fff6dc"))
	caption.add_theme_color_override("font_shadow_color", Color(0, 0.05, 0.08, 0.9))
	caption.add_theme_constant_override("shadow_offset_y", 2)
	caption.size = Vector2(minf(560.0, vp.x - 40.0), 90)
	caption.position = Vector2((vp.x - caption.size.x) * 0.5, vp.y * 0.60)
	caption.modulate.a = 0.0
	_layer.add_child(caption)
	var lines := captions()
	for i in range(lines.size()):
		if _skip:
			break
		caption.text = Language.text(lines[i])
		if i == lines.size() - 1:
			caption.add_theme_font_size_override("font_size", 30)
		create_tween().tween_property(caption, "modulate:a", 1.0, 0.9 * time_scale)
		await _wait(3.6 if i < lines.size() - 1 else 5.0)
		var out := create_tween()
		out.tween_property(caption, "modulate:a", 0.0, 0.7 * time_scale)
		await _wait(0.8)
	caption.queue_free()
	hint.text = Language.text("按住畫面可以加快" if TouchControls.enabled else "按住 Z 加快　·　Esc 略過")

	# 製作名單
	if not _skip:
		await _roll_credits(vp)

	# 收尾
	QuestManager.set_flag("finale_seen")
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.04, 0.06, 0.0)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(shade)
	var fade := create_tween()
	fade.tween_property(shade, "color:a", 1.0, 0.8 * time_scale)
	await fade.finished
	drift.kill()
	if is_instance_valid(camera):
		camera.offset = Vector2.ZERO
		camera.zoom = zoom0
		camera.reset_smoothing()
	for layer in hidden:
		if is_instance_valid(layer):
			layer.visible = true
	Atmosphere.release_clock()
	MusicManager.fade_to(MusicManager.VOLUME_DB if FieldBook.music_volume < 0.0 else FieldBook.volume_to_db(FieldBook.music_volume), 2.0)
	var back := create_tween()
	back.tween_property(_layer, "offset", Vector2.ZERO, 0.01)
	back.tween_property(shade, "color:a", 0.0, 0.9 * time_scale)
	for bar in bars:
		bar.visible = false
	hint.visible = false
	skip.visible = false
	await back.finished
	_layer.queue_free()
	_layer = null
	if is_instance_valid(player):
		player.set_physics_process(true)
	TouchControls.set_cinematic_mode(false)
	Passport.toasts_enabled = true
	playing = false
	finished.emit()

func _roll_credits(vp: Vector2) -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.05, 0.08, 0.0)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(dim)
	create_tween().tween_property(dim, "color:a", 0.55, 1.2 * time_scale)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	box.custom_minimum_size.x = minf(520.0, vp.x - 40.0)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(box)
	for row in credits():
		var label := Label.new()
		label.text = Language.text(row[1])
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.add_theme_color_override("font_shadow_color", Color(0, 0.05, 0.08, 0.9))
		label.add_theme_constant_override("shadow_offset_y", 1)
		match row[0]:
			"title":
				label.add_theme_font_size_override("font_size", 28)
				label.add_theme_color_override("font_color", Color("fff6dc"))
			"sub":
				label.add_theme_font_size_override("font_size", 15)
				label.add_theme_color_override("font_color", FieldTheme.GOLD)
			"head":
				label.add_theme_font_size_override("font_size", 13)
				label.add_theme_color_override("font_color", FieldTheme.GOLD)
			"gap":
				label.custom_minimum_size.y = 18
			_:
				label.add_theme_font_size_override("font_size", 16)
				label.add_theme_color_override("font_color", Color("eef6ee"))
		box.add_child(label)
	await get_tree().process_frame
	box.reset_size()
	box.position = Vector2((vp.x - box.size.x) * 0.5, vp.y)
	var travel := box.size.y + vp.y * 0.55
	var seconds := travel / 34.0
	var roll := create_tween()
	roll.tween_property(box, "position:y", vp.y * 0.45 - box.size.y, seconds * time_scale)
	var left := seconds * time_scale
	_advance = false
	while left > 0.0 and not _skip:
		await get_tree().process_frame
		var fast := Input.is_action_pressed("interact") or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		left -= get_process_delta_time() * (5.0 if fast else 1.0)
		roll.set_speed_scale(5.0 if fast else 1.0)
	roll.kill()
	await _wait(1.2)
