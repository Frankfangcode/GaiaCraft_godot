extends SceneTree

var failures: int = 0

func _initialize() -> void:
	call_deferred("verify")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func verify() -> void:
	for map_name in ["TownMapScene", "WatermapScene"]:
		var scene: Node2D = load("res://scenes/main/"+map_name+".tscn").instantiate()
		root.add_child(scene)
		current_scene = scene
		await physics_frame
		await physics_frame
		var player: CharacterBody2D = scene.get_node("Player")
		player.set_physics_process(false)
		var query := PhysicsShapeQueryParameters2D.new()
		query.shape = player.get_node("CollisionShape2D").shape
		query.collision_mask = 1
		query.exclude = [player.get_rid()]
		var reachable := {}
		var start := Vector2i(player.position / 32)
		var queue: Array[Vector2i] = [start]
		reachable[start] = true
		while not queue.is_empty():
			var cell: Vector2i = queue.pop_front()
			for delta in [Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:
				var next: Vector2i = cell + delta
				if next.x < 0 or next.y < 0 or next.x >= 52 or next.y >= 30 or reachable.has(next):
					continue
				query.transform = Transform2D(0,Vector2(next)*32)
				if scene.get_world_2d().direct_space_state.intersect_shape(query).is_empty():
					reachable[next] = true
					queue.append(next)
		var names: Array = ["Grandpa","Coco","WaterGauge","Info_TeaTerrace","Info_School","StudentID"] if map_name == "TownMapScene" else ["TeleportToSurface","Memory_Blackboard","Memory_TeaShelf","Memory_Genealogy","IronTeaCan","Ghost_Shadow"]
		for object_name in names:
			var target: Node2D = scene.get_node(object_name)
			var closest := INF
			for cell in reachable:
				closest = minf(closest,(Vector2(cell)*32).distance_to(target.position))
			check(closest <= 48,"Unreachable quest node: "+map_name+"/"+object_name+" distance "+str(closest))
		var spawns: Array = [Vector2(384,704),Vector2(352,832)] if map_name == "TownMapScene" else [Vector2(576,448),Vector2(800,128)]
		for spawn in spawns:
			query.transform = Transform2D(0,spawn)
			check(scene.get_world_2d().direct_space_state.intersect_shape(query).is_empty(),"Blocked spawn "+map_name+str(spawn))
			check(reachable.has(Vector2i(spawn/32)),"Disconnected spawn "+map_name+str(spawn))
		# Real physics query: outer water and prop footprints must be solid.
		query.transform = Transform2D(0,Vector2(0,0))
		check(not scene.get_world_2d().direct_space_state.intersect_shape(query).is_empty(),"Water has no collision")
		var prop: StaticBody2D = scene.get_node("PixelMap/Props").get_child(0)
		query.transform = Transform2D(0,prop.position+prop.get_node("Footprint").position)
		check(not scene.get_world_2d().direct_space_state.intersect_shape(query).is_empty(),"Prop has no collision")
		check(scene.get_node("PixelMap").y_sort_enabled and scene.get_node("PixelMap/Props").y_sort_enabled,"Missing Y sorting")
		print(map_name,": ",reachable.size()," reachable cells, ",names.size()," quest points checked.")
		scene.queue_free()
		await process_frame
	print("Pixel map verification failures: ",failures)
	quit(1 if failures else 0)
