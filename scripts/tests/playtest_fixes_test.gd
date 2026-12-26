extends SceneTree
## 2026-12-27 試玩檢核找到的問題，每一項都先重現過，這裡防止再壞。
var fails := 0

func check(ok: bool, what: String) -> void:
	print("  %s   %s" % ["ok" if ok else "FAIL", what])
	if not ok:
		fails += 1

func press(action: String) -> void:
	for down in [true, false]:
		var ev := InputEventAction.new()
		ev.action = action
		ev.pressed = down
		Input.parse_input_event(ev)
		await process_frame

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var language := root.get_node("Language")
	language.set_language("zh_Hant", false)
	var dm := root.get_node("DialogueManager")
	var qm := root.get_node("QuestManager")
	var guide := root.get_node("AdventureGuide")
	var journey := root.get_node("Journey")
	var touch := root.get_node("TouchControls")
	var inventory := root.get_node("InventoryUI")
	root.get_node("SaveGame").session_active = true
	var scene: Node = load("res://scenes/main/TownMapScene.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	await create_timer(0.4).timeout

	print("[教學] 等字跑完才按 Z，也要往下走")
	qm.set_flag("tutorial_walked")
	qm.set_flag("tutorial_talked")
	check(guide.tutorial_step() == 2, "教學在第 3 步")
	dm.show_dialogue("你好。")
	await create_timer(0.6).timeout
	check(not dm._typing, "字已經跑完")
	await press("interact")
	check(guide.tutorial_step() == 3 and not dm.is_active, "按 Z 關掉對話，教學完成")

	print("[連按] 對話剛關掉時多按的 Z 不會重開")
	var coco: Node = scene.get_node("Coco")
	scene.get_node("Player").global_position = coco.global_position + Vector2(-32, 0)
	await create_timer(0.2).timeout
	dm.show_dialogue("一句話。")
	await create_timer(0.5).timeout
	await press("interact")
	await press("interact")
	check(not dm.is_active, "緊接著的第二下被吃掉")
	await create_timer(0.35).timeout

	print("[背包] 對話中按 I 不打開")
	dm.show_dialogue("說話中。")
	inventory._toggle()
	check(not inventory.is_open and not paused, "背包沒有蓋住對話")
	await create_timer(0.5).timeout
	await press("interact")

	print("[嚮導] 巡守做完就指向約定；寫完約定不再叫人拍照")
	qm.set_flag("coco_rescued")
	qm.stage = 7
	journey.camera_given = true
	journey.photos = []
	journey.letter = {}
	guide.refresh()
	check(guide.info.title == "水底寮的約定", "巡守做完：%s" % guide.info.title)
	journey.letter = {"title": "信", "text": "內容"}
	guide.refresh()
	check(guide.info.title != "巡守相機", "寫完信之後：%s" % guide.info.title)

	print("[換頁] 第二頁不以空白行開頭")
	dm._display_page("\n\n第二頁的字", null)
	check(dm._label.text == "第二頁的字", "開頭的空白行拿掉")
	dm._finish_typing()
	dm._pages.clear()
	dm._close()

	print("[橫式手機] 對話時操作區讓位，選單看得到全部選項")
	root.size = Vector2i(1039, 480)
	root.content_scale_size = Vector2i(1039, 480)
	touch.set_enabled(true)
	await process_frame
	dm.set_speaker("阿公")
	dm.choose("阿公：阿安啊，今天要做什麼？", ["陪阿公坐一下", "巡守任務", "巡守相機", "寫下我們的約定", "先不用"])
	await create_timer(1.6).timeout
	for i in 4:
		await process_frame
	var shown := 0
	for b: Button in dm._choice_buttons:
		if dm._choice_scroll.get_global_rect().grow(2).encloses(b.get_global_rect()):
			shown += 1
	check(shown == 5, "五個選項全部看得到（%d）" % shown)
	check(dm._choice_scroll.scroll_vertical == 0, "停在第一項")
	dm._confirm_choice(4)
	touch.set_enabled(false)

	print("[水底] 走不出地圖")
	scene.queue_free()
	await process_frame
	var water: Node = load("res://scenes/main/WatermapScene.tscn").instantiate()
	root.add_child(water)
	current_scene = water
	await create_timer(0.4).timeout
	var player: Node2D = water.get_node("Player")
	var camera: Camera2D = player.get_node("Camera2D")
	check(not player.can_step_from(Vector2(camera.limit_left + 16, player.position.y), Vector2.LEFT), "左邊界擋住")
	check(not player.can_step_from(Vector2(camera.limit_right - 16, player.position.y), Vector2.RIGHT), "右邊界擋住")

	print("[英文離線] 點建議問題能亮燈，回答是英文")
	language.set_language("en", false)
	for t in FieldMemory.TOPICS:
		var res: Dictionary = FieldMemory.offline_reply(language.text(t.hint), [])
		check(res.topic == t.id, "%s 亮對燈" % t.id)
		check(not _has_chinese(res.reply), "%s 的回答沒有中文" % t.id)
	qm.stage = 7
	var letter: Dictionary = load("res://scripts/ai/EndingLetter.gd").offline_letter("bring a water bottle")
	check(not _has_chinese(letter.text), "英文的信沒有中文")
	check(FieldMemory.offline_reply("I want to die", []).reply.contains("1925"), "英文求救訊息仍給專線")
	language.set_language("zh_Hant", false)

	print("== 結果：%s" % ("全部通過" if fails == 0 else "%d 項失敗" % fails))
	quit(0 if fails == 0 else 1)

func _has_chinese(text: String) -> bool:
	for ch in text:
		var code := ch.unicode_at(0)
		if code >= 0x4E00 and code <= 0x9FFF:
			return true
	return false
