extends SceneTree
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	for map in ["TownMapScene", "WatermapScene"]:
		var scene: Node2D = load("res://scenes/main/" + map + ".tscn").instantiate()
		root.add_child(scene)
		current_scene = scene
		await physics_frame
		await physics_frame
		var player: CharacterBody2D = scene.get_node("Player")
		player.set_physics_process(false)
		var base: Sprite2D = scene.get_node("MapLayered/Base")
		var bounds: Rect2 = base.global_transform * base.get_rect()
		var queue: Array[Vector2] = [player.global_position]
		var seen := {player.global_position: true}
		var cursor := 0
		while cursor < queue.size():
			var point: Vector2 = queue[cursor]
			cursor += 1
			for direction in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				var next: Vector2 = point + direction * 32
				if not bounds.has_point(next) or seen.has(next) or not player.can_step_from(point, direction):
					continue
				seen[next] = true
				queue.append(next)
		print(map, " reachable=", seen.size())
		for name in (["Info_TeaTerrace"] if map == "TownMapScene" else ["Memory_Blackboard", "Memory_Genealogy", "Ghost_Shadow"]):
			var target: Node2D = scene.get_node(name)
			var best := Vector2.ZERO
			var distance := INF
			for point in seen:
				if target.global_position.distance_to(point) < distance:
					distance = target.global_position.distance_to(point)
					best = point
			print(name, " original=", target.global_position, " nearest walkable=", best, " distance=", distance)
			var q := PhysicsPointQueryParameters2D.new()
			q.position = target.global_position
			q.collision_mask = 1
			for hit in scene.get_world_2d().direct_space_state.intersect_point(q):
				print(" INSIDE ", hit.collider.get_path())
		scene.queue_free()
		await process_frame
	quit()
