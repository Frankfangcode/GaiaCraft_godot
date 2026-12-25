extends SceneTree
const Focus = preload("res://scripts/InteractionFocus.gd")
var failures := 0
var player: CharacterBody2D
var nav: Node2D
func _initialize() -> void:
	call_deferred("run")
func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1
func plan(point: Vector2, target: Node2D = null) -> bool:
	nav.request(point, target)
	for i in range(600):
		await physics_frame
		if not nav._pending and not nav.searching:
			break
	check(not nav.searching, "bounded search finishes")
	if not nav.active:
		return false
	var previous := player.global_position
	for next in nav.route:
		check(absf(previous.distance_to(next) - 32.0) < 0.1 and player.can_step_from(previous, (next - previous) / 32.0), "route edge is collision safe")
		previous = next
	return true
func close_dialogue() -> void:
	var dm := root.get_node("DialogueManager")
	for i in range(100):
		if not dm.is_active:
			break
		dm._finish_typing()
		if dm._choosing:
			dm._confirm_choice(dm._pending_options.size() - 1)
		else:
			dm._close()
		await process_frame
func run() -> void:
	root.get_node("Language").set_language("zh_Hant", false)
	var scene: Node2D = load("res://scenes/main/TownMapScene.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	await physics_frame
	await physics_frame
	player = scene.get_node("Player")
	player.set_physics_process(false)
	nav = player.navigator
	var spawn := player.global_position
	for name in ["Coco", "Grandpa", "WaterGauge", "Turtle_1", "Info_TeaTerrace", "StudentID", "MapLayered/Props/town_tea_shop", "MapLayered/Props/tea_shrine", "MapLayered/Props/tea_farmstead", "MapLayered/Props/lake_obj_05"]:
		var target: Node2D = scene.get_node(name)
		player.global_position = spawn
		check(await plan(target.global_position, target), "approach found: " + name)
		if nav.active:
			var endpoint: Vector2 = nav.route[-1] if not nav.route.is_empty() else spawn
			check(Focus.reachable_from(player, target, endpoint), "endpoint reaches chosen object: " + name)
			if name == "Coco":
				var sprite: Sprite2D = target.get_node("Sprite2D")
				check(nav.pick_target(sprite.global_position) == target, "tap visible Coco selects Coco")
				player.global_position = endpoint
				nav.route.clear()
				nav.next_direction()
				check(root.get_node("DialogueManager").is_active, "arrival opens Coco dialogue automatically")
				await close_dialogue()
		nav.cancel()
	player.global_position = spawn
	check(not await plan(Vector2(-1000, -1000)), "unreachable tap fails without walking into collision")
	check(not nav.active and not nav._marker_ok, "unreachable tap gives feedback and stops")
	# Real movement, including replacement of a destination mid-step.
	var free_dir := Vector2.ZERO
	for direction in [Vector2.LEFT, Vector2.RIGHT, Vector2.DOWN, Vector2.UP]:
		if player.can_step_from(spawn, direction) and player.can_step_from(spawn + direction * 32, direction):
			free_dir = direction
			break
	check(free_dir != Vector2.ZERO, "spawn has a two-step path")
	player.set_physics_process(true)
	nav.request(spawn + free_dir * 64)
	await create_timer(1.2).timeout
	check(player.global_position.is_equal_approx(spawn + free_dir * 64) and not nav.active, "actual player reaches ground tap and stops")
	nav.request(spawn)
	await create_timer(0.12).timeout
	nav.request(spawn + free_dir * 32)
	await create_timer(0.8).timeout
	check(player.global_position.is_equal_approx(spawn + free_dir * 32), "new tap replaces moving route safely")
	nav.request(spawn)
	paused = true
	await create_timer(0.1).timeout
	check(not nav.active, "opening a paused menu cancels route")
	paused = false
	player.set_physics_process(false)
	# Underwater guides and collectibles participate in the same direct targeting.
	scene.queue_free()
	await process_frame
	scene = load("res://scenes/main/WatermapScene.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	await physics_frame
	await physics_frame
	player = scene.get_node("Player")
	player.set_physics_process(false)
	nav = player.navigator
	for name in ["Memory_Blackboard", "Memory_TeaShelf", "Memory_Genealogy", "IronTeaCan", "Ghost_Shadow"]:
		var target: Node2D = scene.get_node(name)
		check(target.is_in_group("world_interactables"), "underwater object directly selectable: " + name)
		check(await plan(target.global_position, target), "underwater approach found: " + name)
		nav.cancel()
	print("TAP NAVIGATION TEST: ", failures, " failures")
	quit(failures)
