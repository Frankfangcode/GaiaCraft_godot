extends Node
## 第二章「記憶燈」：玩家自己打字問阿公。阿公的回答由 AI 依田野資料產生；
## 問得溫柔，沉在水底的記憶才會浮上來（記憶燈亮起）；問不出答案的，記進問題簿。

signal closed

const FieldTheme = preload("res://scripts/FieldTheme.gd")
const PORTRAIT := "res://assets/ai/grandpa_portrait.png"
const LANTERN_ON := "res://assets/ai/lantern_on.png"
const LANTERN_OFF := "res://assets/ai/lantern_off.png"
const THANKS := "謝謝阿公，辛苦了！"

var is_open := false
var busy := false

var _layer: CanvasLayer
var _root: Control
var _panel: PanelContainer
var _scroll: ScrollContainer
var _log: VBoxContainer
var _lantern_icons := {}
var _lantern_count: Label
var _chips: HFlowContainer
var _status: Label
var _toast: Label
var _input_row: HBoxContainer
var _line: LineEdit
var _send: Button
var _qbook_button: Button
var _qbook_panel: PanelContainer
var _qbook_label: Label
var _follow_ups: Array = []
var _ai_badge: Label
var _goal: Label
var _roomy: Array = []        # 畫面太矮時先收起來的字
var _small_icons: Array = []  # 畫面太矮時縮小的圖

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	WebBridge.text_submitted.connect(_on_web_text)
	get_viewport().size_changed.connect(_layout)

func _on_web_text(text: String) -> void:
	if is_open and is_instance_valid(_qbook_panel) and not _qbook_panel.visible:
		send(text)

# ---------------- open / close ----------------
func open() -> void:
	if is_open:
		return
	is_open = true
	_build()
	# 自動換行的文字第一次排版時寬度是 0，會把面板撐得很高；排好之後再定一次大小
	_relayout_soon()
	AIClient.status_changed.connect(_refresh_badge)
	get_tree().paused = true
	# 只把十字鍵藏起來；不關掉觸控模式，手機上的字級（ui_scale）才會維持放大
	TouchControls.set_cinematic_mode(true)
	_refresh_lanterns()
	_refresh_chips()
	for turn in Journey.chat_history:
		_add_bubble(turn.role == "grandpa", turn.text, false)
	if Journey.chat_history.is_empty():
		_add_bubble(true, Language.text("來，坐阿公旁邊。想知道什麼，慢慢問。"), false)
	_scroll_to_end()
	if WebBridge.is_web():
		WebBridge.show_text_bar(Language.text("想問阿公什麼？（例如：水底寮是什麼？）"), 120, Language.text("送出"))
		get_tree().create_timer(0.15, true).timeout.connect(_layout)
	else:
		_line.grab_focus()
	if busy:
		_set_busy(true)
	_refresh_badge(AIClient.online)

func close() -> void:
	if not is_open:
		return
	is_open = false
	WebBridge.hide_text_bar()
	if AIClient.status_changed.is_connected(_refresh_badge):
		AIClient.status_changed.disconnect(_refresh_badge)
	if is_instance_valid(_layer):
		_layer.queue_free()
	get_tree().paused = false
	TouchControls.set_cinematic_mode(false)
	closed.emit()

func _unhandled_input(event: InputEvent) -> void:
	if is_open and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if _qbook_panel.visible:
			_qbook_panel.visible = false
		else:
			close()

