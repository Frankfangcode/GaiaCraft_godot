extends SceneTree
## 真實輸入走路測試：用 Player.gd 的移動邏輯，沿 BFS 路徑從出生點走到目標，回報卡住的位置。
## godot --headless --path . --script res://scripts/maps/walk_test.gd

const TARGETS := {"grandpa": Vector2(448, 384), "gauge": Vector2(128, 640), "coco": Vector2(448, 704), "beach_turtle3": Vector2(1024, 1120), "lake_azalea4": Vector2(2752, 512), "tea_patrol": Vector2(992, -128), "tea_trap1": Vector2(1024, -288), "tea_trap2": Vector2(864, -672), "tea_lookout": Vector2(928, -736), "school": Vector2(704, 160), "student_id": Vector2(1152, 352), "south_shore": Vector2(900, 1140)}

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var scene: Node2D = load("res://scenes/main/TownMapScene.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	await physics_frame
	await physics_frame
	var player: CharacterBody2D = scene.get_node("Player")
	var space := scene.get_world_2d().direct_space_state
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = player.get_node("CollisionShape2D").shape
	query.collision_mask = 1
	query.exclude = [player.get_rid()]
	var base_sprite: Sprite2D = scene.get_node("MapLayered/Base")
	var bounds := Rect2i(Vector2i(base_sprite.position) / 32, Vector2i(base_sprite.texture.get_size()) / 32)
	var start := Vector2i(player.position / 32)
	var prev := {start: start}
	var queue: Array[Vector2i] = [start]
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_front()
		for delta in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var next: Vector2i = cell + delta
			if not bounds.has_point(next) or prev.has(next):
				continue
			query.transform = Transform2D(0, Vector2(next) * 32)
			if space.intersect_shape(query).is_empty():
				prev[next] = cell
				queue.append(next)
	print("BFS 可達格: ", prev.size())
	for target_name in TARGETS:
		var target: Vector2i = Vector2i(TARGETS[target_name] / 32)
		var found := prev.has(target)
		if not found:
			print("[", target_name, "] BFS 找不到路 (格子層級不可達)")
			continue
		var path: Array[Vector2i] = []
		var c := target
		while c != start:
			path.push_front(c)
			c = prev[c]
		# drive the player with real input along the path
		player.position = Vector2(start) * 32
		player.get_node("Camera2D").reset_smoothing()
		var stuck := false
		for i in range(path.size()):
			var cell: Vector2i = path[i]
			var dir: Vector2i = cell - Vector2i(player.position / 32)
			var action: String = {Vector2i.UP: "ui_up", Vector2i.DOWN: "ui_down", Vector2i.LEFT: "ui_left", Vector2i.RIGHT: "ui_right"}[dir]
			Input.action_press(action)
			var frames := 0
			while Vector2i(player.position / 32) != cell and frames < 40:
				await physics_frame
				frames += 1
			Input.action_release(action)
			while player.is_moving:
				await physics_frame
			if Vector2i(player.position / 32) != cell:
				print("[", target_name, "] 卡住：從 ", Vector2i(player.position / 32) * 32, " 往 ", action, " 到 ", cell * 32, " 走不過去（第 ", i, "/", path.size(), " 步）")
				stuck = true
				break
		if not stuck:
			print("[", target_name, "] OK：真實走路 ", path.size(), " 步抵達 ", player.position)
	quit()
