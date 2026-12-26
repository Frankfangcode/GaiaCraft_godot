extends Node
signal changed
var info := {}
var _timer := 0.0
var _finger_hint: Label
var _marker: Node2D

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var layer := CanvasLayer.new()
	layer.layer = 11
	add_child(layer)
	_finger_hint = Label.new()
	_finger_hint.text = "操作教學 · 3/3：點對話框，繼續聽 Coco 說話"
	_finger_hint.add_theme_font_size_override("font_size", 16)
	_finger_hint.add_theme_color_override("font_color", Color("254c43"))
	_finger_hint.add_theme_stylebox_override("normal", preload("res://scripts/FieldTheme.gd").panel())
	_finger_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_finger_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_finger_hint.visible = false
	layer.add_child(_finger_hint)
	changed.connect(QuestHUD._refresh)
	QuestManager.changed.connect(refresh)
	Journey.changed.connect(refresh)
	InventoryManager.changed.connect(refresh)

func tutorial_step() -> int:
	if QuestManager.flag("tutorial_done") or QuestManager.flag("coco_rescued"):
		return 3
	if QuestManager.flag("tutorial_talked"):
		return 2
	if QuestManager.flag("tutorial_walked"):
		return 1
	return 0

func moved() -> void:
	if SaveGame.session_active and tutorial_step() == 0:
		QuestManager.set_flag("tutorial_walked")

func talked(target: Node) -> void:
	if SaveGame.session_active and target.name == "Coco" and tutorial_step() < 2:
		QuestManager.set_flag("tutorial_walked")
		QuestManager.set_flag("tutorial_talked")

func dialogue_tapped() -> void:
	if SaveGame.session_active and tutorial_step() == 2:
		QuestManager.set_flag("tutorial_done")

func skip() -> void:
	QuestManager.set_flag("tutorial_done")
	refresh()
	SaveGame.save_now()

func _process(delta: float) -> void:
	_timer += delta
	if _timer >= 0.2:
		_timer = 0
		refresh()
	_finger_hint.visible = SaveGame.session_active and tutorial_step() == 2 and DialogueManager.is_active and not get_tree().paused and not QuestHUD.is_collapsed()
	if _finger_hint.visible:
		var rect: Rect2 = DialogueManager._panel.get_global_rect()
		_finger_hint.size = Vector2(minf(rect.size.x, 360), 0)
		_finger_hint.position = Vector2(rect.position.x, maxf(8, rect.position.y - _finger_hint.size.y - 36))
	var scene := get_tree().current_scene
	var mark := SaveGame.session_active and tutorial_step() == 0 and scene != null and scene.scene_file_path == SaveGame.TOWN and not DialogueManager.is_active and not SceneChanger.is_transitioning and not QuestHUD.is_collapsed()
	if mark and not is_instance_valid(_marker):
		_marker = Node2D.new()
		_marker.z_index = 90
		scene.add_child(_marker)
		_marker.position = coco_marker()
		_marker.draw.connect(func():
			_marker.draw_arc(Vector2.ZERO, 14, 0, TAU, 32, Color("f4d66a"), 3, true)
			_marker.draw_circle(Vector2.ZERO, 4, Color("fff3b0")))
	if is_instance_valid(_marker):
		_marker.visible = mark and not get_tree().paused

func refresh() -> void:
	var next := resolve()
	if next != info:
		info = next
		changed.emit()

## 教學第一步的金色圓圈：Coco 左邊那一格
func coco_marker() -> Vector2:
	return preload("res://scripts/maps/Places.gd").start("coco_marker", Vector2(5024, 2944))

func _step(title: String, objective: String, target_path: String, point := Vector2.ZERO) -> Dictionary:
	return {"title": title, "objective": objective, "target": target_path, "point": point}

