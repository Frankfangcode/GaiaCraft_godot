extends Node
## ============================================================
## 手機觸控操作層 (Autoload)
## 左下：半透明十字鍵（上下左右四顆，固定位置；手指可在鍵間滑動切換方向）
## 右側：互動 / 背包 / 造型 按鈕
##
## 設計重點：
##  - 移動同時用 parse_input_event(InputEventAction) ＋ action_press 餵
##    ui_up/down/left/right：前者讓對話框選項（用 is_action_pressed 事件判斷）
##    收得到上下鍵，後者保證 Player.gd 的 Input.is_action_pressed 輪詢也成立。
##  - 對話框會呼叫 get_bottom_reserved_height() 把自己抬到操作區上面。
##  - 互動、背包是被 _input()/_unhandled_input() 以事件形式接收的，
##    必須用 Input.parse_input_event(InputEventAction) 注入才收得到；
##    單純 action_press 不會產生事件。
##  - 造型面板監聽的是原始 KEY_C，所以注入 InputEventKey。
##  - 自己處理 InputEventScreenTouch/Drag 以支援多點觸控
##    （一邊移動一邊按互動）；同時支援滑鼠，方便在桌機測試。
## ============================================================

# ─── 版面參數（以 viewport 座標計算，會隨螢幕大小調整）───
const DPAD_CELL := 56.0          # 每顆方向鍵的邊長
const DPAD_GAP := 3.0            # 鍵與鍵之間的縫
const DPAD_MARGIN_X := 22.0      # 離左邊
const DPAD_MARGIN_Y := 26.0      # 離底邊
const DPAD_DEADZONE := 18.0      # 十字中心的死區半徑

const BTN_INTERACT_RADIUS := 46.0
const BTN_SMALL_RADIUS := 30.0

# ─── 透明度 ───
const A_BASE_FILL := 0.16
const A_BASE_RING := 0.34
const A_KNOB := 0.32
const A_KNOB_ACTIVE := 0.50
const A_BTN_FILL := 0.18
const A_BTN_RING := 0.40
const A_BTN_ACTIVE := 0.46

var enabled := false
var _cinematic := false

var _layer: CanvasLayer
var _root: Control

# 十字鍵狀態
var _dpad_touch_index := -1
var _dpad_center := Vector2.ZERO
var _current_dir := ""          # "" / "ui_up" / "ui_down" / "ui_left" / "ui_right"

const DPAD_DIRS := {
	"ui_up": Vector2.UP, "ui_down": Vector2.DOWN,
	"ui_left": Vector2.LEFT, "ui_right": Vector2.RIGHT,
}

# 按鈕狀態：name -> {rect_center, radius, label, touch_index, pressed}
var _buttons := {}
var _font: Font
var _injecting := false      # 正在注入合成事件，避免自己又收到
var _dialogue_visible := false

const MOVE_ACTIONS := ["ui_up", "ui_down", "ui_left", "ui_right"]


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Language.changed.connect(func(): _root.queue_redraw())
	_load_font()
	_build_ui()
	# 有觸控螢幕就預設開啟；桌機瀏覽器維持隱藏，
	# 但只要收到任何一次真正的觸控事件也會自動開啟。
	set_enabled(DisplayServer.is_touchscreen_available())
	get_viewport().size_changed.connect(_layout)


## 按鈕上的中文要用專案字型，ThemeDB.fallback_font 沒有中文字會變成方框
func _load_font() -> void:
	var custom: String = str(ProjectSettings.get_setting("gui/theme/custom_font", ""))
	if custom != "" and ResourceLoader.exists(custom):
		var f := load(custom)
		if f is Font:
			_font = f
	if _font == null:
		_font = ThemeDB.fallback_font


