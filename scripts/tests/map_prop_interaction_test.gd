extends SceneTree
const TARGETS := ["town_tea_shop", "lake_obj_05", "tea_farmstead", "tea_shrine", "lake_obj_12", "tea_lookout_deck"]
var failures := 0
func _initialize() -> void:
	call_deferred("run")
func check(ok: bool, message: String) -> void:
	print("PASS " if ok else "FAIL ", message)
	if not ok:
		failures += 1
func press() -> void:
	# 對話剛關掉的 0.3 秒內會擋連按，照真人的節奏等一下
	while Time.get_ticks_msec() - root.get_node("DialogueManager")._closed_at < 320:
		await process_frame
	var event := InputEventAction.new()
	event.action = "interact"
	event.pressed = true
	Input.parse_input_event(event)
	await process_frame
	event = InputEventAction.new()
	event.action = "interact"
	event.pressed = false
	Input.parse_input_event(event)
func run() -> void:
	root.get_node("Language").set_language("zh_Hant", false)   # 比對的是中文原文，不看作業系統語言
	var scene: Node2D = load("res://scenes/main/TownMapScene.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	await physics_frame
	await physics_frame
	var player: CharacterBody2D = scene.get_node("Player")
	player.set_physics_process(false)
	var space := scene.get_world_2d().direct_space_state
	var start := Vector2i(player.position / 32)
	var base: Sprite2D = scene.get_node("MapLayered/Base")
	var bounds := Rect2(base.position, base.texture.get_size() * base.scale)
	var queue: Array[Vector2i] = [start]
	var seen := {start: true}
	var cursor := 0
	while cursor < queue.size():
		var cell := queue[cursor]
		cursor += 1
		for offset in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var next: Vector2i = cell + offset
			if seen.has(next) or not bounds.has_point(Vector2(next) * 32):
				continue
			if player.test_move(Transform2D(0, Vector2(cell) * 32), Vector2(offset) * 32):
				continue
			seen[next] = true
			queue.append(next)
	print("Reachable from real spawn: ", seen.size(), " cells")
	var dm := root.get_node("DialogueManager")
	var points := {}
	for name in TARGETS:
		var prop := scene.get_node("MapLayered/Props/" + name)
		check(prop.has_method("interaction_point"), name + " inherits interactive script")
		if not prop.has_method("interaction_point"):
			continue
		check(not prop.info_title.is_empty() and not prop.info_description.is_empty(), name + " original description retained")
		var found := false
		var best := INF
		var chosen := Vector2.ZERO
		var approaches := 0
		for cell in seen:
			var position := Vector2(cell) * 32
			var point: Vector2 = prop.interaction_point(position)
			var distance := position.distance_to(point)
			if distance > prop.zone_margin:
				continue
			player.position = position
			prop._process(0)
			if not prop.can_interact:
				continue
			approaches += 1
			var score := distance + maxf(0, point.y - position.y) * 2.0
			if score < best:
				found = true
				best = score
				chosen = position
		check(found, name + " has reachable approach outside collision")
		if not found:
			continue
		points[name] = [chosen.x, chosen.y]
		print("APPROACH ", name, " ", chosen, " viable=", approaches)
		player.position = chosen
		await physics_frame
		await process_frame
		await process_frame   # process_frame 在節點 _process 之前發出，多等一格提示才更新
		check(prop._prompt.visible, name + " visible hint")
		await press()
		check(dm.is_active and dm._speaker_name == prop.info_title, name + " real Z opens correct introduction")
		check(prop.info_description.begins_with(dm._full_text), name + " restored authored text shown")
		for i in range(100):
			if not dm.is_active:
				break
			if dm._typing:
				dm._finish_typing()
			else:
				dm._close()
			await process_frame
		await process_frame
		check(not dm.is_active and prop._prompt.visible, name + " hint returns without leaving")
		if name == "tea_farmstead":
			# 新版大地圖的老厝是一整塊地基（舊手繪地圖才拆成三塊），重點是四周都走得近
			check(prop._footprints.size() >= 1 and approaches > 4, "farmstead can be approached from several sides")
	FileAccess.open("res://map-source/interactive-prop-approaches.json", FileAccess.WRITE).store_string(JSON.stringify(points, "\t"))
	print("PROP INTERACTION TEST: ", failures, " failures")
	quit(failures)