# ---------------- UI ----------------
func _build() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 32
	add_child(_layer)
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(_root)
	_root.add_child(UIKit.backdrop())

	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", UIKit.paper(14))
	_root.add_child(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	_panel.add_child(box)

	# header
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	box.add_child(head)
	var face := UIKit.tex(PORTRAIT, 44)
	head.add_child(face)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.add_theme_constant_override("separation", 0)
	head.add_child(titles)
	var title := UIKit.label(Language.text("陪阿公坐一下 · 記憶燈"), 18, FieldTheme.INK, false)
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.clip_text = true
	titles.add_child(title)
	var tagline := UIKit.label(Language.text("問得溫柔，沉在水底的記憶才會浮上來。"), 12, FieldTheme.MUTED)
	titles.add_child(tagline)
	var disclosure := HBoxContainer.new()
	disclosure.add_theme_constant_override("separation", 6)
	_ai_badge = UIKit.label("", 11, FieldTheme.PAPER, false)
	_ai_badge.add_theme_stylebox_override("normal", FieldTheme.panel(true, 3))
	disclosure.add_child(_ai_badge)
	var note := UIKit.label(Language.text("阿公的話由 AI 依在地長輩口述產生，可能會說錯。"), 11, FieldTheme.MUTED)
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	disclosure.add_child(note)

	_qbook_button = UIKit.button("", false, 13)
	_qbook_button.pressed.connect(_toggle_qbook)
	head.add_child(_qbook_button)
	var leave := UIKit.button(Language.text("離開"), true, 14)
	leave.pressed.connect(close)
	head.add_child(leave)
	box.add_child(disclosure)

	# lanterns
	var lanterns := HBoxContainer.new()
	lanterns.alignment = BoxContainer.ALIGNMENT_CENTER
	lanterns.add_theme_constant_override("separation", int(6 * UIKit.scale()))
	box.add_child(lanterns)
	for t in FieldMemory.TOPICS:
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 0)
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var icon := UIKit.tex(LANTERN_OFF, 34)
		icon.pivot_offset = Vector2(17, 17) * UIKit.scale()
		col.add_child(icon)
		var caption := UIKit.label(Language.text(t.lantern), 11, FieldTheme.MUTED, false)
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(caption)
		col.tooltip_text = Language.text(t.title)
		lanterns.add_child(col)
		_lantern_icons[t.id] = {"icon": icon, "name": caption}
	_lantern_count = UIKit.label("", 12, FieldTheme.TEAL, false)
	_lantern_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_lantern_count)
	_goal = UIKit.label("", 11, FieldTheme.MUTED)
	_goal.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_goal)
	_roomy = [tagline, _lantern_count, _goal]
	_small_icons = [face]
	for t in FieldMemory.TOPICS:
		_roomy.append(_lantern_icons[t.id].name)
		_small_icons.append(_lantern_icons[t.id].icon)

	# chat log
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var log_bg := StyleBoxFlat.new()
	log_bg.bg_color = Color(1, 1, 1, 0.35)
	log_bg.set_corner_radius_all(10)
	log_bg.set_content_margin_all(8)
	_scroll.add_theme_stylebox_override("panel", log_bg)
	box.add_child(_scroll)
	_log = VBoxContainer.new()
	_log.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_log.add_theme_constant_override("separation", 8)
	_scroll.add_child(_log)
	# 新訊息長高時自動捲到最下面
	_scroll.get_v_scroll_bar().changed.connect(func():
		if is_instance_valid(_scroll):
			_scroll.scroll_vertical = int(_scroll.get_v_scroll_bar().max_value))

	_status = UIKit.label("", 12, FieldTheme.MUTED, false)
	box.add_child(_status)

	_chips = HFlowContainer.new()
	_chips.add_theme_constant_override("h_separation", 6)
	_chips.add_theme_constant_override("v_separation", 6)
	box.add_child(_chips)

	_input_row = HBoxContainer.new()
	_input_row.add_theme_constant_override("separation", 6)
	box.add_child(_input_row)
	_line = LineEdit.new()
	_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_line.placeholder_text = Language.text("想問阿公什麼？")
	_line.max_length = 120
	_line.add_theme_font_size_override("font_size", UIKit.fs(15))
	_line.custom_minimum_size.y = 36 * UIKit.scale()
	_line.text_submitted.connect(func(t): send(t))
	_input_row.add_child(_line)
	_send = UIKit.button(Language.text("送出"), true, 15)
	_send.pressed.connect(func(): send(_line.text))
	_input_row.add_child(_send)
	_input_row.visible = not WebBridge.is_web()

	_toast = UIKit.label("", 14, FieldTheme.PAPER, false)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var ts := FieldTheme.panel(true, 10)
	_toast.add_theme_stylebox_override("normal", ts)
	_toast.modulate.a = 0.0
	_root.add_child(_toast)

	# 問題簿
	_qbook_panel = PanelContainer.new()
	_qbook_panel.add_theme_stylebox_override("panel", UIKit.paper(18))
	_qbook_panel.visible = false
	_root.add_child(_qbook_panel)
	var qb := VBoxContainer.new()
	qb.add_theme_constant_override("separation", 10)
	_qbook_panel.add_child(qb)
	var qh := HBoxContainer.new()
	qh.add_child(UIKit.tex("res://assets/items/question_book.png", 48))
	var qt := UIKit.label(Language.text("問題簿：帶回永安的問題"), 18, FieldTheme.INK, false)
	qt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	qh.add_child(qt)
	qb.add_child(qh)
	_qbook_label = UIKit.label("", 14)
	qb.add_child(_qbook_label)
	var qclose := UIKit.button(Language.text("收起問題簿"), true)
	qclose.pressed.connect(_toggle_qbook)
	qb.add_child(qclose)

	_refresh_qbook()
	_layout()

