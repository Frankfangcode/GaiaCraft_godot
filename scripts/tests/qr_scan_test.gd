extends SceneTree

var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	print("PASS " if ok else "FAIL ", message)
	if not ok:
		failures += 1

func run() -> void:
	root.get_node("Language").set_language("zh_Hant", false)   # 比對的是中文原文，不看作業系統語言
	var qr = root.get_node("QRScanManager")
	var quest = root.get_node("QuestManager")
	var inventory = root.get_node("InventoryManager")
	quest.flags.clear()
	inventory.items.clear()

	var parsed: Dictionary = qr.parse_payload("https://play.gaiacraft.tw/scan?s=st05&k=K7M2P9QX")
	check(parsed.get("station") == "st05", "reads station from system-camera URL")
	check(parsed.get("key") == "K7M2P9QX", "reads eight-character key")
	var pages_parsed: Dictionary = qr.parse_payload("https://frankfangcode.github.io/GaiaCraft_godot/scan/?s=st05&k=K7M2P9QX")
	check(pages_parsed.get("station") == "st05", "accepts the deployed GitHub Pages scan URL")
	check(qr.parse_payload("https://example.com/not-ours?s=st05&k=K7M2P9QX").is_empty(), "rejects non-Gaia path")
	check(qr.parse_payload("https://example.com/scan?s=st05&k=K7M2P9QX").is_empty(), "rejects copied key on an untrusted domain")
	qr.capture_launch_url("https://html-classic.itch.zone/html/123/index.html?v=1")
	check(qr._pending_launch_url.is_empty(), "normal itch iframe URL is not treated as a scanned code")
	qr.capture_launch_url("https://play.gaiacraft.tw/scan?s=st05&k=K7M2P9QX")
	check(not qr._pending_launch_url.is_empty(), "system-camera scan URL is queued until the save resumes")
	qr._pending_launch_url = ""

	check(qr.validate_payload("https://play.gaiacraft.tw/scan?s=st05&k=K7M2P9QX") == "task_inactive", "requires Coco task")
	quest.set_flag("coco_rescued")
	quest.set_flag("qr_task_station", "st05")
	check(qr.validate_payload("plain text") == "not_gaia", "rejects unrelated QR")
	check(qr.validate_payload("https://play.gaiacraft.tw/scan?s=st03&k=K7M2P9QX") == "wrong_station", "rejects another station")
	check(qr.validate_payload("https://play.gaiacraft.tw/scan?s=st05&k=AAAAAAAA") == "invalid_key", "rejects changed key")
	check(qr.validate_payload("https://play.gaiacraft.tw/scan?s=st05&k=K7M2P9QX") == "valid", "accepts current station and key")

	check(qr.confirm_validated_scan() == "not_validated", "cannot unlock before validation")
	check(qr.accept_scan("https://play.gaiacraft.tw/scan?s=st05&k=K7M2P9QX") == "validated", "scan and unlock remain separate steps")
	check(not inventory.has_item("Turtle_Blessing"), "validation does not unlock item yet")
	check(qr.answer_quiz(0) == "wrong_answer", "wrong turtle can be retried")
	check(not inventory.has_item("Turtle_Blessing"), "wrong answer does not unlock item")
	check(qr.answer_quiz(1) == "unlocked", "choosing the food snake turtle unlocks station")
	check(qr._reward_card.visible and qr._reward_description.text.contains("第 5 站"), "unlock card shows the item description")
	root.size = Vector2i(640, 480)
	root.content_scale_size = root.size
	qr._layout_task_panel()
	await process_frame
	var reward_rect: Rect2 = qr._reward_card.get_global_rect()
	check(reward_rect.position.x >= 0 and reward_rect.end.x <= root.size.x, "reward card stays inside desktop viewport")
	root.size = Vector2i(640, 1385)
	root.content_scale_size = root.size
	root.get_node("TouchControls").set_enabled(true)
	qr._layout_task_panel()
	await process_frame
	reward_rect = qr._reward_card.get_global_rect()
	check(reward_rect.position.x >= 0 and reward_rect.end.x <= root.size.x and reward_rect.position.y > 150, "reward card fits below mobile guide area")
	check(inventory.has_item("Turtle_Blessing"), "turtle token enters inventory")
	check(quest.flag("qr_unlocked_st05") == true, "station unlock is persisted in quest flags")
	check(quest.flag("qr_unlocked_st05_at", "").length() > 0, "unlock time is recorded")
	check(quest.flag("qr_player_id", "").length() == 8, "anonymous player or group ID is recorded")
	check(qr.accept_scan("https://play.gaiacraft.tw/scan?s=st05&k=K7M2P9QX") == "duplicate", "repeat scan does not issue another reward")
	check(inventory.items.count("Turtle_Blessing") == 1, "reward remains unique")

	print("QR SCAN: ", failures, " failures")
	quit(failures)
