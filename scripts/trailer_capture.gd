extends SceneTree
## 宣傳片素材擷取：godot --path . --write-movie <dir>/f.png --fixed-fps 30 --script res://scripts/trailer_capture.gd -- <segment>
## 每個 segment 是一小段可獨立錄的玩法（走路、對話、圖鑑卡、水位、水下…）。

var _seg := ""
var _scene: Node2D
var _player: CharacterBody2D
var _dm: Node
var _qm: Node

var _vw := 768
var _vh := 432
var _ww := 1920
var _wh := 1080

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_seg = args[0] if args.size() > 0 else "title"
	if args.size() >= 5:
		_vw = int(args[1]); _vh = int(args[2]); _ww = int(args[3]); _wh = int(args[4])
	call_deferred("run")

## 強制視窗與畫布尺寸（macOS 有時會把超出螢幕的視窗縮小，畫面就會被裁切）
func _force_size() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	root.content_scale_size = Vector2i(_vw, _vh)
	for i in range(3):
		DisplayServer.window_set_size(Vector2i(_ww, _wh))
		root.size = Vector2i(_ww, _wh)
		await process_frame
	var vis := root.get_visible_rect().size
	print("capture size: window ", root.size, " canvas ", vis, (" OK" if Vector2i(vis) == Vector2i(_vw, _vh) else " MISMATCH"))

func _wait(frames: int) -> void:
	for i in range(frames):
		await process_frame

