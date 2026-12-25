extends SceneTree
## 完結版新增內容的煙霧測試：永安護照、支線互動點、三位鄉親、探險手冊、天色、環境聲、結尾演出。
##   godot --headless --path . --script res://scripts/tests/finale_test.gd [-- --english]
## --english：同一套流程用英文跑，確認新對白沒有漏翻。

var _answers: Array = []
var _fail := 0
var _english := false
var _checked_text := {}

func _initialize() -> void:
	call_deferred("run")

func _auto_advance() -> void:
	var dm = root.get_node("DialogueManager")
	if not dm.is_active:
		return
	if _english and not _checked_text.has(dm._full_text):
		_checked_text[dm._full_text] = true
		var chinese := RegEx.new()
		chinese.compile("[一-鿿]")
		check(chinese.search(dm._full_text) == null, "English dialogue: " + dm._full_text.left(60))
		check(chinese.search(dm._speaker_name if dm._speaker == null else dm._speaker.text) == null, "English speaker: " + dm._speaker_name)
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

func _talk(node: Node, answers: Array = []) -> void:
	_answers = answers.duplicate()
	if node.has_method("perform"):
		await node.perform()
	else:
		await node.interact()
	for i in range(4):
		await process_frame

func _no_chinese(node: Node, where: String) -> void:
	var chinese := RegEx.new()
	chinese.compile("[一-鿿]")
	for c in node.find_children("*", "Control", true, false):
		if not c.is_visible_in_tree() or c.auto_translate_mode == Node.AUTO_TRANSLATE_MODE_DISABLED:
			continue
		var text := ""
		if c is Label or c is Button:
			text = c.tr(c.text) if c.auto_translate_mode != Node.AUTO_TRANSLATE_MODE_DISABLED else c.text
		if chinese.search(text) != null:
			check(false, "English %s: %s" % [where, text.left(50)])