func _build_ui() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 20                     # 蓋在對話(10)、背包(15)之上
	add_child(_layer)

	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.draw.connect(_on_draw)
	_root.resized.connect(_layout)
	_layer.add_child(_root)

	_buttons = {
		"interact": {
			"center": Vector2.ZERO, "radius": BTN_INTERACT_RADIUS,
			"label": "互動", "touch_index": -1, "pressed": false,
		},
		"open_inventory": {
			"center": Vector2.ZERO, "radius": BTN_SMALL_RADIUS,
			"label": "背包", "touch_index": -1, "pressed": false,
		},
		"character_creator": {
			"center": Vector2.ZERO, "radius": BTN_SMALL_RADIUS,
			"label": "造型", "touch_index": -1, "pressed": false,
		},
	}
	_layout()


func _layout() -> void:
	if _root == null or _buttons.is_empty():
		return
	var s := _root.size
	if s.x <= 0.0 or s.y <= 0.0:
		s = Vector2(get_viewport().get_visible_rect().size)

	var half := _dpad_half_size()
	_dpad_center = Vector2(DPAD_MARGIN_X + half, s.y - DPAD_MARGIN_Y - half)

	_buttons["interact"]["center"] = Vector2(s.x - BTN_INTERACT_RADIUS - 40.0, s.y - BTN_INTERACT_RADIUS - 44.0)
	_buttons["open_inventory"]["center"] = Vector2(s.x - BTN_SMALL_RADIUS - 20.0, BTN_SMALL_RADIUS + 20.0)
	_buttons["character_creator"]["center"] = Vector2(s.x - BTN_SMALL_RADIUS - 20.0, BTN_SMALL_RADIUS * 3.0 + 32.0)
	_root.queue_redraw()


## 十字鍵外框的一半（三格＋兩縫的一半）
func _dpad_half_size() -> float:
	return (DPAD_CELL * 3.0 + DPAD_GAP * 2.0) * 0.5


## 手機版 UI 文字放大倍率（viewport 只有 640 寬，手機上 16px 字太小）
func ui_scale() -> float:
	return 1.4 if enabled else 1.0


## 對話框等 UI 用：底部被操作區佔掉的高度（沒開觸控就是 0）
func get_bottom_reserved_height() -> float:
	if not enabled:
		return 0.0
	var dpad_h := _dpad_half_size() * 2.0 + DPAD_MARGIN_Y
	var btn_h := BTN_INTERACT_RADIUS * 2.0 + 44.0
	return maxf(dpad_h, btn_h) + 8.0


## 橫式畫面很矮：對話時操作區讓位，點對話框或選項就好
func yields_to_dialogue() -> bool:
	var s := get_viewport().get_visible_rect().size
	return enabled and s.x > s.y


func _yielding() -> bool:
	return DialogueManager.is_active and yields_to_dialogue()


func set_enabled(value: bool) -> void:
	if enabled == value:
		return
	enabled = value
	_root.visible = value and not _cinematic
	if not value:
		_release_all()
	_root.queue_redraw()


# ════════════════════════════════════════════════════════════
#  輸入處理
# ════════════════════════════════════════════════════════════

func _input(event: InputEvent) -> void:
	if _cinematic:
		return
	# 使用實體鍵盤 → 隱藏觸控介面（桌機玩家不會看到搖桿）
	if event is InputEventKey and event.pressed and not event.echo:
		if _injecting:
			return
		if enabled and not DisplayServer.is_touchscreen_available():
			set_enabled(false)
		return

	if event is InputEventScreenTouch:
		if not enabled:
			set_enabled(true)      # 第一次觸控就自動開啟
		if _has_player():
			_handle_press(event.index, event.position, event.pressed)
		return

	if event is InputEventScreenDrag:
		_handle_drag(event.index, event.position)
		return

	# 桌機滑鼠：方便開發時測試，用 index -2 代表滑鼠
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if enabled and _has_player():
			_handle_press(-2, event.position, event.pressed)
		return

	if event is InputEventMouseMotion and enabled:
		if _dpad_touch_index == -2 or _has_button_with_touch(-2):
			_handle_drag(-2, event.position)


