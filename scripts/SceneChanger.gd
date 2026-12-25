extends Node

var is_transitioning := false

var _canvas_layer: CanvasLayer
var _color_rect: ColorRect
var _video_player: VideoStreamPlayer
var _player_spawn_pos: Vector2

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()

func _build_ui() -> void:
	_canvas_layer = CanvasLayer.new()
	_canvas_layer.layer = 20
	add_child(_canvas_layer)

	_color_rect = ColorRect.new()
	_color_rect.color = Color.BLACK
	_color_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_color_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_color_rect.modulate.a = 0.0
	_canvas_layer.add_child(_color_rect)

	_video_player = VideoStreamPlayer.new()
	_video_player.set_anchors_preset(Control.PRESET_FULL_RECT)
	_video_player.expand = true
	_video_player.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_video_player.visible = false
	_canvas_layer.add_child(_video_player)

## 一般換場（黑色淡入淡出）
func change_scene(path: String, player_spawn_pos: Vector2) -> void:
	if is_transitioning:
		return
	is_transitioning = true
	_player_spawn_pos = player_spawn_pos
	TouchControls.set_cinematic_mode(true)

	var tween := create_tween()
	tween.tween_property(_color_rect, "modulate:a", 1.0, 0.3)
	await tween.finished

	var error := get_tree().change_scene_to_file(path)
	if error != OK:
		_color_rect.modulate.a = 0.0
		TouchControls.set_cinematic_mode(false)
		is_transitioning = false
		push_error("SceneChanger: 無法切換場景 " + path)
		return
	await get_tree().process_frame
	await get_tree().process_frame

	var player := get_tree().current_scene.find_child("Player", true, false)
	if player:
		player.global_position = SaveGame.safe_position(player, _player_spawn_pos)
		var cam := player.get_node_or_null("Camera2D") as Camera2D
		if cam:
			cam.reset_smoothing()

	var fade_out := create_tween()
	fade_out.tween_property(_color_rect, "modulate:a", 0.0, 0.3)
	await fade_out.finished

	TouchControls.set_cinematic_mode(false)
	is_transitioning = false

## 影片維持原本比例置中（預設 16:9），不要被拉成螢幕形狀；
## 直式手機上會變成上下黑邊，而不是整個人被拉長。
func _fit_video() -> void:
	var vp := get_viewport().get_visible_rect().size
	var aspect := 16.0 / 9.0
	var tex := _video_player.get_video_texture()
	if tex and tex.get_height() > 0:
		aspect = float(tex.get_width()) / float(tex.get_height())
	var w := vp.x
	var h := w / aspect
	if h > vp.y:
		h = vp.y
		w = h * aspect
	_video_player.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_video_player.position = (vp - Vector2(w, h)) * 0.5
	_video_player.size = Vector2(w, h)

func _wait_video_or_skip() -> void:
	var length := _video_player.get_stream_length()
	var deadline := (length if length > 0.0 else 10.0) + 3.0
	var elapsed := 0.0
	var last_pos := -1.0
	var stalled := 0.0
	while _video_player.is_playing() and elapsed < deadline:
		await get_tree().process_frame
		var dt := get_process_delta_time()
		elapsed += dt
		var pos := _video_player.stream_position
		if pos > last_pos + 0.001:
			last_pos = pos
			stalled = 0.0
		else:
			stalled += dt
		if stalled > 2.5:
			push_warning("SceneChanger: 過場影片沒有前進（pos=%.2f），略過影片直接換場" % pos)
			break
	if _video_player.is_playing():
		_video_player.stop()

## 影片過場換場（播完影片再切換場景）
## 同一張地圖裡換地方（手冊的「直接過去」）：畫面暗下來，把人放到那一格，再亮起來
func travel(player: CharacterBody2D, world_pos: Vector2) -> void:
	if is_transitioning or player == null:
		return
	is_transitioning = true
	TouchControls.set_cinematic_mode(true)
	var tween := create_tween()
	tween.tween_property(_color_rect, "modulate:a", 1.0, 0.3)
	await tween.finished
	while is_instance_valid(player) and player.get("is_moving") == true:
		await get_tree().process_frame
	if is_instance_valid(player):
		player.navigator.cancel()
		player.global_position = SaveGame.safe_position(player, world_pos)
		var cam := player.get_node_or_null("Camera2D") as Camera2D
		if cam:
			cam.reset_smoothing()
	await get_tree().process_frame
	var fade_out := create_tween()
	fade_out.tween_property(_color_rect, "modulate:a", 0.0, 0.3)
	await fade_out.finished
	TouchControls.set_cinematic_mode(false)
	is_transitioning = false