func resolve() -> Dictionary:
	var scene := get_tree().current_scene
	if not SaveGame.session_active or scene == null or scene.get_node_or_null("Player") == null:
		return {}
	if scene.scene_file_path == SaveGame.WATER:
		if not InventoryManager.has_item("Iron_Tea_Can"):
			return _step("水下的記憶", "找回阿公的鐵茶罐", "IronTeaCan")
		for memory in ["Memory_Blackboard", "Memory_Genealogy"]:
			if not QuestManager.flag("read_" + memory):
				return _step("水下的記憶", "看看老學校的黑板" if memory == "Memory_Blackboard" else "讀一讀牆上的族譜", memory)
		return _step("帶故事回家", "返回岸上，把鐵茶罐交給阿公", "TeleportToSurface")
	match tutorial_step():
		0:
			return _step("和 Coco 一起出發 · 1/3", "點前方的金色圓圈，試著走到 Coco 身邊" if TouchControls.enabled else "用方向鍵走到金色圓圈，或直接點它", "", coco_marker())
		1, 2:
			return _step("和 Coco 一起出發 · 2/3", "直接點 Coco，聽聽牠想說什麼" if TouchControls.enabled else "靠近 Coco 按 Z，或直接點牠", "Coco")
	if not InventoryManager.has_item("Turtle_Blessing") and not QuestManager.flag("coco_rescued"):
		return _step("幫幫 Coco", "點 Coco，幫牠移開腳邊的罐子", "Coco")
	# 2026 參賽版主線：記憶燈 → 巡守任務 → 巡守相機 → 水底寮的約定
	if Journey.lit_count() == 0 and QuestManager.stage == 0:
		return _step("水底寮的記憶燈", "找阿公，選「陪阿公坐一下」，問問以前的故事", "Grandpa")
	if QuestManager.stage > 0 and QuestManager.stage < 7:
		var path := "Grandpa"
		var candidates: Array[Node] = []
		match QuestManager.stage:
			1:
				for n in scene.get_children():
					if n.name.begins_with("Turtle_") and not QuestManager.flag("turtle_done_" + n.spot_id):
						candidates.append(n)
			2:
				if not QuestManager.flag("slider_reported"):
					path = "Turtle_4"
			3:
				for n in scene.get_children():
					if n.name.begins_with("Azalea_") and not QuestManager.flag("azalea_done_" + n.bush_id):
						candidates.append(n)
			4:
				for n in scene.get_children():
					if n.name.begins_with("TrapCage_") and not n.is_queued_for_deletion() and not QuestManager.flag("trap_removed_" + str(n.name)):
						candidates.append(n)
			5:
				if not QuestManager.flag("water_read"):
					path = "WaterGauge"
		if not candidates.is_empty():
			var player: Node2D = scene.get_node("Player")
			candidates.sort_custom(func(a, b): return player.global_position.distance_squared_to(a.global_position) < player.global_position.distance_squared_to(b.global_position))
			path = str(scene.get_path_to(candidates[0]))
		return _step(QuestManager.quest_title, QuestManager.objective, path)
	if Journey.letter_unlocked() and Journey.letter.is_empty():
		return _step("水底寮的約定", "找阿公，選「寫下我們的約定」", "Grandpa")
	if Journey.camera_given and Journey.photos.is_empty() and Journey.letter.is_empty():
		return _step("巡守相機", "找阿公，選「巡守相機」，拍一張你身邊的生物", "Grandpa")
	if QuestManager.stage == 0:
		return _step("守護永安", "找阿公，領取巡守隊的任務", "Grandpa")
	if Journey.lit_count() < 6:
		return _step("水底寮的記憶燈", "陪阿公坐一下，點亮剩下的記憶燈（%d/6）" % Journey.lit_count(), "Grandpa")
	if not InventoryManager.has_item("Turtle_Blessing"):
		return _step("尋找食蛇龜看板", "延伸探索：到永安現場找食蛇龜看板，按「掃描看板」", "")
	if not QuestManager.flag("hometown_heard"):
		return _step("阿公的老家", "找阿公，選擇聽他講老家的事", "Grandpa")
	if not InventoryManager.has_item("Iron_Tea_Can"):
		return _step("尋找水底的村莊", "到水位計，帶著 Coco 的祝福潛入水下", "WaterGauge")
	if not QuestManager.flag("hometown_returned"):
		return _step("帶故事回家", "找阿公聊老家的事，把鐵茶罐帶給他", "Grandpa")
	return _step("今日旅程完成", "故事已帶回家，繼續自由探索永安吧", "")

func lead() -> void:
	refresh()
	if info.is_empty() or DialogueManager.is_active or get_tree().paused or SceneChanger.is_transitioning:
		return
	var scene := get_tree().current_scene
	var player := scene.get_node("Player")
	if info.target.is_empty():
		if tutorial_step() == 0:
			player.navigator.request(info.point)
		return
	var target := scene.get_node_or_null(info.target) as Node2D
	if target:
		player.navigator.request(target.global_position, target if target.has_method("request_interaction") else null)
