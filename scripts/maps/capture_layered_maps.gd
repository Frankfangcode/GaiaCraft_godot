extends SceneTree
## 擷取分層地圖畫面：godot --path . --script res://scripts/maps/capture_layered_maps.gd

func _initialize() -> void:
	call_deferred("capture")

func capture() -> void:
	for map_name in ["TownMapScene", "WatermapScene"]:
		var scene: Node2D = load("res://scenes/main/" + map_name + ".tscn").instantiate()
		root.add_child(scene)
		current_scene = scene
		await process_frame
		var player: CharacterBody2D = scene.get_node("Player")
		player.set_physics_process(false)
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://docs/" + map_name + "-layered-gameplay.png")
		if map_name == "TownMapScene":
			# 玩家在茶店後方 / 前方，檢查 Y 排序與遮擋
			var views := {"behind": Vector2(1408, 448), "front": Vector2(1408, 544), "trees": Vector2(320, 512), "seam-north": Vector2(944, 0), "seam-east": Vector2(1664, 288), "tea": Vector2(1040, -400), "lake": Vector2(2560, 480), "seam-south": Vector2(1000, 780), "south": Vector2(900, 1000), "se-water": Vector2(1800, 1060), "se-corner": Vector2(1500, 1120), "se-left": Vector2(1640, 1060), "se-top": Vector2(2100, 960)}
			for view in views:
				player.position = views[view]
				await create_timer(0.3).timeout
				await process_frame
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("res://docs/layered-" + view + ".png")
		var camera: Camera2D = player.get_node("Camera2D")
		camera.zoom = Vector2(0.38, 0.38)
		player.position = Vector2(826, 461)
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://docs/" + map_name + "-layered-overview.png")
		scene.queue_free()
		await process_frame
	quit()
