extends SceneTree
var failures := 0
func _initialize() -> void:
	call_deferred("run")
func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1
func run() -> void:
	var scene := Node2D.new()
	root.add_child(scene)
	current_scene = scene
	var player: CharacterBody2D = load("res://scenes/player/Player.tscn").instantiate()
	scene.add_child(player)
	player.set_physics_process(false)
	await physics_frame
	await physics_frame
	var nav: Node2D = player.navigator
	nav.request(Vector2(96, 0))
	for i in range(100):
		await physics_frame
		if not nav.searching and not nav._pending:
			break
	check(nav.route.size() == 3, "initial route uses open straight path")
	# Insert an obstacle AFTER planning, as when a wandering NPC crosses it.
	var blocker := StaticBody2D.new()
	blocker.position = Vector2(32, 0)
	var shape := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(20, 90)
	shape.shape = rectangle
	blocker.add_child(shape)
	scene.add_child(blocker)
	await physics_frame
	await physics_frame
	player.set_physics_process(true)
	var went_around := false
	for i in range(160):
		await physics_frame
		went_around = went_around or absf(player.position.y) >= 63.0
		if not nav.active and not player.is_moving:
			break
	check(went_around, "blocked next step replans around new obstacle")
	check(player.position.is_equal_approx(Vector2(96, 0)), "reroute reaches destination without crossing blocker")
	nav.request(Vector2(160, 0))
	Input.action_press("ui_down")
	await physics_frame
	await physics_frame
	check(not nav.active, "manual direction cancels automatic route immediately")
	Input.action_release("ui_down")
	print("TAP REPLAN TEST: ", failures, " failures")
	quit(failures)
