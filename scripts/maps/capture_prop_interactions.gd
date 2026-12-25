extends SceneTree
func _initialize() -> void:
	call_deferred("run")
func shot(label: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://docs/restored-" + label + ".png")
func run() -> void:
	var scene: Node2D = load("res://scenes/main/TownMapScene.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	await process_frame
	var player := scene.get_node("Player")
	player.set_physics_process(false)
	var dm := root.get_node("DialogueManager")
	var points: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://map-source/interactive-prop-approaches.json"))
	for id in points:
		player.position = Vector2(points[id][0], points[id][1])
		player.get_node("Camera2D").reset_smoothing()
		await create_timer(0.25).timeout
		await shot(id + "-hint")
		var event := InputEventAction.new()
		event.action = "interact"
		event.pressed = true
		Input.parse_input_event(event)
		await process_frame
		dm._finish_typing()
		await create_timer(0.2).timeout
		await shot(id + "-dialogue")
		while dm.is_active:
			dm._close()
			await process_frame
	quit()