func _handle_press(index: int, pos: Vector2, pressed: bool) -> void:
	if not enabled:
		return

	if pressed and _yielding():
		return
	if pressed:
		# 先判斷按鈕（優先於搖桿）
		for name in _buttons:
			if DialogueManager.is_active and name != "interact":
				continue
			var b: Dictionary = _buttons[name]
			if b["touch_index"] == -1 and pos.distance_to(b["center"]) <= b["radius"] * 1.25:
				b["touch_index"] = index
				b["pressed"] = true
				_fire_button(name, true)
				_root.queue_redraw()
				return
		# 十字鍵區域 → 開始追蹤這根手指
		if _dpad_touch_index == -1 and _in_dpad(pos):
			_dpad_touch_index = index
			_apply_direction(pos - _dpad_center)
			_root.queue_redraw()
		return

	# 放開
	for name in _buttons:
		var b: Dictionary = _buttons[name]
		if b["touch_index"] == index:
			b["touch_index"] = -1
			b["pressed"] = false
			_fire_button(name, false)
			_root.queue_redraw()
			return

	if _dpad_touch_index == index:
		_dpad_touch_index = -1
		_release_move_actions()
		_root.queue_redraw()


func _in_dpad(pos: Vector2) -> bool:
	# 用圓形判定，比正方形寬鬆一點，邊角也按得到
	return pos.distance_to(_dpad_center) <= _dpad_half_size() + 14.0

func is_control_position(pos: Vector2) -> bool:
	if not enabled or _yielding():
		return false
	if _in_dpad(pos):
		return true
	for button in _buttons.values():
		if pos.distance_to(button.center) <= button.radius * 1.25:
			return true
	return false


func _handle_drag(index: int, pos: Vector2) -> void:
	if not enabled or _dpad_touch_index != index:
		return
	_apply_direction(pos - _dpad_center)
	_root.queue_redraw()


## 四方向：取主要軸，對應 Player.gd 的 if/elif 判斷，避免斜向卡住
func _apply_direction(offset: Vector2) -> void:
	if offset.length() < DPAD_DEADZONE:
		_release_move_actions()
		return

	var action := ""
	if absf(offset.x) > absf(offset.y):
		action = "ui_right" if offset.x > 0.0 else "ui_left"
	else:
		action = "ui_down" if offset.y > 0.0 else "ui_up"

	if action == _current_dir:
		return
	_release_move_actions()
	_current_dir = action
	_inject_action(action, true)
	Input.action_press(action, 1.0)


func _release_move_actions() -> void:
	for a in MOVE_ACTIONS:
		if Input.is_action_pressed(a):
			_inject_action(a, false)
			Input.action_release(a)
	_current_dir = ""