func change_scene_with_video(
		video_path: String,
		scene_path: String,
		player_spawn_pos: Vector2
) -> void:
	if is_transitioning:
		return
	is_transitioning = true
	_player_spawn_pos = player_spawn_pos

	# 載入並播放影片
	var stream := load(video_path)
	if stream == null:
		push_error("SceneChanger: 找不到影片 " + video_path)
		is_transitioning = false
		return

	_video_player.stream = stream
	_color_rect.modulate.a = 1.0          # 影片外的區域補黑（直式手機會有上下黑邊）
	_video_player.visible = true
	_video_player.play()
	_fit_video()
	get_viewport().size_changed.connect(_fit_video)

	# 等影片播完；若影片在某些瀏覽器播不動（位置不前進）或超時，就直接略過，不要卡死
	await _wait_video_or_skip()

	_video_player.visible = false
	_video_player.stream = null
	if get_viewport().size_changed.is_connected(_fit_video):
		get_viewport().size_changed.disconnect(_fit_video)

	# 黑畫面切換
	_color_rect.modulate.a = 1.0
	get_tree().change_scene_to_file(scene_path)
	await get_tree().process_frame
	await get_tree().process_frame

	var player := get_tree().current_scene.find_child("Player", true, false)
	if player:
		player.global_position = _player_spawn_pos
		var cam := player.get_node_or_null("Camera2D") as Camera2D
		if cam:
			cam.reset_smoothing()

	var fade_out := create_tween()
	fade_out.tween_property(_color_rect, "modulate:a", 0.0, 0.4)
	await fade_out.finished

	is_transitioning = false

## Continuous in-engine descent: load behind opaque water, then reveal the real map.
func change_scene_with_dive(scene_path: String, player_spawn_pos: Vector2) -> void:
	if is_transitioning:
		return
	if not ResourceLoader.exists(scene_path):
		push_error("SceneChanger: 找不到水下場景 " + scene_path)
		return
	is_transitioning = true
	_player_spawn_pos = player_spawn_pos
	var request := ResourceLoader.load_threaded_request(scene_path, "PackedScene")
	if request != OK:
		is_transitioning = false
		return
	TouchControls.set_cinematic_mode(true)
	var original_camera := get_viewport().get_camera_2d()
	var original_zoom := original_camera.zoom if original_camera else Vector2.ONE
	var layer := CanvasLayer.new()
	layer.name = "DivePresentation"
	layer.layer = 40
	add_child(layer)
	var dive := Control.new()
	dive.name = "Dive"
	dive.set_script(preload("res://scripts/fx/DiveTransition.gd"))
	layer.add_child(dive)
	var old_player := get_tree().current_scene.get_node_or_null("Player") as Node2D
	if old_player:
		dive.focal_point = (old_player.get_global_transform_with_canvas().origin / get_viewport().get_visible_rect().size).clamp(Vector2.ZERO, Vector2.ONE)
	if original_camera:
		original_camera.create_tween().tween_property(original_camera, "zoom", original_zoom * 1.035, 1.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var music_volume: float = MusicManager.get_volume_db()
	MusicManager.fade_to(music_volume - 8.0, 0.65)
	await dive.advance_to(dive.COVER_TIME, dive.COVER_TIME)
	# The opaque midpoint can be held without revealing a loading frame.
	var waited := 0.0
	while ResourceLoader.load_threaded_get_status(scene_path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS and waited < 12.0:
		await get_tree().process_frame
		waited += get_process_delta_time()
	if ResourceLoader.load_threaded_get_status(scene_path) != ResourceLoader.THREAD_LOAD_LOADED:
		if is_instance_valid(original_camera):
			original_camera.zoom = original_zoom
		await dive.advance_to(0.0, 0.35)
		layer.queue_free()
		MusicManager.fade_to(music_volume, 0.4)
		TouchControls.set_cinematic_mode(false)
		is_transitioning = false
		push_error("SceneChanger: 水下場景載入失敗，已返回原場景")
		return
	var packed := ResourceLoader.load_threaded_get(scene_path) as PackedScene
	var error := get_tree().change_scene_to_packed(packed)
	if error != OK:
		if is_instance_valid(original_camera):
			original_camera.zoom = original_zoom
		layer.queue_free()
		MusicManager.fade_to(music_volume, 0.4)
		TouchControls.set_cinematic_mode(false)
		is_transitioning = false
		return
	await get_tree().process_frame
	await get_tree().process_frame
	var arrival_camera: Camera2D
	var arrival_motion: Tween
	var arrival_zoom := Vector2.ONE
	var player := get_tree().current_scene.get_node_or_null("Player") as Node2D
	if player:
		player.global_position = player_spawn_pos
		var camera := player.get_node_or_null("Camera2D") as Camera2D
		if camera:
			var zoom := camera.zoom
			arrival_camera = camera
			arrival_zoom = zoom
			camera.zoom = zoom * 1.055
			camera.reset_smoothing()
			arrival_motion = camera.create_tween()
			arrival_motion.tween_property(camera, "zoom", zoom, 2.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await dive.advance_to(dive.DURATION, dive.DURATION - dive.COVER_TIME)
	if is_instance_valid(arrival_camera):
		if arrival_motion:
			arrival_motion.kill()
		arrival_camera.zoom = arrival_zoom
		if get_tree().current_scene.has_method("_fit_camera"):
			get_tree().current_scene._fit_camera()
		arrival_camera.reset_smoothing()
	layer.queue_free()
	MusicManager.fade_to(music_volume, 0.75)
	TouchControls.set_cinematic_mode(false)
	is_transitioning = false
