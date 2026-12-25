extends SceneTree

var failures := 0
var checks := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ", message)

func settle() -> void:
	for i in range(3):
		await process_frame

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	root.get_node("Language").set_language("zh_Hant", false)
	root.size = Vector2i(640, 480)
	root.content_scale_size = root.size
	root.get_node("TouchControls").set_enabled(false)
	await settle()

	var dm := root.get_node("DialogueManager")
	var water_text := "【翡翠水庫 水位計】\n觀測紀錄：約 62%（枯水期）\n這是遊戲設定，非即時水庫資料。\n\n這座水庫供應大台北好幾百萬人每天用的自來水。"
	dm.show_dialogue(water_text)
	dm._finish_typing()
	await settle()
	check(dm._full_text + "".join(dm._pages) == water_text, "raw pages preserve the intentional paragraph break")
	check(not dm._label.text.ends_with("\n"), "visible water-gauge page does not reserve blank lines at the page bottom")
	dm._pages.clear()
	dm._close()

	dm.show_notice("撿到了「學生證」！")
	dm._finish_typing()
	await settle()
	check(not dm._speaker.visible, "item pickup notice does not show a detached dialogue speaker tab")
	check(dm._panel.get_global_rect().grow(-8).encloses(dm._label.get_global_rect()), "item pickup text stays inside its notice panel")
	dm._close()

	# A following character dialogue must restore its speaker tab, including on
	# the tall mobile canvas where the bottom controls reserve extra space.
	root.get_node("Language").set_language("en", false)
	root.size = Vector2i(640, 1385)
	root.content_scale_size = root.size
	root.get_node("TouchControls").set_enabled(true)
	await settle()
	dm.set_speaker("阿公")
	dm.show_dialogue("阿公：最後一件事，去觀景台看「水位計」，記下今天水庫的水位，順便看看水位高低會有什麼不一樣。\n這也是每天要記的。")
	dm._finish_typing()
	await settle()
	check(dm._speaker.visible, "dialogue after an item notice restores the speaker tab")
	check(dm._label.get_minimum_size().y <= dm._label.size.y + 0.1, "translated mobile dialogue lines fit their text area")
	check(dm._panel.get_global_rect().end.y <= root.get_visible_rect().size.y - dm._touch_reserved_height(), "mobile dialogue stays above touch controls")
	dm._close()

	print("DIALOGUE TEXT LAYOUT TEST: ", failures, " failures / ", checks, " checks")
	quit(1 if failures else 0)