func _layout() -> void:
	if not is_open or not is_instance_valid(_panel):
		return
	var vp := get_viewport().get_visible_rect().size
	# 網頁版的 HTML 輸入列蓋在畫面最下方：面板只用它上面的空間
	var reserve := WebBridge.text_bar_fraction() * vp.y + 6.0 if WebBridge.is_web() and not _qbook_panel.visible else 0.0
	# 橫式手機很矮：收起裝飾文字、縮小燈，把高度留給阿公的話
	var short := vp.x > vp.y and vp.y - reserve < 460.0 * UIKit.scale()
	for node: Control in _roomy:
		node.visible = not short
	for i in _small_icons.size():
		var icon_size := (44.0 if i == 0 else 34.0) * UIKit.scale() * (0.55 if short else 1.0)
		_small_icons[i].custom_minimum_size = Vector2(icon_size, icon_size)
	UIKit.fit_center(_panel, Vector2(vp.x, vp.y - reserve), Vector2(1200 if short else 620, 860))
	_toast.size = Vector2(minf(420.0 * UIKit.scale(), vp.x - 40.0), 0)
	_toast.position = Vector2((vp.x - _toast.size.x) * 0.5, _panel.position.y + 120 * UIKit.scale())
	UIKit.fit_center(_qbook_panel, vp, Vector2(460, 520))

func _add_bubble(grandpa: bool, text: String, animate: bool = true, style: String = "") -> Label:
	if not is_open or not is_instance_valid(_log):
		return null
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.alignment = BoxContainer.ALIGNMENT_BEGIN if grandpa else BoxContainer.ALIGNMENT_END
	var bubble := PanelContainer.new()
	var bstyle := UIKit.bubble(grandpa)
	var color := FieldTheme.INK if grandpa else FieldTheme.PAPER
	if style == "help":
		bstyle.bg_color = Color("fde8d8")
		bstyle.border_color = Color("c0563c")
		color = Color("6b2416")
	elif style == "quote":
		bstyle.bg_color = Color("fff3c9")
		bstyle.border_color = FieldTheme.GOLD
		color = Color("7a4a14")
	bubble.add_theme_stylebox_override("panel", bstyle)
	var l := UIKit.label(text, 15 if style != "quote" else 14, color)
	var width := maxf(180.0, (_panel.size.x if _panel.size.x > 0 else 600.0) * 0.72)
	l.custom_minimum_size.x = minf(width, maxf(60.0, _text_width(text, l) + 4.0))
	bubble.add_child(l)
	if grandpa:
		var face := UIKit.tex(PORTRAIT, 30)
		face.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(face)
		row.add_child(bubble)
	else:
		row.add_child(bubble)
	_log.add_child(row)
	if animate:
		l.visible_ratio = 0.0
		var dur := clampf(text.length() / 40.0, 0.25, 2.4)
		var tw := create_tween()
		tw.tween_property(l, "visible_ratio", 1.0, dur)
	_scroll_to_end()
	return l

