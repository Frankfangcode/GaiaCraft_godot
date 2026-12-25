extends SceneTree
var failures := 0
func _initialize() -> void:
	call_deferred("run")
func check(ok: bool, message: String) -> void:
	print("PASS " if ok else "FAIL ", message)
	if not ok:
		failures += 1
func settle() -> void:
	await physics_frame
	await physics_frame
	await process_frame
func shot(name: String) -> void:
	if "--capture" not in OS.get_cmdline_user_args():
		return
	await create_timer(0.2).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/adventure-" + name + ".png")
func run() -> void:
	var save := root.get_node("SaveGame")
	var guide := root.get_node("AdventureGuide")
	var qm := root.get_node("QuestManager")
	var inv := root.get_node("InventoryManager")
	var dm := root.get_node("DialogueManager")
	root.size = Vector2i(640, 1385)
	root.content_scale_size = root.size
	root.get_node("TouchControls").set_enabled(true)
	check(not save.storage_enabled and not save.has_save(), "test isolates player save")
	await save.start_new()
	await settle()
	guide.refresh()
	var walker := current_scene.get_node("Player")
	walker.set_physics_process(false)
	for target_name in ["Turtle_1", "Turtle_2", "Turtle_3", "Turtle_4", "Turtle_5", "Azalea_1", "Azalea_2", "Azalea_3", "Azalea_4", "TrapCage_1", "TrapCage_2", "WaterGauge", "Grandpa"]:
		var target := current_scene.get_node(target_name)
		walker.navigator.request(target.global_position, target)
		for i in range(600):
			await physics_frame
			if not walker.navigator._pending and not walker.navigator.searching:
				break
		check(walker.navigator.active and not walker.navigator.searching, "guide destination reachable: " + target_name)
		walker.navigator.cancel()
	walker.set_physics_process(true)
	check(guide.tutorial_step() == 0 and guide.info.point == guide.coco_marker(), "new journey begins with ground tap lesson")
	await shot("tutorial-zh")
	root.get_node("Language").set_language("en", false)
	await shot("tutorial-en")
	root.size = Vector2i(844, 390)
	root.content_scale_size = root.size
	await create_timer(0.3).timeout
	await shot("tutorial-landscape")
	root.size = Vector2i(640, 1385)
	root.content_scale_size = root.size
	await create_timer(0.2).timeout
	guide.lead()
	await create_timer(0.7).timeout
	check(guide.tutorial_step() == 1, "actual walking completes first lesson")
	guide.lead()
	await create_timer(0.7).timeout
	check(dm.is_active and guide.tutorial_step() == 2, "Coco conversation teaches dialogue tap")
	await shot("dialogue-lesson")
	guide.dialogue_tapped()
	check(guide.tutorial_step() == 3, "dialogue tap completes tutorial")
	# Do not commit a reward until the current dialogue transaction is complete.
	inv.add_item("Turtle_Blessing")
	check(not save.save_now(), "active dialogue blocks partial save")
	dm._pending_options.clear()
	dm._pages.clear()
	dm.is_active = false
	dm._typing = false
	dm._panel.hide()
	qm.set_flag("coco_rescued")
	qm.set_flag("hometown_heard")
	qm.stage = 4
	qm.set_quest(4, "拆除捕獸籠", "到北邊茶山步道找出 2 個捕獸籠（0/2）並拆除")
	qm.set_flag("trap_removed_TrapCage_1")
	qm.set_flag("traps_removed", 1)
	root.get_node("CharacterManager").set_outfit("Outfit_Dungarees_Red")
	check(save.save_now(), "complete progress saves")
	save.storage_path = "res://build/adventure-test-save.json"
	save.storage_enabled = true
	save._last_json = ""
	check(save.save_now(), "native save writes atomically")
	check(save.valid(JSON.parse_string(FileAccess.get_file_as_string(save.storage_path))), "native saved file can be read and validated")
	save.storage_enabled = false
	var checkpoint: Dictionary = JSON.parse_string(JSON.stringify(save.snapshot))
	check(save.valid(checkpoint), "serialized save validates")
	check(not save.valid({"version": 2}) and not save.valid({"version": 1, "scene": "bad"}), "corrupt and unsupported saves rejected")
	guide.refresh()
	check(guide.info.target == "TrapCage_2", "guide skips removed trap")
	await shot("patrol-guide")
	qm.flags.clear()
	inv.items.clear()
	qm.stage = 0
	save.snapshot = checkpoint
	await save.resume_game()
	await settle()
	check(qm.stage == 4 and qm.count("traps_removed") == 1 and inv.has_item("Turtle_Blessing"), "continue restores quest and inventory")
	check(root.get_node("CharacterManager").outfit == "Outfit_Dungarees_Red", "continue restores appearance")
	check(current_scene.get_node_or_null("TrapCage_1") == null, "removed trap stays removed on reload")
	var player: CharacterBody2D = current_scene.get_node("Player")
	var safe: Vector2 = save.safe_position(player, Vector2(360, 820))
	check(save._free(player, safe) and safe == safe.snapped(Vector2(32, 32)), "blocked checkpoint resolves to safe grid position")
	qm.stage = 1
	qm.flags.clear()
	qm.set_flag("tutorial_done")
	qm.set_flag("turtle_done_t1")
	guide.refresh()
	check(guide.info.target.begins_with("Turtle_") and guide.info.target != "Turtle_1", "guide targets unchecked turtle")
	# Save and resume underwater without replaying the dive transition.
	await root.get_node("SceneChanger").change_scene(save.WATER, Vector2(576, 448))
	await settle()
	inv.add_item("Iron_Tea_Can")
	qm.set_flag("read_Memory_Blackboard")
	check(save.save_now(), "underwater checkpoint saves")
	checkpoint = JSON.parse_string(JSON.stringify(save.snapshot))
	guide.refresh()
	check(guide.info.target == "Memory_Genealogy", "underwater guide advances to unread memory")
	save.snapshot = checkpoint
	await save.resume_game()
	await settle()
	check(current_scene.scene_file_path == save.WATER and current_scene.get_node_or_null("IronTeaCan") == null, "continue stays underwater without respawning collected item")
	qm.set_flag("read_Memory_Genealogy")
	guide.refresh()
	check(guide.info.target == "TeleportToSurface", "completed underwater route leads back to shore")
	# Title can continue or ask before replacing the existing slot.
	save.session_active = false
	await change_scene_to_file("res://scenes/main/TitleScene.tscn")
	await settle()
	var title := current_scene
	check(title._menu.get_child(0).text == "繼續冒險", "title offers continue when save exists")
	await create_timer(1.8).timeout
	await shot("continue-title")
	title._ask_new_game()
	check(title._confirm.visible and not title._started and save.snapshot == checkpoint, "new game asks before replacing saved progress")
	await shot("confirm-new")
	title._confirm.hide()
	print("ADVENTURE TEST: ", failures, " failures")
	quit(failures)
