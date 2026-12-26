extends SceneTree
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	print("PASS " if ok else "FAIL ", message)
	if not ok:
		failures += 1

func press(action: String) -> void:
	# 對話剛關掉的 0.3 秒內會擋連按，照真人的節奏等一下
	while Time.get_ticks_msec() - root.get_node("DialogueManager")._closed_at < 320:
		await process_frame
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)
	await process_frame
	event = InputEventAction.new()
	event.action = action
	event.pressed = false
	Input.parse_input_event(event)

func settle() -> void:
	await physics_frame
	await physics_frame
	await process_frame

func complete_dialogue(answer: int) -> void:
	var dm := root.get_node("DialogueManager")
	for i in range(160):
		await process_frame
		if not dm.is_active:
			return
		if dm._typing:
			dm._finish_typing()
		elif dm._choosing:
			dm._confirm_choice(answer)
		else:
			dm._close()
	check(false, "dialogue completes within bounded frames")

func run() -> void:
	root.get_node("Language").set_language("zh_Hant", false)
	var scene: Node2D = load("res://scenes/main/TownMapScene.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	await settle()
	var player: CharacterBody2D = scene.get_node("Player")
	var coco := scene.get_node("Coco")
	var gauge := scene.get_node("WaterGauge")
	var dm := root.get_node("DialogueManager")
	var inv := root.get_node("InventoryManager")
	# Walk from the actual spawn with the production movement controller.
	Input.action_press("ui_right")
	for i in range(60):
		await physics_frame
		if player.position.x >= coco.position.x - 32.0:
			break
	Input.action_release("ui_right")
	while player.is_moving:
		await physics_frame
	await settle()
	check(coco.can_interact, "Coco reachable by walking from spawn")
	check(coco._prompt.visible, "Coco prompt visible before physical collision")
	await press("interact")
	check(dm.is_active, "real Z input opens Coco dialogue")
	await complete_dialogue(1)
	await settle()
	check(not inv.has_item("Turtle_Blessing"), "declining rescue grants no item")
	check(coco._prompt.visible, "prompt returns without leaving range")
	await press("interact")
	await complete_dialogue(0)
	await settle()
	check(not inv.has_item("Turtle_Blessing"), "rescue starts scan task before blessing")
	check(root.get_node("QuestManager").flag("coco_rescued"), "rescue state retained globally")
	check(str(root.get_node("QuestManager").flag("qr_task_station", "")) == "st05", "Coco assigns turtle sign scan task")
	var item_count: int = inv.items.size()
	await press("interact")
	await complete_dialogue(0)
	check(inv.items.size() == item_count, "repeat interaction does not grant reward early")
	player.set_physics_process(false)
	# Find actual collision-free grid approaches to the gauge.
	var valid := 0
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = player.get_node("CollisionShape2D").shape
	query.collision_mask = 1
	query.exclude = [player.get_rid()]
	var gx := int(round(gauge.global_position.x / 32.0)) * 32
	var gy := int(round(gauge.global_position.y / 32.0)) * 32
	for y in range(gy - 96, gy + 97, 32):
		for x in range(gx - 96, gx + 97, 32):
			var point := Vector2(x, y)
			query.transform = Transform2D(0, point)
			if not scene.get_world_2d().direct_space_state.intersect_shape(query).is_empty():
				continue
			player.position = point
			await settle()
			if gauge.can_interact:
				valid += 1
				print("Gauge approach: ", point)
	check(valid > 0, "gauge has a collision-free interaction approach")
	var qm := root.get_node("QuestManager")
	for level in ["high", "mid", "low"]:
		qm.set_water_level(level)
		check(gauge._readout._value.text == {"high": "95%", "mid": "62%", "low": "35%"}[level], "readout matches " + level)
	# Reinstantiate map, as after returning from the submerged village.
	scene.queue_free()
	await process_frame
	scene = load("res://scenes/main/TownMapScene.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	await settle()
	coco = scene.get_node("Coco")
	coco.interact()
	check(dm._full_text.contains("看板"), "returning to map reminds player to scan sign")
	await complete_dialogue(0)
	check(inv.items.size() == item_count, "map reentry cannot duplicate blessing")
	print("COCO POLISH: ", failures, " failures")
	scene.queue_free()
	await process_frame
	await create_timer(0.5).timeout
	quit(failures)
