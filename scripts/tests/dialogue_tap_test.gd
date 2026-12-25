extends SceneTree
var failures := 0
var dm: Node
var ended := 0
var chosen := -1
func _initialize() -> void:
	call_deferred("run")
func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1
func mouse(point: Vector2, pressed: bool, device: int = -1) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.device = device
	event.position = point
	event.pressed = pressed
	root.push_input(event, true)
func tap(point: Vector2) -> void:
	# push_input bypasses OS emulation: reproduce touch plus synthesized mouse.
	var event := InputEventScreenTouch.new()
	event.index = 0
	event.position = point
	event.pressed = true
	root.push_input(event, true)
	mouse(point, true)
	event.pressed = false
	root.push_input(event, true)
	mouse(point, false)
func text_point() -> Vector2:
	return dm._label.get_global_rect().get_center()
func run() -> void:
	dm = root.get_node("DialogueManager")
	dm.dialogue_ended.connect(func(): ended += 1)
	dm.choice_made.connect(func(i): chosen = i)
	root.size = Vector2i(640, 1385)
	root.content_scale_size = root.size
	root.get_node("TouchControls").set_enabled(true)
	root.get_node("Language").set_language("zh_Hant", false)
	dm.show_dialogue("點對話框可以閱讀下一段。".repeat(35))
	await process_frame
	var page: String = dm._full_text
	var remaining: int = dm._pages.size()
	check(remaining > 0, "long dialogue has multiple pages")
	tap(text_point())
	check(not dm._typing and dm._full_text == page and dm._pages.size() == remaining, "one emulated touch reveals text without double advancing")
	tap(text_point())
	check(dm._typing and dm._pages.size() == remaining - 1 and ended == 0, "second tap advances exactly one page")
	# A drag across the panel should not finish or skip dialogue.
	var point := text_point()
	mouse(point, true)
	var motion := InputEventMouseMotion.new()
	motion.position = point + Vector2(70, 0)
	motion.device = -1
	root.push_input(motion, true)
	mouse(motion.position, false)
	check(dm._typing, "drag across text does not advance")
	mouse(point, false)
	check(dm._typing, "release without press does not advance")
	# Portrait and whitespace belong to the same tap surface.
	dm.show_dialogue("你好，這是一段測試文字。", load("res://assets/characters/coco/portrait.png"))
	await process_frame
	tap(dm._image_frame.get_global_rect().get_center())
	check(not dm._typing and dm.is_active, "portrait tap reveals the current text")
	tap(dm._panel.get_global_rect().end - Vector2(8, 8))
	check(not dm.is_active and ended == 1, "panel margin tap closes final page once")
	# Choice prompt may be revealed by tapping, but never auto-confirms an answer.
	dm.choose("請選擇想做的事。", ["第一個選項", "第二個選項"])
	await process_frame
	tap(text_point())
	check(dm._choosing and not dm._typing and chosen == -1, "tap reveals choices without confirming one")
	await process_frame
	tap(text_point())
	check(dm.is_active and dm._choosing and chosen == -1, "tapping choice question does not select default answer")
	tap(dm._choice_buttons[1].get_global_rect().get_center())
	check(chosen == 1 and not dm.is_active, "choice button still selects the touched answer")
	# Existing interaction key remains available.
	dm.show_dialogue("鍵盤與互動按鈕仍然保留。")
	var key := InputEventAction.new()
	key.action = "interact"
	key.pressed = true
	dm._input(key)
	check(not dm._typing and dm.is_active, "interact still reveals text")
	dm._input(key)
	check(not dm.is_active, "interact still closes dialogue")
	print("DIALOGUE TAP TEST: ", failures, " failures")
	quit(failures)