func _inject_action(action: String, pressed: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = pressed
	ev.strength = 1.0 if pressed else 0.0
	_injecting = true
	Input.parse_input_event(ev)
	_injecting = false


func _release_all() -> void:
	_release_move_actions()
	_dpad_touch_index = -1
	for name in _buttons:
		var b: Dictionary = _buttons[name]
		if b["pressed"]:
			b["pressed"] = false
			b["touch_index"] = -1
			_fire_button(name, false)


func _has_button_with_touch(index: int) -> bool:
	for name in _buttons:
		if _buttons[name]["touch_index"] == index:
			return true
	return false


## 送出按鈕事件。
## interact / open_inventory 是 InputMap 動作，用 InputEventAction 注入，
## 這樣 _input() 與 _unhandled_input() 都收得到。
## 造型面板監聽原始 KEY_C，所以送 InputEventKey。
func _fire_button(name: String, pressed: bool) -> void:
	_injecting = true
	_fire_button_impl(name, pressed)
	_injecting = false


func _fire_button_impl(name: String, pressed: bool) -> void:
	if name == "character_creator":
		var key := InputEventKey.new()
		key.keycode = KEY_C
		key.physical_keycode = KEY_C
		key.pressed = pressed
		Input.parse_input_event(key)
		return

	var ev := InputEventAction.new()
	ev.action = name
	ev.pressed = pressed
	ev.strength = 1.0 if pressed else 0.0
	Input.parse_input_event(ev)


# ════════════════════════════════════════════════════════════
#  繪製（純程式繪製，不需要任何圖檔）
# ════════════════════════════════════════════════════════════

func _on_draw() -> void:
	if not enabled or _yielding():
		return
	_draw_dpad()
	for name in _buttons:
		if DialogueManager.is_active and name != "interact":
			continue
		_draw_button(_buttons[name])

func _process(_delta: float) -> void:
	_root.visible = enabled and not _cinematic and _has_player()
	# A tall dialogue/choice panel can reach the top-right in landscape.
	# Keep only dialogue controls there, so bag/appearance buttons cannot cover text.
	if _dialogue_visible != DialogueManager.is_active:
		_dialogue_visible = DialogueManager.is_active
		_root.queue_redraw()


func _draw_dpad() -> void:
	var c := _dpad_center
	var step := DPAD_CELL + DPAD_GAP
	var half := DPAD_CELL * 0.5
	for action: String in DPAD_DIRS:
		var dir: Vector2 = DPAD_DIRS[action]
		var cell_c: Vector2 = c + dir * step
		var active := _current_dir == action and _dpad_touch_index != -1
		var fill := A_BTN_ACTIVE if active else A_BTN_FILL
		var ring := 0.75 if active else A_BTN_RING
		var rect := Rect2(cell_c - Vector2(half, half), Vector2(DPAD_CELL, DPAD_CELL))
		_root.draw_rect(rect, Color(1.0, 1.0, 1.0, fill), true)
		_root.draw_rect(rect, Color(1.0, 1.0, 1.0, ring), false, 2.0, true)
		# 箭頭
		var tip: Vector2 = cell_c + dir * 9.0
		var base: Vector2 = cell_c - dir * 6.0
		var side: Vector2 = dir.orthogonal() * 9.0
		var tri := PackedVector2Array([tip, base + side, base - side])
		_root.draw_colored_polygon(tri, Color(0.0, 0.0, 0.0, 0.45))
		_root.draw_colored_polygon(
			PackedVector2Array([tip - dir * 1.5, base + side * 0.8, base - side * 0.8]),
			Color(1.0, 1.0, 1.0, 0.95 if active else 0.85))
	# 中間一顆小圓點，讓四顆鍵看起來是一組
	_root.draw_circle(c, 5.0, Color(1.0, 1.0, 1.0, 0.25))


func _draw_button(b: Dictionary) -> void:
	var c: Vector2 = b["center"]
	var r: float = b["radius"]
	var is_pressed: bool = b["pressed"]

	var fill := A_BTN_ACTIVE if is_pressed else A_BTN_FILL
	var ring := 0.75 if is_pressed else A_BTN_RING

	_root.draw_circle(c, r, Color(1.0, 1.0, 1.0, fill))
	_root.draw_arc(c, r, 0.0, TAU, 40, Color(1.0, 1.0, 1.0, ring), 2.0, true)

	var font := _font
	var font_size := int(round((16.0 if r >= BTN_INTERACT_RADIUS else 13.0) * ui_scale()))
	var text: String = Language.text(b["label"])
	var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var text_pos := c - Vector2(text_size.x * 0.5, -text_size.y * 0.3)
	# 先描一圈深色讓字在亮背景上也看得清楚
	_root.draw_string_outline(font, text_pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		font_size, 4, Color(0.0, 0.0, 0.0, 0.55))
	_root.draw_string(font, text_pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		font_size, Color(1.0, 1.0, 1.0, 0.92))

func set_cinematic_mode(value: bool) -> void:
	_cinematic = value
	if value:
		_release_all()
	_root.visible = enabled and not value

func _has_player() -> bool:
	var scene := get_tree().current_scene
	return scene != null and scene.get_node_or_null("Player") != null
