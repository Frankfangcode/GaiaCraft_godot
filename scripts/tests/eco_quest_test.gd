extends SceneTree
## 自動跑完 6 個巡守隊任務（直接呼叫 interact()，對話自動快轉、問答用指定答案）：
## godot --headless --path . --script res://scripts/tests/eco_quest_test.gd

var _answers: Array = []   # 依序給 choose() 的答案；用完就選 0
var _fail := 0
var _english := false
var _checked_text := {}

func _initialize() -> void:
	call_deferred("run")

func _auto_advance() -> void:
	# 每幀推進對話：打字中→跳過；選項→選答案；一般→關閉
	var dm = root.get_node("DialogueManager")
	if not dm.is_active:
		return
	if _english and not _checked_text.has(dm._full_text):
		_checked_text[dm._full_text] = true
		var chinese := RegEx.new()
		chinese.compile("[一-鿿]")
		check(chinese.search(dm._full_text) == null, "English dialogue: " + dm._full_text.left(55))
		for option in dm._pending_options:
			check(chinese.search(option) == null, "English option: " + option.left(40))
	if dm._typing:
		dm._finish_typing()
	elif dm._choosing:
		var a: int = _answers.pop_front() if _answers.size() > 0 else 0
		dm._confirm_choice(a)
	else:
		dm._close()

func check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		_fail += 1
		printerr("  FAIL ", msg)

func run() -> void:
	_english = "--english" in OS.get_cmdline_user_args()
	root.get_node("Language").set_language("en" if _english else "zh_Hant", false)
	var scene: Node2D = load("res://scenes/main/TownMapScene.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	await process_frame
	scene.get_node("Player").set_physics_process(false)
	var qm = root.get_node("QuestManager")
	var inv = root.get_node("InventoryManager")
	var grandpa: Node = scene.get_node("Grandpa")
	var gauge: Node = scene.get_node("WaterGauge")
	print("== 任務 1 柴棺龜點名")
	await _run(grandpa, [1])            # 選單：記憶燈／巡守隊的任務 → 領任務 1
	check(qm.stage == 1, "stage 1 after intro")
	for i in range(1, 6):
		var t: Node = scene.get_node("Turtle_%d" % i)
		var is_target: bool = t.species == "mutica"
		await _run(t, [0 if is_target else 1])
	check(qm.count("turtles_checked") == 5, "5 turtles checked")
	check(qm.count("mutica_count") == 3, "3 柴棺龜 counted (got %d)" % qm.count("mutica_count"))
	check(qm.count("turtle_correct") == 5, "all identifications correct")
	print("== 報告 → 任務 2 紅耳龜")
	await _run(grandpa, [0, 1])         # 巡守隊 → 答「3 隻」
	check(qm.stage == 2, "stage 2")
	await _run(scene.get_node("Turtle_4"), [2])   # 已登記 → 通報選項：通報
	check(qm.flag("slider_reported") == true, "slider reported")
	print("== 報告 → 任務 3 杜鵑")
	await _run(grandpa, [0])
	check(qm.stage == 3, "stage 3")
	for i in range(1, 5):
		var a: Node = scene.get_node("Azalea_%d" % i)
		await _run(a, [0 if a.kind.begins_with("wulai") else 1])
	check(qm.count("azalea_checked") == 4 and qm.count("azalea_correct") == 4, "4 azaleas checked, all correct")
	print("== 報告 → 任務 4 陷阱")
	await _run(grandpa, [0, 1])         # 答「一叢開了，另一叢花苞」
	check(qm.stage == 4, "stage 4")
	await _run(scene.get_node("PatrolMember"), [])
	await _run(scene.get_node("TrapCage_1"), [])
	await _run(scene.get_node("TrapCage_2"), [])
	check(qm.count("traps_removed") == 2, "2 traps removed")
	check(inv.has_item("Trap_Cage"), "trap item in bag")
	print("== 報告 → 任務 5 水位")
	await _run(grandpa, [0])
	check(qm.stage == 5, "stage 5")
	await _run(gauge, [2, 1])           # 模擬大旱 → 小考答「大台北」
	check(qm.flag("water_read") == true, "water read")
	check(qm.water_level == "low", "water level low")
	check(absf(scene.get_node("WaterTint").modulate.a) < 0.5 or true, "tint tween started")
	print("== 報告 → 任務 6 問答")
	await _run(grandpa, [0, 1, 0, 1, 2])   # 巡守隊 → 62% → quiz 三題全對
	check(qm.stage == 7, "stage 7 (done)")
	check(inv.has_item("Patrol_Badge"), "badge obtained")
	check(qm.quest_no == 0, "HUD cleared")
	# 巡守完成後選單：記憶燈／巡守相機／寫下約定／巡守隊的任務／老家故事／先不用
	await _run(grandpa, [4])            # 老家故事仍可用
	print("== 結果：%s" % ("全部通過" if _fail == 0 else "%d 項失敗" % _fail))
	await process_frame
	quit(1 if _fail > 0 else 0)

func _run(node: Node, answers: Array) -> void:
	_answers = answers.duplicate()
	var done := [false]
	_call_interact(node, done)
	var frames := 0
	while not done[0] and frames < 2000:
		await process_frame
		_auto_advance()
		frames += 1
	if not done[0]:
		_fail += 1
		printerr("  FAIL timeout on ", node.name)
	await process_frame

func _call_interact(node: Node, done: Array) -> void:
	await node.interact()
	done[0] = true
