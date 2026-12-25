extends SceneTree
## 截任意畫面：godot ... --script res://scripts/tools/capture_scene.gd -- scene=res://... out=檔名 wait=2 [lang=en] [flags=a,b] [book=passport]
func _arg(key: String, default: String = "") -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(key + "="):
			return a.substr(key.length() + 1)
	return default

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	root.get_node("Language").set_language(_arg("lang", "zh_Hant"), false)
	var qm := root.get_node("QuestManager")
	for f in _arg("flags").split(",", false):
		qm.set_flag(f, true)
	if _arg("ended") == "1":
		root.get_node("SaveGame").snapshot = {"flags": {"finale_seen": true}}
	if _arg("touch") == "1":
		root.get_node("TouchControls").set_enabled(true)
	if not _arg("size").is_empty():
		var wh := _arg("size").split("x")
		root.size = Vector2i(int(wh[0]), int(wh[1]))
		root.content_scale_size = root.size
	root.get_node("SaveGame").session_active = _arg("session", "0") == "1"
	var scene: Node = load(_arg("scene", "res://scenes/main/TitleScene.tscn")).instantiate()
	root.add_child(scene)
	current_scene = scene
	await create_timer(float(_arg("wait", "2"))).timeout
	if not _arg("clock").is_empty():
		root.get_node("Atmosphere").set_clock(float(_arg("clock")), true)
	if not _arg("book").is_empty():
		root.get_node("FieldBook").open(_arg("book"))
		await create_timer(0.6).timeout
	if not _arg("award").is_empty():
		root.get_node("Passport").award(_arg("award"))
		await create_timer(1.0).timeout
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_arg("out"))
	print("saved")
	quit()
