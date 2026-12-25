extends SceneTree
var failures := 0
var capture := false
func _initialize() -> void:
	capture = "--capture" in OS.get_cmdline_user_args()
	call_deferred("run")
func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1
func settle() -> void:
	for i in range(4):
		await process_frame
func shot(name: String) -> void:
	if not capture:
		return
	await create_timer(0.2).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/english-" + name + ".png")
func run() -> void:
	var language := root.get_node("Language")
	var dm := root.get_node("DialogueManager")
	var menu := root.get_node("LanguageMenu")
	root.size = Vector2i(640, 1385)
	root.content_scale_size = root.size
	root.get_node("TouchControls").set_enabled(true)
	language.set_language("en", false)
	check(language.text("龜的祝福") == "Turtle's Blessing", "item name translated")
	check(language.text("茶山步道上還有捕獸籠（1/2），找出來拆掉").contains("(1/2)"), "formatted counter translated")
	var title: Node = load("res://scenes/main/TitleScene.tscn").instantiate()
	root.add_child(title)
	current_scene = title
	await settle()
	check(not root.get_node("TouchControls")._root.visible, "title shows language selector without gameplay buttons")
	check(title.get_node("TitleBlock/Title").tr("水底寮的約定") == "The Promise of Shuidiliao", "automatic UI translation registered")
	menu.open()
	check(menu.is_open and paused and not title._started, "language menu pauses without starting title")
	await shot("language-menu")
	menu.close()
	language.set_language("zh_Hant", false)
	check(language.text("龜的祝福") == "龜的祝福", "switch back to Traditional Chinese")
	check(title.get_node("TitleBlock/Title").tr("水底寮的約定") == "水底寮的約定", "automatic UI returns to Chinese")
	language.set_language("en", false)
	await create_timer(1.8).timeout
	await shot("title")
	var sc := root.get_node("SceneChanger")
	var tap := InputEventScreenTouch.new()
	tap.position = Vector2(320, 690)
	tap.pressed = true
	root.push_input(tap, true)
	check(title._started and sc.is_transitioning, "touching title after language menu starts game")
	tap.pressed = false
	root.push_input(tap, true)
	if not sc.is_transitioning:
		quit(1)
		return
	while sc.is_transitioning:
		await process_frame
	current_scene.get_node("Player").set_physics_process(false)
	root.get_node("AdventureGuide").skip()
	var qm := root.get_node("QuestManager")
	qm.stage = 4
	qm.set_flag("language_test_flag", true)
	qm.set_quest(4, "拆除捕獸籠", "茶山步道上還有捕獸籠（1/2），找出來拆掉")
	root.get_node("InventoryManager").add_item("Turtle_Blessing")
	language.set_language("zh_Hant", false)
	language.set_language("en", false)
	check(qm.stage == 4 and qm.flag("language_test_flag"), "switching preserves quest progress")
	check(root.get_node("QuestHUD")._obj.text.contains("(1/2)"), "active objective refreshes in English")
	await settle()
	await shot("town")
	check(not root.get_node("QuestHUD")._panel.get_global_rect().intersects(menu._button.get_global_rect()), "quest HUD avoids language button")
	check(root.get_node("QuestHUD")._panel.size.y < 300, "quest HUD shrinks after translated text reflows")
	var tea := current_scene.get_node("MapLayered/Props/town_tea_shop")
	dm.set_speaker(tea.info_title)
	dm.show_dialogue(tea.info_description)
	dm._finish_typing()
	await settle()
	check(dm._full_text.begins_with("This old Yongan"), "landmark description translated before pagination")
	check(dm._speaker.text == "Qianshan Tea Shop", "speaker translated")
	await shot("tea")
	while dm.is_active:
		dm._finish_typing()
		dm._close()
	var inv := root.get_node("InventoryUI")
	inv._toggle()
	await settle()
	inv._selected_item = "Turtle_Blessing"
	inv._refresh_description()
	check(inv._desc_label.text.begins_with("Turtle Token"), "English inventory description")
	language.set_language("zh_Hant", false)
	check(inv._desc_label.text.begins_with("食蛇龜信物"), "open inventory switches back")
	language.set_language("en", false)
	await settle()
	await shot("inventory")
	inv._toggle()
	root.get_node("CharacterCreatorUI")._toggle()
	await settle()
	await shot("appearance")
	root.get_node("CharacterCreatorUI")._toggle()
	print("LANGUAGE TEST: ", failures, " failures")
	quit(failures)