func _text_width(text: String, l: Label) -> float:
	var font := l.get_theme_font("font")
	var size := l.get_theme_font_size("font_size")
	var widest := 0.0
	for line in text.split("\n"):
		widest = maxf(widest, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x)
	return widest

func _scroll_to_end() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if is_instance_valid(_scroll):
		_scroll.scroll_vertical = int(_scroll.get_v_scroll_bar().max_value)

func _refresh_badge(_online: bool = false) -> void:
	if not is_instance_valid(_ai_badge):
		return
	_ai_badge.text = Language.text(" AI 已連線 ") if AIClient.online else Language.text(" 離線模式 ")
	var s := FieldTheme.panel(true, 3)
	s.bg_color = FieldTheme.TEAL if AIClient.online else Color("8a7a5a")
	s.shadow_size = 0
	_ai_badge.add_theme_stylebox_override("normal", s)

func _refresh_lanterns() -> void:
	if not is_instance_valid(_lantern_count):
		return
	for id in _lantern_icons:
		var parts: Dictionary = _lantern_icons[id]
		var lit := Journey.is_lit(id)
		var warm: bool = lit and Journey.lanterns[id].get("warm", false)
		parts.icon.texture = load(LANTERN_ON if lit else LANTERN_OFF)
		parts.name.add_theme_color_override("font_color", Color("c4882a") if warm else (Color("b5612a") if lit else FieldTheme.MUTED))
		parts.icon.tooltip_text = Language.text("暖燈：你問得很溫柔") if warm else ""
	_lantern_count.text = Language.text("記憶燈 %d / 6" % Journey.lit_count())
	if Journey.lit_count() >= 6:
		_lantern_count.text = Language.text("六盞記憶燈都亮了")
	_goal.text = _goal_text()

## 告訴玩家離「水底寮的約定」還差什麼
func _goal_text() -> String:
	if not Journey.letter.is_empty():
		return Language.text("你已經跟阿公做過約定了。")
	if Journey.letter_unlocked():
		return Language.text("可以跟阿公做約定了：離開後選「寫下我們的約定」。")
	var need_lanterns := maxi(0, 3 - Journey.lit_count())
	var need_photo := 0 if Journey.keepable_photo_count() > 0 else 1
	if need_lanterns > 0 and need_photo > 0:
		return Language.text("再亮 %d 盞燈、拍 1 張照片，就能跟阿公做約定。" % need_lanterns)
	if need_lanterns > 0:
		return Language.text("再亮 %d 盞燈，就能跟阿公做約定。" % need_lanterns)
	return Language.text("再用巡守相機拍 1 張照片，就能跟阿公做約定。")

func _refresh_chips() -> void:
	if not is_instance_valid(_chips):
		return
	for c in _chips.get_children():
		c.queue_free()
	if not _follow_ups.is_empty():
		# AI 依剛才的對話想出來的追問
		for f in _follow_ups:
			_add_chip(str(f), false)
	else:
		var shown := 0
		for t in FieldMemory.TOPICS:
			if shown >= 2:
				break
			if not Journey.is_lit(t.id):
				_add_chip(t.hint)
				shown += 1
	_add_chip(THANKS)

func _add_chip(text: String, translate: bool = true) -> void:
	var label := Language.text(text) if translate else text
	var b := UIKit.chip(label)
	b.pressed.connect(func(): send(label))
	_chips.add_child(b)

