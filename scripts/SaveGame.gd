extends Node
## One small, versioned save; only commit complete dialogue transactions at safe tiles.
signal changed
const PATH := "user://adventure-save.json"
const KEY := "yongan.adventure.v1"
const TOWN := "res://scenes/main/TownMapScene.tscn"
const WATER := "res://scenes/main/WatermapScene.tscn"
## 大地圖重做過就換一個代號：舊存檔的進度照舊，只有人回到出生點，才不會卡進新的牆裡
const MAP_REV := "yongan-geo-v4"
const TOWN_SPAWN := Vector2(4928, 2944)      # 直潭；要和 worldgen 的 spawn 一樣（finale_test 會檢查）
var session_active := false
var snapshot := {}
var status := ""
var _elapsed := 0.0
var _last_json := ""
var _restoring := false
var _defaults := {}
var storage_enabled := true
var storage_path := PATH

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for key in ["body", "eyes", "outfit", "hairstyle", "accessory", "current_tool"]:
		_defaults[key] = CharacterManager.get(key)
	DialogueManager.dialogue_ended.connect(func(): save_now.call_deferred())
	DialogueManager.choice_made.connect(func(_index): save_now.call_deferred())
	CharacterManager.appearance_changed.connect(func(): save_now.call_deferred())
	# Headless script runners must never read or replace a player's real save.
	if "--script" in OS.get_cmdline_args():
		storage_enabled = false
		return
	var text := ""
	if OS.has_feature("web"):
		var value = JavaScriptBridge.eval("try { localStorage.getItem('" + KEY + "') || ''; } catch(e) { ''; }", true)
		if value is String:
			text = value
	elif FileAccess.file_exists(storage_path):
		text = FileAccess.get_file_as_string(storage_path)
	if not text.is_empty():
		var data = JSON.parse_string(text)
		if valid(data):
			snapshot = data
			_last_json = text
			status = "已自動儲存"
		else:
			status = "存檔無法讀取，可開始新旅程"

func valid(data) -> bool:
	if not data is Dictionary or data.get("version") != 1:
		return false
	if data.get("scene") not in [TOWN, WATER] or not data.get("position") is Array or data.position.size() != 2:
		return false
	for number in data.position:
		if not (number is float or number is int) or not is_finite(float(number)) or absf(number) > 10000:
			return false
	if not data.get("flags") is Dictionary or not data.get("items") is Array or not data.get("appearance") is Dictionary:
		return false
	if not data.get("stage") is float and not data.get("stage") is int:
		return false
	if data.stage < 0 or data.stage > 7 or not data.get("quest_no") is float and not data.get("quest_no") is int:
		return false
	if data.quest_no < 0 or data.quest_no > 6 or not data.get("quest_title") is String or not data.get("objective") is String:
		return false
	if data.get("water_level") not in ["high", "mid", "low"]:
		return false
	for item in data.items:
		if not item is String or not InventoryManager.item_data.has(item):
			return false
	for value in data.flags.values():
		if not (value is bool or value is float or value is int or value is String):
			return false
	return true

func has_save() -> bool:
	return not snapshot.is_empty()

func _apply(data: Dictionary) -> void:
	QuestManager.flags = data.get("flags", {}).duplicate(true)
	QuestManager.stage = int(data.get("stage", 0))
	QuestManager.quest_no = int(data.get("quest_no", 0))
	QuestManager.quest_title = data.get("quest_title", "")
	QuestManager.objective = data.get("objective", "")
	QuestManager.water_level = data.get("water_level", "mid")
	InventoryManager.items.assign(data.get("items", []))
	var appearance: Dictionary = data.get("appearance", _defaults)
	for key in _defaults:
		var options_key: String = "tool_options" if key == "current_tool" else key + "_options"
		var value = appearance.get(key, _defaults[key])
		CharacterManager.set(key, value if value in CharacterManager.get(options_key) else _defaults[key])
	CharacterManager.appearance_changed.emit()
	CharacterManager.tool_changed.emit(CharacterManager.current_tool)
	QuestManager.changed.emit()

