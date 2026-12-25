extends SceneTree
var failures := 0
func _initialize() -> void:
	call_deferred("run")
func check(value: bool, label: String) -> void:
	print("PASS " if value else "FAIL ", label)
	if not value:
		failures += 1
func run() -> void:
	for skip in [false, true]:
		if current_scene:
			current_scene.queue_free()
			await process_frame
		var town: Node2D = load("res://scenes/main/TownMapScene.tscn").instantiate()
		root.add_child(town)
		current_scene = town
		await physics_frame
		await physics_frame
		var sc := root.get_node("SceneChanger")
		var tc := root.get_node("TouchControls")
		tc.set_enabled(skip)
		var start: Vector2 = current_scene.get_node("Player").position
		var before := Time.get_ticks_msec()
		sc.change_scene_with_dive("res://scenes/main/WatermapScene.tscn", Vector2(576, 448))
		check(sc.is_transitioning, "transition locks immediately")
		check(tc._cinematic and not tc._root.visible, "touch controls hidden")
		root.get_node("InventoryUI")._toggle()
		check(not root.get_node("InventoryUI").is_open, "inventory blocked during dive")
		Input.action_press("ui_right")
		await create_timer(0.30).timeout
		Input.action_release("ui_right")
		check(current_scene.get_node("Player").position == start, "movement locked during dive")
		if skip:
			await create_timer(0.45).timeout
			var event := InputEventAction.new()
			event.action = "interact"
			event.pressed = true
			Input.parse_input_event(event)
		for i in range(1200):
			await physics_frame
			if not sc.is_transitioning:
				break
		check(not sc.is_transitioning, "transition completes")
		check(current_scene.name == "WatermapScene", "arrives in real underwater map")
		var player: CharacterBody2D = current_scene.get_node("Player")
		check(player.position == Vector2(576, 448), "exact arrival position")
		check(player.get_node("Camera2D").zoom == Vector2.ONE, "camera restored before returning controls")
		var query := PhysicsShapeQueryParameters2D.new()
		query.shape = player.get_node("CollisionShape2D").shape
		query.transform = player.global_transform
		query.exclude = [player.get_rid()]
		query.collision_mask = 1
		check(current_scene.get_world_2d().direct_space_state.intersect_shape(query).is_empty(), "arrival is free of collision")
		check(not tc._cinematic and tc.enabled == skip, "touch preference restored")
		check(sc.get_node_or_null("DivePresentation") == null or sc.get_node("DivePresentation").is_queued_for_deletion(), "overlay cleaned up")
		print("DIVE seconds ", (Time.get_ticks_msec() - before) / 1000.0, " skip=", skip)
		await create_timer(0.8).timeout
		check(is_equal_approx(root.get_node("MusicManager").get_volume_db(), -8.0), "music volume restored")
		await process_frame
	print("DIVE TEST: ", failures, " failures")
	quit(failures)