func _refresh_qbook() -> void:
	if not is_instance_valid(_qbook_button):
		return
	_qbook_button.text = Language.text("問題簿 %d" % Journey.questions.size())
	if Journey.questions.is_empty():
		_qbook_label.text = Language.text("還沒有問題。\n問到阿公也答不出來的事，會記在這裡。下次田野的年輕人回永安，會帶去問庄裡的叔叔。")
	else:
		var lines := PackedStringArray()
		for i in range(Journey.questions.size()):
			lines.append("%d. %s" % [i + 1, Journey.questions[i]])
		_qbook_label.text = "\n".join(lines) + "\n\n" + Language.text("這些問題，田野團隊下次回永安，會帶去問庄裡的叔叔。")

func _toggle_qbook() -> void:
	_refresh_qbook()
	_qbook_panel.visible = not _qbook_panel.visible
	if WebBridge.is_web():
		if _qbook_panel.visible:
			WebBridge.hide_text_bar()
		else:
			WebBridge.show_text_bar(Language.text("想問阿公什麼？（例如：水底寮是什麼？）"), 120, Language.text("送出"))
	_layout()

func _show_toast(text: String, color: Color = FieldTheme.TEAL) -> void:
	if not is_instance_valid(_toast):
		return
	_toast.text = text
	var s := _toast.get_theme_stylebox("normal").duplicate() as StyleBoxFlat
	s.bg_color = color
	_toast.add_theme_stylebox_override("normal", s)
	_layout()
	var tw := create_tween()
	_toast.modulate.a = 0.0
	tw.tween_property(_toast, "modulate:a", 1.0, 0.18)
	tw.tween_interval(2.2)
	tw.tween_property(_toast, "modulate:a", 0.0, 0.4)

func _set_busy(value: bool) -> void:
	busy = value
	if not is_open or not is_instance_valid(_status):
		return
	if is_instance_valid(_send):
		_send.disabled = value
		_line.editable = not value
	for c in _chips.get_children():
		if c is Button:
			c.disabled = value
	WebBridge.set_text_busy(value)
	_status.text = Language.text("阿公想一想……") if value else ("" if AIClient.online else Language.text("（阿公今天耳朵不太好：離線模式，只能講幾段記得的故事）"))

# ---------------- conversation ----------------
func send(raw: String) -> void:
	var message := raw.strip_edges().left(120)
	if message.is_empty() or busy or not is_open:
		return
	if is_instance_valid(_line):
		_line.text = ""
	_add_bubble(false, message, false)
	var history: Array = Journey.chat_history.duplicate(true)
	Journey.add_turn("player", message)
	_set_busy(true)
	_dots()
	var res: Dictionary = await AIClient.post("/api/chat", {"message": message, "history": history, "state": Journey.state_for_ai()})
	var data: Dictionary = res.data if res.ok else FieldMemory.offline_reply(message, Journey.lit_ids())
	if not is_open:
		# 玩家先離開了：照樣把阿公的回答記進旅程，下次打開看得到
		busy = false
		Journey.add_turn("grandpa", str(data.get("reply", "")))
		return
	await apply_reply(data)
	_set_busy(false)

func _dots() -> void:
	var n := 0
	while busy and is_open and is_instance_valid(_status):
		n = (n + 1) % 4
		_status.text = Language.text("阿公想一想") + "．".repeat(n)
		await get_tree().create_timer(0.35, true).timeout

