extends SceneTree
var failures := 0
var checks := 0
var capture := false

func _initialize() -> void:
	capture = "--capture" in OS.get_cmdline_user_args()
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ", message)

func settle() -> void:
	for i in range(3):
		await process_frame

func check_page(dm: Node, label: String) -> void:
	var panel: Rect2 = dm._panel.get_global_rect()
	var text: Rect2 = dm._label.get_global_rect()
	check(panel.grow(-8).encloses(text), label + " text control contained in paper")
	check(dm._label.get_minimum_size().y <= dm._label.size.y + 0.1, label + " all wrapped lines fit")
	check(panel.position.y >= 16, label + " paper stays below screen top")
	check(panel.end.y <= root.get_visible_rect().size.y - dm._touch_reserved_height(), label + " above touch controls")
	for i in range(dm._label.text.length()):
		var bounds: Rect2 = dm._label.get_character_bounds(i)
		if bounds.size == Vector2.ZERO:
			continue
		bounds.position += dm._label.global_position
		check(panel.grow(-6).encloses(bounds), label + " glyph " + str(i) + " contained")

func shot(name: String) -> void:
	if not capture:
		return
	await create_timer(0.16).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/dialogue-" + name + ".png")

func run() -> void:
	root.get_node("Language").set_language("en" if "--english" in OS.get_cmdline_user_args() else "zh_Hant", false)
	var dm := root.get_node("DialogueManager")
	var tc := root.get_node("TouchControls")
	var scene: Node2D = load("res://scenes/main/TownMapScene.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	scene.get_node("Player").set_physics_process(false)
	var descriptions: Array[String] = []
	for prop in get_nodes_in_group("map_info_props"):
		if not prop.info_description.is_empty():
			descriptions.append(prop.info_description)
	descriptions.append("超長中文介紹".repeat(100) + "\n\nEnglishWithoutAnySpaces".repeat(8))
	var portrait: Texture2D = load("res://assets/characters/coco/portrait.png")
	for mode in [Vector2i(640, 1385), Vector2i(1039, 480), Vector2i(640, 480)]:
		root.size = mode
		root.content_scale_size = mode
		tc.set_enabled(mode != Vector2i(640, 480))
		await settle()
		for source in descriptions:
			for image in [null, portrait]:
				dm.show_dialogue(source, image)
				var collected := ""
				var page_count := 0
				while dm.is_active and page_count < 200:
					dm._finish_typing()
					await settle()
					check_page(dm, str(mode))
					collected += dm._full_text
					page_count += 1
					if source == scene.get_node("MapLayered/Props/town_tea_shop").info_description and image == null and page_count == 1:
						await shot(str(mode.x) + "-" + str(mode.y))
					dm._close()
				check(collected == root.get_node("Language").text(source), "pagination preserves every translated character/newline")
		var options := ["這是很長的選項，文字必須換行並且完整留在白色背景裡。".repeat(3), "第二個選項", "第三個選項", "最後一個很長的選項，選取後必須自動捲動到可見的位置。".repeat(3)]
		dm.choose("這是非常長的問題，需要先閱讀全部內容，最後一頁才顯示答案。".repeat(8), options, portrait)
		var prompts := 0
		while not dm._choosing and prompts < 100:
			dm._finish_typing()
			await settle()
			check_page(dm, "choice prompt")
			if not dm._choosing:
				dm._close()
			prompts += 1
		check(dm._choosing, "long question reaches choices")
		await settle()
		check_page(dm, "choices")
		for button in dm._choice_buttons:
			check(button.size.y >= button.get_minimum_size().y, "wrapped option height fits")
			check(button.size.x <= dm._choice_scroll.size.x, "option width fits paper")
		dm._set_choice_index(options.size() - 1)
		await settle()
		var last: Rect2 = dm._choice_buttons[-1].get_global_rect()
		check(last.end.y <= dm._choice_scroll.get_global_rect().end.y + 1, "last option scrolls into view")
		await shot("choices-" + str(mode.x) + "-" + str(mode.y))
		dm._confirm_choice(options.size() - 1)
		check(not dm.is_active, "answer closes normally")
	# Reflow an already open page while preserving the complete unread text.
	dm.show_dialogue(descriptions[-1], portrait)
	dm._finish_typing()
	var unread: String = dm._full_text + "".join(dm._pages)
	root.size = Vector2i(640, 1385)
	root.content_scale_size = root.size
	tc.set_enabled(true)
	await settle()
	check(dm._full_text + "".join(dm._pages) == unread, "rotation preserves unread content")
	check_page(dm, "rotated")
	dm._pages.clear()
	dm._close()
	print("DIALOGUE LAYOUT TEST: ", failures, " failures / ", checks, " checks")
	quit(1 if failures else 0)