func run() -> void:
	_english = "--english" in OS.get_cmdline_user_args()
	root.get_node("Language").set_language("en" if _english else "zh_Hant", false)
	process_frame.connect(_auto_advance)
	var qm = root.get_node("QuestManager")
	var passport = root.get_node("Passport")
	var atmo = root.get_node("Atmosphere")
	var book = root.get_node("FieldBook")
	var finale = root.get_node("Finale")
	var journey = root.get_node("Journey")
	root.get_node("SaveGame").session_active = true
	passport.toasts_enabled = false
	load("res://scripts/fx/CameraTour.gd").speed = 0.02
	var scene: Node2D = load("res://scenes/main/TownMapScene.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	await process_frame
	await process_frame
	var player: CharacterBody2D = scene.get_node("Player")
	player.set_physics_process(false)

	print("== 世界與氛圍")
	check(atmo._kind == "town" and atmo._layer.visible, "atmosphere active in town")
	check(atmo._static_lights.size() >= 15, "night lights loaded (%d)" % atmo._static_lights.size())
	check(atmo.surface_at(player.global_position) != "", "surface map covers the spawn")
	check(scene.get_node_or_null("Critters") != null, "critters spawned")
	atmo.set_clock(12.0, true)
	await process_frame
	check(atmo._state.lights < 0.01 and atmo._state.daylight > 0.9, "noon: lamps off")
	atmo.set_clock(20.3, true)
	await process_frame
	check(atmo._state.lights > 0.9 and atmo.is_night(), "night: lamps on")
	atmo.mode = "story"
	qm.stage = 0
	var morning: float = atmo.story_clock()
	qm.stage = 7
	check(atmo.story_clock() > morning + 4.0, "story clock moves with patrol progress")
	qm.stage = 0
	var sound = root.get_node("Soundscape")
	check(sound._players.size() == 4 and sound._steps.grass.size() == 3, "soundscape assets loaded")
	check(sound._near(scene.get_node("WaterGauge").position, "w", 8) > 0.5, "lake is audible from the pier")

	atmo._auto_quality = true
	for i in range(20):
		atmo._watch_speed(0.45)
	check(atmo.quality == 0, "slow devices drop to light effects automatically")
	atmo.set_quality(1)
	check(atmo.quality == 1 and not atmo._auto_quality, "an explicit choice is respected")

	var saver = root.get_node("SaveGame")
	check(saver.resume_position({"scene": saver.TOWN, "position": [99, 99]}) == saver.TOWN_SPAWN, "saves from the old map resume at the spawn")
	check(saver.resume_position({"scene": saver.TOWN, "map": saver.MAP_REV, "position": [5504, 3200]}) == Vector2(5504, 3200), "current saves keep their position")
	check(saver.TOWN_SPAWN == scene.get_node("Player").position, "fallback matches the real spawn")

	print("== 支線互動點與護照")
	check(passport.total() == 29, "29 stamps (got %d)" % passport.total())
	check(passport.count() == 0, "fresh journey has no stamps (got %d)" % passport.count())
	var props := {}
	for node in get_nodes_in_group("map_info_props"):
		var id = node.get("stamp_id")
		if id is String and not id.is_empty():
			props[id] = node
	for id in ["bus_sign", "school_bell", "tea_factory", "orange_grove", "farmstead", "trail_sign", "pot_tree", "turtle_island",
			"plant_tea", "plant_taro", "plant_fern", "tudigong_plaza", "tudigong_hill", "tudigong_lake"]:
		check(props.has(id), "story prop exists: " + id)
		if props.has(id):
			await _talk(props[id], [0])
	for id in ["bus_sign", "school_bell", "tea_factory", "orange_grove", "farmstead", "trail_sign", "pot_tree", "turtle_island", "plants", "tudigong"]:
		check(passport.has(id), "stamp earned: " + id)
	var steles := {}
	for node in get_nodes_in_group("map_info_props"):
		if node.get("year") != null:
			steles[node.year] = node
	check(steles.size() == 3, "three year steles")
	await _talk(steles[1987])
	check(not passport.has("year_steles") and qm.count("stele_step") == 0, "wrong order resets the steles")
	for year in [1979, 1987, 1998]:
		await _talk(steles[year])
	check(passport.has("year_steles"), "steles in order earn the stamp")

	print("== 三位鄉親")
	var grandma: Node = scene.get_node("TeaGrandma")
	await _talk(grandma, [0, 0, 0, 0])
	check(not passport.has("tea_quiz"), "wrong answers do not earn the tea stamp")
	await _talk(grandma, [0, 1, 0, 1])
	check(passport.has("tea_quiz"), "tea quiz all correct earns the stamp")
	await _talk(scene.get_node("Captain"), [0])
	check(passport.has("ferry"), "captain: ferry stamp")
	await _talk(scene.get_node("Captain"))
	var chair: Node = scene.get_node("Chairperson")
	await _talk(chair)
	check(not passport.has("next_step"), "chairperson waits until the patrol is done")
	qm.stage = 7
	await _talk(chair, [1])
	check(passport.has("next_step") and int(qm.flag("next_step_choice", 0)) == 2, "chairperson records the chosen next step")
	await _talk(chair, [2])
	check(int(qm.flag("next_step_choice", 0)) == 3, "the choice can be changed")

	print("== 探險手冊")
	check(book._button != null, "handbook button exists")
	book.open()
	await process_frame
	check(book.is_open and paused, "handbook opens and pauses")
	for tab in ["passport", "map", "settings"]:
		book._show(tab)
		await process_frame
		await process_frame
		check(book._body.get_child_count() >= 1, "handbook tab builds: " + tab)
		if _english:
			_no_chinese(book._root, "handbook/" + tab)
	check(book._minimap() != null and book._minimap().get_width() == 228 * 3, "handbook map picture covers the whole map")
	# 地名：照真實位置、每個都站得上去、走過才能直接過去
	var places = load("res://scripts/maps/Places.gd")
	var here := {}
	for p in places.LIST:
		here[p.id] = places.at(p.id)
		check(places.at(p.id) != Vector2.INF and saver.safe_position(player, places.at(p.id)) == places.at(p.id), "place %s is a free tile" % p.id)
	check(here.shuidiliao.y < here.zhitan.y and here.shuidiliao.x > here.zhitan.x, "Shuidiliao is up on the highway, north-east of Zhitan")
	check(here.bagua.x < here.tutan.x and here.tutan.x < here.zhitan.x, "west to east: tea garden, Tutan, Zhitan")
	check(here.entrance.y < here.tushitou.y and here.tushitou.y < here.qiandao.y and here.qiandao.y < here.bagua.y, "Tutan Road runs downhill past both lookouts")
	# 直潭照原本手繪地圖的相對位置：學校在牆的左上、茶山在學校右上、茶莊在牆的右邊、水塔在牆的左邊
	var things := scene.get_node("MapLayered/Props")
	var wall: Vector2 = things.get_node("lost_village_wall").position
	check(here.school.y < wall.y and here.school.x < wall.x, "the school is up and left of the lost village wall")
	for side in ["mosaic_left", "mosaic_right"]:
		var mosaic: Node2D = things.get_node(side)
		check(mosaic.position.y > here.school.y and mosaic.position.y < wall.y and absf(mosaic.position.x - here.school.x) < 420.0, "%s is on the retaining wall just below the school" % side)
		check(mosaic.info_description.length() > 20, "%s can be read" % side)
	check(here.tea_hill.y < here.school.y and here.tea_hill.x > here.school.x, "the tea hill is up and right of the school")
	check(things.get_node("tea_farmstead").position.y < here.school.y and scene.get_node("TeaGrandma").position.distance_to(things.get_node("tea_farmstead").position) < 320.0, "the farmhouse and the tea grandma are on the tea hill")
	check(things.get_node("town_tea_shop").position.x > wall.x and things.get_node("tower_hut").position.x < wall.x, "tea shop right of the wall, water tower left")
	check(not places.visited("bagua"), "unvisited place")
	qm.set_flag("been_bagua")
	await root.get_node("SceneChanger").travel(player, here.bagua)
	check(player.global_position == here.bagua, "travel moves the player to a visited place")
	await root.get_node("SceneChanger").travel(player, saver.TOWN_SPAWN)
	check(player.global_position == saver.TOWN_SPAWN, "and back")
	book._show("map")
	await process_frame
	await process_frame
	var view: Control = book._body.get_child(book._body.get_child_count() - 1)
	var go: Button = view.get_child(0)
	for spec in [["bagua", true], ["shuidiliao", false]]:
		var tap := InputEventMouseButton.new()
		tap.button_index = MOUSE_BUTTON_LEFT
		tap.pressed = true
		tap.position = view._to_map(places.at(spec[0]))
		view._gui_input(tap)
		check(view.chosen == spec[0] and go.visible == spec[1], "tapping a place name offers travel only after visiting (%s)" % spec[0])
	var again := InputEventMouseButton.new()
	again.button_index = MOUSE_BUTTON_LEFT
	again.pressed = true
	again.position = view._to_map(places.at("bagua"))
	view._gui_input(again)
	go.pressed.emit()
	check(not book.is_open, "travel closes the handbook")
	await create_timer(1.2).timeout
	check(player.global_position == here.bagua and not root.get_node("SceneChanger").is_transitioning, "the map button really goes there")
	await root.get_node("SceneChanger").travel(player, saver.TOWN_SPAWN)
	book.open("settings")
	await process_frame
	book.close()
	await process_frame
	check(not book.is_open and not paused, "handbook closes and resumes")
	check(passport.count() >= 13, "passport counts earned stamps (%d)" % passport.count())

	print("== 結尾演出")
	check(not finale.should_play(), "no finale before the letter")
	var ids: Array = load("res://scripts/ai/FieldMemory.gd").ids()
	for i in range(3):
		journey.lanterns[ids[i]] = {"warm": true}
	journey.letter = {"title": "水底寮的約定", "text": "阿安：……", "offline": true}
	check(finale.should_play(), "finale ready after the letter")
	var lines: Array = finale.captions()
	check(lines.size() == 6 and str(lines[-1]) == "而永安，還在。", "captions include lanterns and the chosen next step")
	if _english:
		var chinese := RegEx.new()
		chinese.compile("[一-鿿]")
		for line in lines:
			check(chinese.search(root.get_node("Language").text(line)) == null, "English caption: " + str(line))
		for row in finale.credits():
			check(chinese.search(root.get_node("Language").text(row[1])) == null, "English credit: " + str(row[1]))
	finale.time_scale = 0.01
	var before: Vector2 = player.global_position
	await finale.play()
	check(qm.flag("finale_seen") and not finale.playing, "finale plays to the end")
	check(player.global_position == before and player.get_node("Camera2D").offset == Vector2.ZERO, "camera returns to the player")
	check(player.is_physics_processing(), "player control restored")
	var lanterns := scene.get_node_or_null("LakeLanterns")
	check(lanterns != null and lanterns.get_child_count() >= 7, "memory lanterns stay on the lake")
	if lanterns:
		for l in lanterns.get_children():
			if atmo.surface_at(l.position) != "w":
				check(false, "lantern floats on water at %s" % l.position)
				break
	check(passport.has("promise"), "promise stamp follows the letter")
	for text in finale.credits().map(func(r): return str(r[1])):
		for banned in ["政大", "政治大學", "NCCU", "USR"]:
			if text.contains(banned):
				check(false, "credits stay anonymous: " + text)
	print("== 結果：%s" % ("全部通過" if _fail == 0 else "%d 項失敗" % _fail))
	await process_frame
	quit(1 if _fail > 0 else 0)
