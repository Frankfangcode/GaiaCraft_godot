extends SceneTree
## 無頭驗證：分層地圖載入、格子碰撞、物件碰撞、任務點可達性。
## godot --headless --path . --script res://scripts/maps/verify_layered_maps.gd

var failures: int = 0

func _initialize() -> void:
	call_deferred("verify")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func verify() -> void:
	for map_name in ["TownMapScene", "WatermapScene"]:
		var scene: Node2D = load("res://scenes/main/" + map_name + ".tscn").instantiate()
		root.add_child(scene)
		current_scene = scene
		await physics_frame
		await physics_frame
		var player: CharacterBody2D = scene.get_node("Player")
		player.set_physics_process(false)
		var layers: Node = scene.get_node("MapLayers")
		var body: Node = layers.get_node_or_null("Collision")
		check(body != null and body.get_child_count() > 0, map_name + ": MapLayers 沒有建立碰撞")
		check(layers.get_node_or_null("Overlay") != null, map_name + ": 沒有遮擋層")
		var props: Node2D = scene.get_node("MapLayered/Props")
		check(props.get_child_count() > 0, map_name + ": 沒有物件")
		var query := PhysicsShapeQueryParameters2D.new()
		query.shape = player.get_node("CollisionShape2D").shape
		query.collision_mask = 1
		query.exclude = [player.get_rid()]
		var space := scene.get_world_2d().direct_space_state
		# 洪水填充可達格（32px 步進，和玩家移動一致）
		var base_sprite: Sprite2D = scene.get_node("MapLayered/Base")
		var bounds := Rect2i(Vector2i(base_sprite.position) / 32, Vector2i(base_sprite.texture.get_size()) / 32)
		var reachable := {}
		var start := Vector2i(player.position / 32)
		var queue: Array[Vector2i] = [start]
		reachable[start] = true
		while not queue.is_empty():
			var cell: Vector2i = queue.pop_front()
			for delta in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
				var next: Vector2i = cell + delta
				if not bounds.has_point(next) or reachable.has(next):
					continue
				query.transform = Transform2D(0, Vector2(next) * 32)
				if space.intersect_shape(query).is_empty():
					reachable[next] = true
					queue.append(next)
		var names: Array = []
		match map_name:
			"TownMapScene": names = ["Grandpa", "Coco", "WaterGauge", "Info_TeaTerrace", "Info_School", "StudentID", "FoodCart"]
			"WatermapScene": names = ["TeleportToSurface", "Memory_Blackboard", "Memory_TeaShelf", "Memory_Genealogy", "IronTeaCan", "Ghost_Shadow"]
		if map_name == "TownMapScene":
			for probe in {"tea_lookout": Vector2(944, -760), "tea_farm_yard": Vector2(1040, -300), "lake_ruin": Vector2(2700, 560), "lake_shore": Vector2(2400, 700), "south_road": Vector2(1000, 800), "south_meadow": Vector2(1000, 1000)}:
				var pt: Vector2 = {"tea_lookout": Vector2(944, -760), "tea_farm_yard": Vector2(1040, -300), "lake_ruin": Vector2(2700, 560), "lake_shore": Vector2(2400, 700), "south_road": Vector2(1000, 800), "south_meadow": Vector2(1000, 1000)}[probe]
				var best := INF
				for cell in reachable:
					best = minf(best, (Vector2(cell) * 32).distance_to(pt))
				check(best <= 64, "區域不可達: " + probe + " 最近距離 " + str(best))
				print("  ", probe, " 最近可達距離 ", best)
		for object_name in names:
			var target: Node2D = scene.get_node(object_name)
			var closest := INF
			for cell in reachable:
				closest = minf(closest, (Vector2(cell) * 32).distance_to(target.position))
			check(closest <= 64, "任務點不可達: " + map_name + "/" + object_name + " 最近距離 " + str(closest))
			print("  ", object_name, " 最近可達距離 ", closest)
		# 物件腳底必須是實體
		var solid := 0
		for prop in props.get_children():
			if prop is StaticBody2D:
				query.transform = Transform2D(0, prop.position + prop.get_node("Footprint").position)
				if not space.intersect_shape(query).is_empty():
					solid += 1
		print(map_name, ": ", reachable.size(), " 可達格, 碰撞矩形 ", body.get_child_count(), ", 物件 ", props.get_child_count(), " (", solid, " 個腳底有碰撞)")
		check(solid > 0, map_name + ": 物件沒有碰撞")
		scene.queue_free()
		await process_frame
	print("驗證失敗數: ", failures)
	quit(1 if failures else 0)
