extends SceneTree
## 擷取打磨後的畫面：標題、對話框、水下氛圍。

func _initialize() -> void:
	call_deferred("capture")

func shot(name: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://docs/polish-" + name + ".png")

func capture() -> void:
	var title: Control = load("res://scenes/main/TitleScene.tscn").instantiate()
	root.add_child(title)
	current_scene = title
	await create_timer(2.2).timeout
	await shot("title")
	title.queue_free()
	await process_frame
	var town: Node2D = load("res://scenes/main/TownMapScene.tscn").instantiate()
	root.add_child(town)
	current_scene = town
	await process_frame
	var player: CharacterBody2D = town.get_node("Player")
	player.set_physics_process(false)
	player.position = Vector2(480, 384)
	player.get_node("Camera2D").reset_smoothing()
	await create_timer(1.0).timeout
	await shot("town")
	var dm: Node = root.get_node("DialogueManager")
	dm.show_dialogue("阿安啊，阿公今天腳不太好，走不過去。\n你幫阿公去做三件事——\n取回鐵罐、看看老學校、找到牆上那份名冊。")
	await create_timer(3.5).timeout
	await shot("dialogue")
	dm._finish_typing()
	dm._panel.visible = false
	dm.is_active = false
	town.queue_free()
	await process_frame
	var water: Node2D = load("res://scenes/main/WatermapScene.tscn").instantiate()
	root.add_child(water)
	current_scene = water
	await process_frame
	water.get_node("Player").set_physics_process(false)
	water.get_node("Player/Camera2D").reset_smoothing()
	await create_timer(1.2).timeout
	await shot("water")
	quit()