func start_new() -> void:
	_restoring = true
	session_active = true
	Journey.reset()
	_apply({})
	await SceneChanger.change_scene(TOWN, TOWN_SPAWN)
	_restoring = false
	_last_json = ""
	save_now()

func resume_game() -> void:
	if not has_save():
		return
	_restoring = true
	session_active = true
	_apply(snapshot)
	await SceneChanger.change_scene(snapshot.scene, resume_position(snapshot))
	_restoring = false
	save_now()

func resume_position(data: Dictionary) -> Vector2:
	if data.scene == TOWN and data.get("map", "") != MAP_REV:
		return TOWN_SPAWN
	return Vector2(data.position[0], data.position[1])

func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= 1.0:
		_elapsed = 0.0
		save_now()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		save_now()

func save_now() -> bool:
	if not session_active or _restoring or DialogueManager.is_active or SceneChanger.is_transitioning:
		return false
	var scene := get_tree().current_scene
	if scene == null or scene.scene_file_path not in [TOWN, WATER]:
		return false
	var player := scene.get_node_or_null("Player") as CharacterBody2D
	if player == null or player.is_moving or not _free(player, player.global_position):
		return false
	var appearance := {}
	for key in _defaults:
		appearance[key] = CharacterManager.get(key)
	var data := {"version": 1, "scene": scene.scene_file_path,
		"position": [player.global_position.x, player.global_position.y],
		"map": MAP_REV, "flags": QuestManager.flags.duplicate(true), "stage": QuestManager.stage,
		"quest_no": QuestManager.quest_no, "quest_title": QuestManager.quest_title,
		"objective": QuestManager.objective, "water_level": QuestManager.water_level,
		"items": InventoryManager.items.duplicate(), "appearance": appearance}
	var encoded := JSON.stringify(data)
	if encoded == _last_json:
		return true
	var ok := true
	if storage_enabled:
		if OS.has_feature("web"):
			var result = JavaScriptBridge.eval("try { localStorage.setItem('" + KEY + "', " + JSON.stringify(encoded) + "); true; } catch(e) { false; }", true)
			ok = result == true
		else:
			var file := FileAccess.open(storage_path + ".tmp", FileAccess.WRITE)
			ok = file != null
			if file:
				file.store_string(encoded)
				file.flush()
				ok = file.get_error() == OK
				file.close()
				if ok:
					ok = DirAccess.rename_absolute(storage_path + ".tmp", storage_path) == OK
	if ok:
		snapshot = data
		_last_json = encoded
	status = "已自動儲存" if ok else "無法儲存，請保留此頁面"
	changed.emit()
	return ok

func _free(player: CharacterBody2D, point: Vector2) -> bool:
	var base := get_tree().current_scene.get_node_or_null("MapLayered/Base") as Sprite2D
	if base and not (base.global_transform * base.get_rect()).grow(-12).has_point(point):
		return false
	var shape: CollisionShape2D = player.get_node("CollisionShape2D")
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape.shape
	var transform := player.global_transform
	transform.origin = point
	query.transform = transform * shape.transform
	query.collision_mask = player.collision_mask
	query.exclude = [player.get_rid()]
	return player.get_world_2d().direct_space_state.intersect_shape(query).is_empty()

func safe_position(player: CharacterBody2D, wanted: Vector2) -> Vector2:
	var snapped := wanted.snapped(Vector2(32, 32))
	if _free(player, snapped):
		return snapped
	# Search near the requested checkpoint first; then use the known map arrival.
	for radius in range(1, 17):
		for x in range(-radius, radius + 1):
			for y in range(-radius, radius + 1):
				if maxi(absi(x), absi(y)) != radius:
					continue
				var point := snapped + Vector2(x, y) * 32
				if _free(player, point):
					return point
	return Vector2(576, 448) if get_tree().current_scene.scene_file_path == WATER else TOWN_SPAWN
