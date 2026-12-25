extends SceneTree

func _initialize() -> void:
	call_deferred("capture")

func capture() -> void:
	for map_name in ["TownMapScene", "WatermapScene"]:
		var scene: Node2D = load("res://scenes/main/"+map_name+".tscn").instantiate()
		root.add_child(scene)
		current_scene = scene
		await process_frame
		var player: CharacterBody2D = scene.get_node("Player")
		player.set_physics_process(false)
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://docs/"+map_name+"-pixel-gameplay.png")
		if map_name == "TownMapScene":
			for view in ["behind", "front"]:
				player.position = Vector2(576, 480 if view == "behind" else 576)
				await create_timer(0.3).timeout
				await process_frame
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("res://docs/tree-"+view+".png")
		var camera: Camera2D = player.get_node("Camera2D")
		camera.zoom = Vector2(0.38,0.38)
		player.position = Vector2(816,464)
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://docs/"+map_name+"-pixel-overview.png")
		scene.queue_free()
		await process_frame
	quit()
