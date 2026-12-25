extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func shot(label: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://docs/refined-" + label + ".png")

func run() -> void:
	var scene: Node2D = load("res://scenes/main/TownMapScene.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	await process_frame
	var player: CharacterBody2D = scene.get_node("Player")
	player.set_physics_process(false)
	player.position = Vector2(416, 704)
	player.get_node("Camera2D").reset_smoothing()
	await create_timer(0.8).timeout
	await shot("coco")
	var dm := root.get_node("DialogueManager")
	dm.set_speaker("Coco · 食蛇龜")
	dm.show_dialogue("「你好，我是 Coco，一隻食蛇龜。\n哎呀……腳邊卡住了一個廢棄罐子。」", load("res://assets/characters/coco/portrait.png"))
	dm._finish_typing()
	await create_timer(0.2).timeout
	await shot("dialogue")
	dm._close()
	player.position = Vector2(128, 672)
	player.get_node("Camera2D").reset_smoothing()
	await create_timer(0.6).timeout
	await shot("gauge-world")
	var gauge := scene.get_node("WaterGauge")
	gauge._readout.visible = true
	dm.set_speaker("翡翠水庫 · 水位計")
	dm.choose("轉動銅製旋鈕，看看水位如何改變。", ["豐水期 · 95%", "枯水期 · 62%", "乾旱期 · 35%", "結束觀測"])
	dm._finish_typing()
	await create_timer(0.8).timeout
	await shot("gauge")
	dm._confirm_choice(3)
	gauge._readout.visible = false
	var qm := root.get_node("QuestManager")
	qm.set_quest(1, "柴棺龜點名", "沿著水岸走走，觀察並登記 5 隻烏龜")
	player.position = Vector2(480, 384)
	player.get_node("Camera2D").reset_smoothing()
	await create_timer(0.6).timeout
	await shot("town")
	root.get_node("InventoryManager").add_item("Turtle_Blessing")
	root.get_node("InventoryUI")._toggle()
	await create_timer(0.2).timeout
	await shot("inventory")
	root.get_node("InventoryUI")._toggle()
	qm.clear_quest()
	scene.queue_free()
	await process_frame
	var water: Node2D = load("res://scenes/main/WatermapScene.tscn").instantiate()
	root.add_child(water)
	current_scene = water
	await process_frame
	water.get_node("Player").set_physics_process(false)
	await create_timer(0.8).timeout
	await shot("water")
	water.queue_free()
	await process_frame
	var title: Control = load("res://scenes/main/TitleScene.tscn").instantiate()
	root.add_child(title)
	current_scene = title
	await create_timer(2.2).timeout
	await shot("title")
	title.queue_free()
	await process_frame
	quit()
