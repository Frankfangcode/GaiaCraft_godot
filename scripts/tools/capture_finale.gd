extends SceneTree
## 錄結尾演出的幾個時間點：-- out=資料夾 times=4,9,14,30,45
func _initialize() -> void:
	call_deferred("run")

func _arg(key: String, default: String = "") -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(key + "="):
			return a.substr(key.length() + 1)
	return default

func run() -> void:
	root.get_node("Language").set_language(_arg("lang", "zh_Hant"), false)
	root.get_node("SaveGame").session_active = true
	var qm := root.get_node("QuestManager")
	qm.stage = 7
	qm.set_flag("next_step_choice", 3)
	qm.set_flag("tutorial_done", true)
	var journey := root.get_node("Journey")
	for id in load("res://scripts/ai/FieldMemory.gd").ids():
		journey.lanterns[id] = {"warm": true}
	journey.letter = {"title": "水底寮的約定", "text": "", "offline": true}
	var out := _arg("out", "res://.screenshots/finale")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	var town: Node2D = load("res://scenes/main/TownMapScene.tscn").instantiate()
	root.add_child(town)
	current_scene = town
	await create_timer(0.5).timeout
	var finale := root.get_node("Finale")
	var scale := float(_arg("speed", "1"))
	finale.time_scale = scale
	finale.play()
	var start := Time.get_ticks_msec()
	for t in _arg("times", "4,9,14,30").split(","):
		while (Time.get_ticks_msec() - start) / 1000.0 < float(t):
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("f%s.png" % t))
		print("saved ", t)
	quit()
