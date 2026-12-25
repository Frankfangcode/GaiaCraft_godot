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
	await process_frame
	await process_frame

func run() -> void:
	root.get_node("Language").set_language("zh_Hant", false)
	root.size = Vector2i(640, 480)
	root.content_scale_size = root.size
	root.get_node("TouchControls").set_enabled(false)
	await root.get_node("SaveGame").start_new()
	await settle()
	var hud := root.get_node("QuestHUD")
	var guide := root.get_node("AdventureGuide")
	guide.refresh()
	hud._refresh()
	await settle()
	check(hud._title.get_line_count() == 1, "desktop guide title stays on one line")
	var toggles: Array = hud._panel.find_children("*", "Button", true, false).filter(
		func(button: Button): return button.text == "隱藏"
	)
	check(toggles.size() == 1, "visible guide has a hide button")
	if toggles.size() != 1:
		quit(failures)
		return
	var toggle: Button = toggles[0]
	var tutorial_step: int = guide.tutorial_step()
	check(is_instance_valid(guide._marker) and guide._marker.visible, "tutorial marker begins visible")
	toggle.pressed.emit()
	await settle()
	check(hud._panel.visible and toggle.text == "顯示指示", "hidden guide leaves a reopen button")
	var language_button: Button = root.get_node("LanguageMenu")._button
	check(absf(hud._panel.get_global_rect().end.x - language_button.get_global_rect().end.x) <= 2, "compact guide aligns with language button right edge (%s vs %s)" % [hud._panel.get_global_rect().end.x, language_button.get_global_rect().end.x])
	check(hud._panel.position.y >= language_button.get_global_rect().end.y, "compact guide sits below language button")
	check(hud._panel.size.x < 170 and not hud._obj.is_visible_in_tree(), "hidden guide no longer covers the map (width %s)" % hud._panel.size.x)
	check(toggle.size.x >= 100, "reopen button fills the compact panel")
	check(not guide._marker.visible, "hiding instructions also hides tutorial marker")
	check(guide.tutorial_step() == tutorial_step, "hiding keeps tutorial progress")
	toggle.pressed.emit()
	await settle()
	check(toggle.text == "隱藏" and hud._obj.visible, "reopen restores guide content")
	check(guide._marker.visible, "reopen restores tutorial marker")
	root.get_node("Language").set_language("en", false)
	await settle()
	check(toggle.text == "Hide", "English interface names the hide action")
	toggle.pressed.emit()
	await settle()
	check(toggle.text == "Show Guide", "English interface names the reopen action")
	root.size = Vector2i(640, 1385)
	root.content_scale_size = root.size
	root.get_node("TouchControls").set_enabled(true)
	hud._refresh()
	await settle()
	check(absf(hud._panel.get_global_rect().end.x - language_button.get_global_rect().end.x) <= 2 and hud._panel.size.x < 170, "touch layout aligns compact guide at the upper right")
	toggle.pressed.emit()
	await settle()
	check(hud._panel.get_global_rect().end.x <= root.size.x and hud._obj.is_visible_in_tree(), "touch layout can reopen the full guide")
	print("QUEST HUD TOGGLE TEST: ", failures, " failures")
	quit(failures)
