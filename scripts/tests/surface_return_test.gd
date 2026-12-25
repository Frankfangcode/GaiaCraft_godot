extends SceneTree
var failures := 0
const TOWN := "res://scenes/main/TownMapScene.tscn"
const WATER := "res://scenes/main/WatermapScene.tscn"

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	print("PASS " if ok else "FAIL ", message)
	if not ok:
		failures += 1

func occupied(player: CharacterBody2D, point: Vector2) -> Array:
	var shape: CollisionShape2D = player.get_node("CollisionShape2D")
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape.shape
	query.transform = Transform2D(0, point) * shape.transform
	query.collision_mask = player.collision_mask
	query.exclude = [player.get_rid()]
	return player.get_world_2d().direct_space_state.intersect_shape(query)

func touch(index: int, point: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = point
	event.pressed = pressed
	# Feed viewport coordinates to the real touch handler (headless has no window).
	root.get_node("TouchControls")._input(event)

func run() -> void:
	var sc := root.get_node("SceneChanger")
	var tc := root.get_node("TouchControls")
	var town: Node2D = load(TOWN).instantiate()
	root.add_child(town)
	current_scene = town
	await physics_frame
	await physics_frame
	var player: CharacterBody2D = town.get_node("Player")
	var old_hits := occupied(player, Vector2(360, 820))
	print("Old return point colliders: ", old_hits.map(func(hit): return hit.collider.name))
	check(not old_hits.is_empty(), "reproduces old return point overlapping collision")
	tc.set_enabled(true)
	sc.change_scene_with_dive(WATER, Vector2(576, 448))
	while sc.is_transitioning:
		await physics_frame
	check(current_scene.scene_file_path == WATER, "dive arrives underwater")
	await physics_frame
	player = current_scene.get_node("Player")
	# Walk a collision-checked grid route into the real return Area2D.
	var goal := Vector2i(576, 192)
	var start := Vector2i(player.position)
	var queue: Array[Vector2i] = [start]
	var previous := {start: start}
	var cursor := 0
	while cursor < queue.size() and not previous.has(goal) and cursor < 4000:
		var cell := queue[cursor]
		cursor += 1
		for dir in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var next: Vector2i = cell + dir * 32
			if previous.has(next) or next.x < 0 or next.y < 0 or next.x > 1652 or next.y > 922:
				continue
			if player.test_move(Transform2D(0, Vector2(cell)), Vector2(dir) * 32):
				continue
			previous[next] = cell
			queue.append(next)
	check(previous.has(goal), "return portal reachable from underwater arrival")
	if not previous.has(goal):
		quit(failures)
		return
	var route: Array[Vector2i] = []
	var step := goal
	while step != start:
		route.push_front(step)
		step = previous[step]
	for next in route:
		var dir := (Vector2(next) - player.position).normalized()
		touch(7, tc._dpad_center + dir * 59.0, true)
		await physics_frame
		await physics_frame
		# Keep the finger held while entering the portal to exercise touch cleanup.
		if next != goal:
			touch(7, tc._dpad_center, false)
		await create_timer(0.17).timeout
		if sc.is_transitioning:
			break
		touch(7, tc._dpad_center, false)
		await physics_frame
		check(player.position.is_equal_approx(Vector2(next)), "underwater touch step " + str(next))
	check(sc.is_transitioning, "walking into portal triggers return")
	while sc.is_transitioning:
		await physics_frame
	touch(7, tc._dpad_center, false)
	await physics_frame
	check(current_scene.scene_file_path == TOWN, "returns to town")
	if current_scene.scene_file_path != TOWN:
		quit(failures)
		return
	player = current_scene.get_node("Player")
	var arrival := player.position
	check(arrival == arrival.snapped(Vector2(32, 32)), "shore spawn aligned with movement grid")
	check(occupied(player, arrival).is_empty(), "shore spawn outside all collisions")
	check(tc.enabled and not tc._cinematic and tc._dpad_touch_index == -1, "touch controls restored without held finger")
	check(not root.get_node("DialogueManager").is_active, "dialogue does not lock movement")
	for dir in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		player.position = arrival
		await physics_frame
		touch(8, tc._dpad_center + dir * 59.0, true)
		await physics_frame
		await physics_frame
		touch(8, tc._dpad_center, false)
		await create_timer(0.2).timeout
		check(player.position.is_equal_approx(arrival + dir * 32), "shore touch step " + str(dir))
	print("SURFACE RETURN TEST: ", failures, " failures")
	quit(failures)
