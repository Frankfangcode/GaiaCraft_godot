extends RefCounted
## 把鏡頭慢慢移到某個地方，停一下、打一行字，再回到玩家身上（望遠鏡、結局用）。
## 做法和湖岸的 SunkenViewpoint 一樣：動 Camera2D 的 offset 與 zoom，不搬動玩家。

static var speed := 1.0     # 測試用：調小就跑得快

static func look_at(host: Node, player: Node2D, focus: Vector2, title: String, subtitle: String = "",
		zoom_factor: float = 0.62, hold: float = 3.0, travel: float = 2.4) -> void:
	var camera := player.get_node_or_null("Camera2D") as Camera2D
	if camera == null:
		return
	hold *= speed
	travel *= speed
	player.set_physics_process(false)
	TouchControls.set_cinematic_mode(true)
	var hud = QuestHUD.get("_layer")
	if hud is CanvasLayer:
		hud.visible = false
	var caption := _caption(host, title, subtitle)
	var zoom0 := camera.zoom
	var half := host.get_viewport().get_visible_rect().size * 0.5 / (zoom0 * zoom_factor)
	var lo := Vector2(camera.limit_left, camera.limit_top) + half
	var hi := Vector2(camera.limit_right, camera.limit_bottom) - half
	var target := focus
	if lo.x < hi.x:
		target.x = clampf(target.x, lo.x, hi.x)
	if lo.y < hi.y:
		target.y = clampf(target.y, lo.y, hi.y)
	var tw := host.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(camera, "offset", target - player.global_position, travel)
	tw.parallel().tween_property(camera, "zoom", zoom0 * zoom_factor, travel)
	tw.parallel().tween_property(caption, "modulate:a", 1.0, 1.0 * speed).set_delay(travel * 0.5)
	tw.tween_interval(hold)
	tw.tween_property(caption, "modulate:a", 0.0, 0.8 * speed)
	tw.parallel().tween_property(camera, "offset", Vector2.ZERO, travel * 0.85)
	tw.parallel().tween_property(camera, "zoom", zoom0, travel * 0.85)
	await tw.finished
	if hud is CanvasLayer:
		hud.visible = true
	caption.get_parent().queue_free()
	if is_instance_valid(player):
		player.set_physics_process(true)
	TouchControls.set_cinematic_mode(false)

static func _caption(host: Node, title: String, subtitle: String) -> Control:
	var layer := CanvasLayer.new()
	layer.layer = 30
	host.add_child(layer)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.modulate.a = 0.0
	layer.add_child(box)
	var vp := host.get_viewport().get_visible_rect().size
	var big := Label.new()
	big.text = Language.text(title)
	big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	big.add_theme_font_size_override("font_size", 26)
	big.add_theme_color_override("font_color", Color("fff6dc"))
	big.add_theme_color_override("font_shadow_color", Color(0, 0.12, 0.1, 0.8))
	big.add_theme_constant_override("shadow_offset_y", 2)
	box.add_child(big)
	if not subtitle.is_empty():
		var small := Label.new()
		small.text = Language.text(subtitle)
		small.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		small.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		small.custom_minimum_size = Vector2(minf(560.0, vp.x - 40.0), 0)
		small.add_theme_font_size_override("font_size", 14)
		small.add_theme_color_override("font_color", Color("e8f5ee"))
		small.add_theme_color_override("font_shadow_color", Color(0, 0.12, 0.1, 0.8))
		small.add_theme_constant_override("shadow_offset_y", 1)
		box.add_child(small)
	box.reset_size()
	box.position = Vector2((vp.x - box.size.x) * 0.5, vp.y * 0.66 - box.size.y * 0.5)
	return box