## 依 AI 回覆更新畫面與旅程（測試也直接呼叫這裡）
func apply_reply(data: Dictionary) -> void:
	var reply := str(data.get("reply", "")).strip_edges()
	if reply.is_empty():
		reply = "阿公想了一下……你再問一次好不好？"
	var concern := str(data.get("concern", "none"))
	if concern != "none":
		# 求救訊息：不算不禮貌、不點燈，固定附上求助資訊
		_add_bubble(true, reply, true, "help")
		Journey.add_turn("grandpa", reply)
		if not reply.contains("1925"):
			_add_bubble(true, Language.text(FieldMemory.HELP_TEXT), true, "help")
		_follow_ups = []
		_refresh_chips()
		return
	var kindness := str(data.get("kindness", "neutral"))
	Journey.note_kindness(kindness)
	_add_bubble(true, reply)
	Journey.add_turn("grandpa", reply)
	var fu = data.get("follow_ups", [])
	_follow_ups = fu.slice(0, 2) if fu is Array else []
	var topic := str(data.get("topic", "none"))
	if data.get("told_story", false) and kindness != "rude":
		if Journey.light(topic, kindness == "warm"):
			_celebrate(topic)
		# 說好話的回報：溫柔地問，阿公會想起叔叔的原話
		var quote := str(FieldMemory.topic(topic).get("quote", ""))
		if kindness == "warm" and not quote.is_empty() and not QuestManager.flag("quote_" + topic):
			QuestManager.set_flag("quote_" + topic)
			await get_tree().create_timer(1.0, true).timeout
			if not is_open:
				return
			_add_bubble(true, Language.text("（你問得好溫柔，阿公想起叔叔的原話——）") + "\n「" + Language.text(quote) + "」", true, "quote")
			_refresh_lanterns()
	if kindness == "rude":
		_show_toast(Language.text("阿公有點難過……說好話，換個溫柔的方式問問看。"), Color("8e3b2e"))
		_shake_lanterns()
	elif kindness == "warm" and not data.get("told_story", false):
		_show_toast(Language.text("阿公笑了。好話，讓人心裡暖暖的。"), FieldTheme.TEAL)
	var q := str(data.get("unanswered_question", "")).strip_edges()
	if kindness != "rude" and not q.is_empty() and Journey.add_question(q):
		await get_tree().create_timer(1.2, true).timeout
		if not is_open:
			return
		_show_toast(Language.text("記進問題簿：下次回永安，帶去問叔叔。"), Color("7a5a2a"))
	_refresh_qbook()
	_refresh_chips()
	_refresh_lanterns()
	if Journey.lit_count() >= 6 and not QuestManager.flag("all_lanterns"):
		QuestManager.set_flag("all_lanterns")
		await get_tree().create_timer(1.6, true).timeout
		if not is_open:
			return
		_add_bubble(true, Language.text("六盞燈都亮了。阿安，你知道嗎？這些故事沉在水底那麼久，今天全被你問上來了。阿公要把它們交給你，你幫阿公記著，好不好？"))
		Journey.add_turn("grandpa", "六盞燈都亮了。這些故事今天全被你問上來了。")

func _celebrate(topic: String) -> void:
	if not is_open:
		return
	_refresh_lanterns()
	GameFeel.play_cue("reward")
	var t := FieldMemory.topic(topic)
	_show_toast(Language.text("記憶燈亮了：%s" % t.get("lantern", "")), Color("b5612a"))
	if _lantern_icons.has(topic):
		var icon: TextureRect = _lantern_icons[topic].icon
		icon.pivot_offset = icon.size * 0.5
		var tw := create_tween()
		tw.tween_property(icon, "scale", Vector2(1.5, 1.5), 0.22).set_trans(Tween.TRANS_BACK)
		tw.tween_property(icon, "scale", Vector2.ONE, 0.35)

func _shake_lanterns() -> void:
	if not is_open:
		return
	for id in _lantern_icons:
		var icon: TextureRect = _lantern_icons[id].icon
		var tw := create_tween()
		tw.tween_property(icon, "modulate", Color(0.6, 0.6, 0.7), 0.12)
		tw.tween_property(icon, "modulate", Color.WHITE, 0.5)

func _relayout_soon() -> void:
	for i in range(3):
		await get_tree().process_frame
		_layout()
