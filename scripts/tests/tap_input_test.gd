extends SceneTree
var failures := 0
func _initialize() -> void:
	call_deferred("run")
func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1
func tap(point: Vector2) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 3
	event.position = point
	event.pressed = true
	root.push_input(event, true)
	event.pressed = false
	root.push_input(event, true)
func run() -> void:
	root.size = Vector2i(640, 1385)
	root.content_scale_size = root.size
	var tc := root.get_node("TouchControls")
	tc.set_enabled(true)
	var scene: Node2D = load("res://scenes/main/TownMapScene.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	await create_timer(0.2).timeout
	var player: CharacterBody2D = scene.get_node("Player")
	var nav: Node2D = player.navigator
	# Existing GUI must consume its tap before world navigation.
	var menu := root.get_node("LanguageMenu")
	tap(menu._button.get_global_rect().get_center())
	# Viewport.push_input bypasses Input's touch-to-mouse emulation. Send the
	# emulated mouse pair too, as the browser does for Godot GUI buttons.
	var mouse := InputEventMouseButton.new()
	mouse.device = -1
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.position = menu._button.get_global_rect().get_center()
	mouse.pressed = true
	root.push_input(mouse, true)
	mouse.pressed = false
	root.push_input(mouse, true)
	await physics_frame
	await physics_frame
	check(menu.is_open and not nav.active, "language button opens menu without routing")
	menu.close()
	# A swipe is not a destination command.
	var drag_start := InputEventScreenTouch.new()
	drag_start.index = 3
	drag_start.position = Vector2(320, 650)
	drag_start.pressed = true
	root.push_input(drag_start, true)
	var drag := InputEventScreenDrag.new()
	drag.index = 3
	drag.position = Vector2(390, 650)
	root.push_input(drag, true)
	drag_start.position = drag.position
	drag_start.pressed = false
	root.push_input(drag_start, true)
	check(not nav.active, "dragging across map does not issue a tap")
	# Test actual transformed screen coordinates, including sprite head offset.
	var coco: Node2D = scene.get_node("Coco")
	var point: Vector2 = player.get_canvas_transform() * coco.get_node("Sprite2D").global_position
	tap(point)
	check(nav.active and nav.target == coco, "portrait touch picks Coco through camera transform")
	await create_timer(1.3).timeout
	check(root.get_node("DialogueManager").is_active and coco._busy, "touch walks to Coco and opens correct conversation")
	tap(Vector2(320, 800))
	check(not nav.active, "dialogue tap cannot start walking")
	print("TAP INPUT TEST: ", failures, " failures")
	quit(failures)
