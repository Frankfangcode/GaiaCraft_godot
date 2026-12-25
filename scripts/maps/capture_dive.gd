extends SceneTree
var _taken := {}
func _initialize() -> void:
	call_deferred("run")
func shot(label: String) -> void:
	await RenderingServer.frame_post_draw
	var suffix := "-mobile" if "--portrait" in OS.get_cmdline_user_args() else ""
	root.get_texture().get_image().save_png("res://docs/dive-" + label + suffix + ".png")
func run() -> void:
	if "--portrait" in OS.get_cmdline_user_args():
		DisplayServer.window_set_size(Vector2i(640, 1120))
		root.get_node("TouchControls").set_enabled(true)
	var scene: Node2D = load("res://scenes/main/TownMapScene.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	await process_frame
	var player := scene.get_node("Player")
	player.position = Vector2(160, 640)
	player.get_node("Camera2D").reset_smoothing()
	await create_timer(0.5).timeout
	var sc := root.get_node("SceneChanger")
	sc.change_scene_with_dive("res://scenes/main/WatermapScene.tscn", Vector2(576, 448))
	while sc.is_transitioning:
		await process_frame
		var dive := sc.get_node_or_null("DivePresentation/Dive")
		if dive:
			for item in [[0.4, "01-blessing"], [1.28, "02-surface"], [1.86, "03-depth"], [2.95, "04-reveal"], [3.85, "05-village"]]:
				if dive.clock >= item[0] and not _taken.has(item[1]):
					_taken[item[1]] = true
					await shot(item[1])
	await create_timer(0.4).timeout
	await shot("06-arrival")
	quit()
