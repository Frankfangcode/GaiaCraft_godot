extends SceneTree
## 截圖工具（需要真的繪圖後端；Linux 用 xvfb-run）：
##   godot --path . --rendering-driver opengl3 --script res://scripts/tools/capture_world.gd -- out=<資料夾> spots=name:x,y;name:x,y [hud=0] [clock=19.5] [lang=en]
## 把玩家放到指定的世界座標各拍一張 640×480。沒給 spots 就拍 world_anchors.json 裡的每個劇情點。

func _initialize() -> void:
	call_deferred("run")

func _arg(key: String, default: String = "") -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(key + "="):
			return a.substr(key.length() + 1)
	return default

func shot(path: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
	print("saved ", path)

func run() -> void:
	var out := _arg("out", "res://.screenshots")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	root.get_node("Language").set_language(_arg("lang", "zh_Hant"), false)
	root.get_node("SaveGame").session_active = _arg("session", "1") == "1"
	root.get_node("QuestManager").set_flag("tutorial_done", true)
	if _arg("wide") == "1":
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var qm := root.get_node("QuestManager")
	for f in _arg("flags").split(",", false):
		qm.set_flag(f, true)
	if not _arg("stage").is_empty():
		qm.stage = int(_arg("stage"))
	var journey := root.get_node("Journey")
	for i in range(int(_arg("lit", "0"))):
		journey.lanterns[load("res://scripts/ai/FieldMemory.gd").ids()[i]] = {"warm": true}
	var town: Node2D = load("res://scenes/main/TownMapScene.tscn").instantiate()
	root.add_child(town)
	current_scene = town
	await process_frame
	var player: CharacterBody2D = town.get_node("Player")
	player.set_physics_process(false)
	var cam: Camera2D = player.get_node("Camera2D")
	var atmo := root.get_node_or_null("Atmosphere")
	if atmo and not _arg("clock").is_empty():
		atmo.set_clock(float(_arg("clock")), true)
	if _arg("hud", "1") == "0":
		for n in ["QuestHUD", "GameFeel", "AdventureGuide", "TouchControls", "LanguageMenu", "FieldBook"]:
			var a := root.get_node_or_null(n)
			if a:
				for c in a.get_children():
					if c is CanvasLayer:
						c.visible = false
				a.set_process(false)
	if _arg("player", "1") == "0":
		player.visible = false
	var spots: Array = []
	var raw := _arg("spots")
	if raw.is_empty():
		var anchors: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://map-source/world_anchors.json"))
		for key in anchors:
			if anchors[key].size() == 2 and not key in ["map_size", "sunken_focus", "turtle_focus"]:
				spots.append([key, Vector2(anchors[key][0], anchors[key][1] + 32)])
	else:
		for part in raw.split(";", false):
			var kv := part.split(":")
			var xy := kv[1].split(",")
			spots.append([kv[0], Vector2(float(xy[0]), float(xy[1]))])
	for s in spots:
		player.position = s[1]
		cam.reset_smoothing()
		await create_timer(float(_arg("wait", "0.8"))).timeout
		await shot(out.path_join(s[0] + ".png"))
	quit()