func _load_town(pos: Vector2) -> void:
	_scene = load("res://scenes/main/TownMapScene.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	var painter := _scene.get_node_or_null("MapLayers/MapPainter")
	if painter:
		painter.queue_free()
	await physics_frame
	_player = _scene.get_node("Player")
	_player.position = pos
	_player.get_node("Camera2D").reset_smoothing()
	_dm = root.get_node("DialogueManager")
	_qm = root.get_node("QuestManager")
	await physics_frame

## 對話推進：等打字完 → 停 hold 幀 → 關閉或選答案
func _line(hold: int = 40) -> void:
	if _dm._typing:
		await _dm.typing_finished
	await _wait(hold)
	if _dm._choosing:
		return
	_dm._close()
	await _wait(6)

func _pick(idx: int, hold: int = 30) -> void:
	if _dm._typing:
		await _dm.typing_finished
	await _wait(hold)
	# 先把游標移過去再選，畫面上看得到選擇過程
	for i in range(idx):
		_dm._set_choice_index(i + 1)
		await _wait(10)
	await _wait(12)
	_dm._confirm_choice(idx)
	await _wait(6)

## 真實輸入走到目標（32px 格子 BFS）
func _goto(target: Vector2, max_steps: int = 200) -> void:
	var space := _scene.get_world_2d().direct_space_state
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = _player.get_node("CollisionShape2D").shape
	query.collision_mask = 1
	query.exclude = [_player.get_rid()]
	var start := Vector2i(floori(_player.position.x / 32), floori(_player.position.y / 32))
	var goal := Vector2i(floori(target.x / 32), floori(target.y / 32))
	var prev := {start: start}
	var queue: Array[Vector2i] = [start]
	while not queue.is_empty() and not prev.has(goal):
		var cell: Vector2i = queue.pop_front()
		for delta in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var next: Vector2i = cell + delta
			if prev.has(next) or (next - goal).length() > 60:
				continue
			query.transform = Transform2D(0, Vector2(next) * 32)
			if space.intersect_shape(query, 1).is_empty():
				prev[next] = cell
				queue.append(next)
	if not prev.has(goal):
		print("goto: no path to ", target)
		return
	var path: Array[Vector2i] = []
	var c := goal
	while c != start:
		path.push_front(c)
		c = prev[c]
	var n := 0
	var here := start
	for cell in path:
		if n >= max_steps:
			break
		var dir: Vector2i = cell - here
		var actions := {Vector2i.UP: "ui_up", Vector2i.DOWN: "ui_down", Vector2i.LEFT: "ui_left", Vector2i.RIGHT: "ui_right"}
		if not actions.has(dir):
			print("goto: bad step ", dir, " at ", cell)
			break
		var action: String = actions[dir]
		here = cell
		Input.action_press(action)
		var frames := 0
		while Vector2i(floori(_player.position.x / 32), floori(_player.position.y / 32)) != cell and frames < 40:
			await physics_frame
			frames += 1
		while _player.is_moving and frames < 80:
			await physics_frame
			frames += 1
		Input.action_release(action)
		n += 1
	await physics_frame

func _face(dir: Vector2) -> void:
	_player.facing = dir
	_player._play_idle()

func run() -> void:
	await _force_size()
	match _seg:
		"title":
			var t: Node = load("res://scenes/main/TitleScene.tscn").instantiate()
			root.add_child(t)
			current_scene = t
			await _wait(120)
		"walk":
			await _load_town(Vector2(384, 704))
			await _wait(20)
			await _goto(Vector2(288, 640))
			await _goto(Vector2(448, 384))
			_face(Vector2.RIGHT)
			await _wait(20)
		"grandpa":
			await _load_town(Vector2(448, 384))
			_face(Vector2.RIGHT)
			await _wait(15)
			_scene.get_node("Grandpa").interact()
			await _pick(0, 40)
			await _line(50)
			await _line(50)
			await _line(60)
			await _wait(30)
		"beach":
			await _load_town(Vector2(928, 1056))
			_qm.stage = 1
			_qm.set_quest(1, "柴棺龜點名", "到南邊的沙灘檢查 5 隻烏龜（0/5），數數看有幾隻柴棺龜")
			await _wait(15)
			await _goto(Vector2(1024, 1120))
			_face(Vector2.LEFT)
			await _wait(10)
			_scene.get_node("Turtle_3").interact()
			await _pick(0, 70)
			await _line(80)
			await _wait(10)
			await _goto(Vector2(1184, 1120))
			_face(Vector2.DOWN)
			await _wait(10)
			_scene.get_node("Turtle_4").interact()
			await _pick(1, 60)
			await _line(60)
			await _wait(20)
		"slider":
			await _load_town(Vector2(1184, 1120))
			_qm.stage = 2
			_qm.set_flag("turtle_done_t4", true)
			_qm.set_quest(2, "紅耳龜通報", "回到沙灘找到紅耳龜，選出巡守隊該做的事")
			_face(Vector2.DOWN)
			await _wait(15)
			_scene.get_node("Turtle_4").interact()
			await _line(40)
			await _pick(2, 60)
			await _line(80)
			await _wait(20)
		"azalea":
			await _load_town(Vector2(1888, 640))
			_qm.stage = 3
			_qm.set_quest(3, "烏來杜鵑開了沒", "到東邊湖岸的草地檢查 4 叢杜鵑（0/4），找出烏來杜鵑並看看開花了沒")
			await _wait(15)
			await _goto(Vector2(1952, 640))
			_face(Vector2.UP)
			await _wait(10)
			_scene.get_node("Azalea_1").interact()
			await _pick(0, 70)
			await _line(80)
			await _wait(20)
		"trap":
			await _load_town(Vector2(992, -192))
			_qm.stage = 4
			_qm.set_quest(4, "拆除捕獸籠", "到北邊茶山步道找出 2 個捕獸籠（0/2）並拆除")
			await _wait(15)
			await _goto(Vector2(992, -288))
			_face(Vector2.RIGHT)
			await _wait(10)
			_scene.get_node("TrapCage_1").interact()
			await _line(70)
			await _wait(20)
		"gauge":
			await _load_town(Vector2(128, 640))
			_qm.stage = 5
			_qm.set_quest(5, "讀水位", "到觀景台的水位計，讀今天的水位，試試看不同水位會看到什麼")
			_face(Vector2.UP)
			await _wait(15)
			_scene.get_node("WaterGauge").interact()
			await _line(60)
			await _pick(2, 50)
			await _line(70)
			await _wait(10)
		"village":
			await _load_town(Vector2(1024, 1120))
			_qm.set_water_level("high")
			await _wait(30)
			_qm.set_water_level("mid")
			await _wait(60)
			_qm.set_water_level("low")
			await _wait(70)
		"underwater":
			_scene = load("res://scenes/main/WatermapScene.tscn").instantiate()
			root.add_child(_scene)
			current_scene = _scene
			var painter := _scene.get_node_or_null("MapLayers/MapPainter")
			if painter:
				painter.queue_free()
			await physics_frame
			_player = _scene.get_node("Player")
			_player.position = Vector2(768, 448)
			_player.get_node("Camera2D").reset_smoothing()
			_dm = root.get_node("DialogueManager")
			await _wait(20)
			Input.action_press("ui_right")
			await _wait(70)
			Input.action_release("ui_right")
			Input.action_press("ui_up")
			await _wait(40)
			Input.action_release("ui_up")
			await _wait(8)
			_face(Vector2.UP)
			await _wait(10)
			_scene.get_node("Memory_Blackboard")._unhandled_input(_fake_interact())
			await _line(90)
			await _wait(20)
		"quiz":
			await _load_town(Vector2(448, 384))
			_qm.stage = 6
			_qm.set_quest(6, "巡守日誌問答", "回答阿公的 3 個問題，拿到巡守隊臂章")
			_face(Vector2.RIGHT)
			await _wait(15)
			_scene.get_node("Grandpa").interact()
			await _pick(0, 20)
			await _pick(0, 60)
			await _line(50)
			await _pick(1, 50)
			await _line(50)
			await _pick(2, 50)
			await _line(50)
			await _line(80)
			await _line(50)
			await _wait(10)
			root.get_node("InventoryUI")._toggle()
			await _wait(80)
			root.get_node("InventoryUI")._toggle()
			await _wait(10)
	quit()

func _fake_interact() -> InputEventAction:
	var ev := InputEventAction.new()
	ev.action = "interact"
	ev.pressed = true
	return ev
