extends Node2D
## 湖岸「失落的村莊」觀景點：第一次走到這裡，鏡頭慢慢移到湖底的碧山村，
## 停一下讓玩家看清楚老屋、石階和電線桿，再回到玩家身上。

@export var focus := Vector2.ZERO          # 湖底村子的中心（世界座標）
@export var radius := 96.0
@export var title := "失落的村莊"
@export var subtitle := "枯水期水位下降的時候，湖面下會露出老屋的屋頂和石階。"

const FLAG := "seen_sunken_village"
var _playing := false


func _process(_delta: float) -> void:
	if _playing or QuestManager.flag(FLAG):
		return
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player == null or DialogueManager.is_active or SceneChanger.is_transitioning or get_tree().paused:
		return
	if player.global_position.distance_to(global_position) > radius:
		return
	_play(player)


func _play(player: Node2D) -> void:
	_playing = true
	QuestManager.set_flag(FLAG, true)
	var camera := player.get_node_or_null("Camera2D") as Camera2D
	if camera == null:
		_playing = false
		return
	player.set_physics_process(false)
	TouchControls.set_cinematic_mode(true)
	var hud = QuestHUD.get("_layer")
	if hud is CanvasLayer:
		hud.visible = false
	var caption := _caption()
	var zoom0 := camera.zoom
	# keep the zoomed-out view inside the map (offset is not clamped by the camera limits)
	var half := get_viewport().get_visible_rect().size * 0.5 / (zoom0 * 0.62)
	var lo := Vector2(camera.limit_left, camera.limit_top) + half
	var hi := Vector2(camera.limit_right, camera.limit_bottom) - half
	var target := focus
	if lo.x < hi.x:
		target.x = clampf(target.x, lo.x, hi.x)
	if lo.y < hi.y:
		target.y = clampf(target.y, lo.y, hi.y)
	var to_focus := target - player.global_position
	var tw := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(camera, "offset", to_focus, 2.4)
	tw.parallel().tween_property(camera, "zoom", zoom0 * 0.62, 2.4)
	tw.parallel().tween_property(caption, "modulate:a", 1.0, 1.0).set_delay(1.2)
	tw.tween_interval(3.0)
	tw.tween_property(caption, "modulate:a", 0.0, 0.8)
	tw.parallel().tween_property(camera, "offset", Vector2.ZERO, 2.0)
	tw.parallel().tween_property(camera, "zoom", zoom0, 2.0)
	await tw.finished
	if hud is CanvasLayer:
		hud.visible = true
	caption.get_parent().queue_free()
	if is_instance_valid(player):
		player.set_physics_process(true)
	TouchControls.set_cinematic_mode(false)
	_playing = false


func _caption() -> Control:
	var layer := CanvasLayer.new()
	layer.layer = 30
	add_child(layer)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.modulate.a = 0.0
	layer.add_child(box)
	var big := Label.new()
	big.text = Language.text(title)
	big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	big.add_theme_font_size_override("font_size", 26)
	big.add_theme_color_override("font_color", Color("fff6dc"))
	big.add_theme_color_override("font_shadow_color", Color(0, 0.12, 0.1, 0.8))
	big.add_theme_constant_override("shadow_offset_y", 2)
	box.add_child(big)
	var small := Label.new()
	small.text = Language.text(subtitle)
	small.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	small.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	small.custom_minimum_size = Vector2(minf(560.0, get_viewport().get_visible_rect().size.x - 40.0), 0)
	small.add_theme_font_size_override("font_size", 14)
	small.add_theme_color_override("font_color", Color("e8f5ee"))
	small.add_theme_color_override("font_shadow_color", Color(0, 0.12, 0.1, 0.8))
	small.add_theme_constant_override("shadow_offset_y", 1)
	box.add_child(small)
	box.reset_size()
	var vp := get_viewport().get_visible_rect().size
	box.position = Vector2((vp.x - box.size.x) * 0.5, vp.y * 0.66 - box.size.y * 0.5)
	return box
