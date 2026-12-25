extends SceneTree
func _initialize() -> void:
	call_deferred("run")

func shot(label: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://docs/refined-mobile-" + label + ".png")

func run() -> void:
	DisplayServer.window_set_size(Vector2i(640, 1120))
	root.get_node("TouchControls").set_enabled(true)
	await process_frame
	var scene: Node2D = load("res://scenes/main/TownMapScene.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	await process_frame
	var player := scene.get_node("Player")
	player.set_physics_process(false)
	player.position = Vector2(416, 704)
	player.get_node("Camera2D").reset_smoothing()
	var dm := root.get_node("DialogueManager")
	dm.set_speaker("Coco · 食蛇龜")
	dm.choose("Coco 縮了縮腳，望向你。", ["幫 Coco 移開罐子", "等一下再回來"], load("res://assets/characters/coco/portrait.png"))
	dm._finish_typing()
	await create_timer(0.6).timeout
	await shot("coco")
	dm._confirm_choice(1)
	player.position = Vector2(128, 640)
	player.get_node("Camera2D").reset_smoothing()
	scene.get_node("WaterGauge")._readout.visible = true
	dm.set_speaker("翡翠水庫 · 水位計")
	dm.choose("轉動銅製旋鈕，看看水位如何改變。", ["豐水期 · 95%", "枯水期 · 62%", "乾旱期 · 35%", "結束觀測"])
	dm._finish_typing()
	await create_timer(0.6).timeout
	await shot("gauge")
	dm._confirm_choice(3)
	scene.queue_free()
	await process_frame
	quit()
