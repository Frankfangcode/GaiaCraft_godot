extends SceneTree
## 物理版可達性掃描：用玩家的碰撞形狀在 32px 格點上做 BFS，輸出可達格與每個「被擋住的邊界格」是被哪個碰撞體擋住。
## godot --headless --path . --script res://scripts/maps/reach_phys.gd   → map-source/reach_phys.json
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var scene: Node2D = load("res://scenes/main/TownMapScene.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	await physics_frame
	await physics_frame
	var player: CharacterBody2D = scene.get_node("Player")
	player.set_physics_process(false)
	var space := scene.get_world_2d().direct_space_state
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = player.get_node("CollisionShape2D").shape
	query.collision_mask = 1
	query.exclude = [player.get_rid()]
	var base_sprite: Sprite2D = scene.get_node("MapLayered/Base")
	var origin: Vector2 = base_sprite.position
	var size: Vector2 = base_sprite.texture.get_size()
	var start := Vector2i(player.position / 32)
	var seen := {start: true}
	var queue: Array[Vector2i] = [start]
	var blockers := {}
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_front()
		for delta in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var next: Vector2i = cell + delta
			var p := Vector2(next) * 32
			if p.x < origin.x + 12 or p.y < origin.y + 12 or p.x > origin.x + size.x - 12 or p.y > origin.y + size.y - 12:
				continue
			if seen.has(next):
				continue
			query.transform = Transform2D(0, p)
			var hits := space.intersect_shape(query, 8)
			if hits.is_empty():
				seen[next] = true
				queue.append(next)
			else:
				var names := []
				for h in hits:
					var c: Node = h["collider"]
					var n := c.name
					if c.get_parent() and c.get_parent().name != "TownMapScene":
						n = c.get_parent().name + "/" + c.name
					if h.has("shape") and c.get_child_count() > 0:
						var owner_id: int = c.shape_find_owner(h["shape"])
						var shape_node: Object = c.shape_owner_get_owner(owner_id)
						if shape_node:
							n += ":" + shape_node.name
					if not names.has(n):
						names.append(n)
				blockers["%d,%d" % [p.x, p.y]] = names
	var out := {"reachable": [], "blocked": blockers}
	for k in seen:
		out["reachable"].append([k.x * 32, k.y * 32])
	var f := FileAccess.open("res://map-source/reach_phys.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(out))
	f.close()
	print("reachable ", seen.size(), " frontier ", blockers.size())
	quit()
