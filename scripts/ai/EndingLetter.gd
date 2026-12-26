extends Node
## 終章「水底寮的約定」：玩家寫下一個約定，AI 依這一天真的發生過的事，寫一封阿公的信。

signal closed

const FieldTheme = preload("res://scripts/FieldTheme.gd")
const PAPER := "res://assets/ai/letter_paper.png"
const PORTRAIT := "res://assets/ai/grandpa_portrait.png"
const LANTERN_ON := "res://assets/ai/lantern_on.png"
const FIREFLY := "res://assets/ai/firefly.png"
const PRESETS := [
	"看到小動物，只拍照、不帶走",
	"回家多問長輩一個從前的故事",
	"出門帶水壺，少用一個塑膠瓶",
]

var is_open := false
var busy := false

var _layer: CanvasLayer
var _root: Control
var _sky: Control
var _panel: PanelContainer
var _content: VBoxContainer
var _footer: HFlowContainer
var _line: LineEdit
var _step := ""
var _fly_token := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	WebBridge.text_submitted.connect(_on_web_text)
	get_viewport().size_changed.connect(_layout)

func _on_web_text(text: String) -> void:
	if is_open and _step == "promise":
		submit(text)

func open() -> void:
	if is_open:
		return
	is_open = true
	_build()
	# 自動換行的文字第一次排版時寬度是 0，會把面板撐得很高；排好之後再定一次大小
	_relayout_soon()
	get_tree().paused = true
	# 只把十字鍵藏起來；不關掉觸控模式，手機上的字級（ui_scale）才會維持放大
	TouchControls.set_cinematic_mode(true)
	if Journey.letter.is_empty():
		_show_promise()
	else:
		_show_letter(Journey.letter, false)
	_fireflies()

func close() -> void:
	if not is_open or busy:
		return
	is_open = false
	WebBridge.hide_text_bar()
	if is_instance_valid(_layer):
		_layer.queue_free()
	get_tree().paused = false
	TouchControls.set_cinematic_mode(false)
	closed.emit()

func _unhandled_input(event: InputEvent) -> void:
	if is_open and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()

func _build() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 33
	add_child(_layer)
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(_root)
	var night := ColorRect.new()
	night.set_anchors_preset(Control.PRESET_FULL_RECT)
	night.color = Color(0.06, 0.15, 0.17, 0.93)
	_root.add_child(night)
	_sky = Control.new()
	_sky.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_sky)
	_panel = PanelContainer.new()
	var paper := StyleBoxTexture.new()
	paper.texture = load(PAPER)
	paper.set_texture_margin_all(24)
	paper.content_margin_left = 40
	paper.content_margin_right = 40
	paper.content_margin_top = 72
	paper.content_margin_bottom = 66
	_panel.add_theme_stylebox_override("panel", paper)
	_root.add_child(_panel)
	var frame := VBoxContainer.new()
	frame.add_theme_constant_override("separation", 10)
	_panel.add_child(frame)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame.add_child(scroll)
	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 10)
	scroll.add_child(_content)
	# 按鈕固定在信紙下緣，不會被長信擠出畫面
	_footer = HFlowContainer.new()               # 英文按鈕比較長，放不下就換行，不要把信紙撐寬
	_footer.alignment = FlowContainer.ALIGNMENT_CENTER
	_footer.add_theme_constant_override("h_separation", 8)
	_footer.add_theme_constant_override("v_separation", 6)
	frame.add_child(_footer)
	_layout()

func _layout() -> void:
	if not is_open or not is_instance_valid(_panel):
		return
	var vp := get_viewport().get_visible_rect().size
	var reserve := WebBridge.text_bar_fraction() * vp.y + 6.0 if WebBridge.is_web() and _step == "promise" else 0.0
	UIKit.fit_center(_panel, Vector2(vp.x, vp.y - reserve), Vector2(540, 820))

func _clear() -> void:
	for c in _content.get_children():
		c.queue_free()
	for c in _footer.get_children():
		c.queue_free()

func _heading(text: String) -> void:
	var h := UIKit.label(text, 22, Color("7a3b1c"))
	h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_content.add_child(h)

# ---------------- step 1: 約定 ----------------
func _show_promise() -> void:
	_step = "promise"
	_clear()
	_heading(Language.text("水底寮的約定"))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var face := UIKit.tex(PORTRAIT, 64)
	face.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(face)
	var talk := UIKit.label(Language.text("阿安，今天辛苦了。\n水底寮的故事，阿公都交給你了。回去以後，你想跟這片山、這片水，約定一件什麼事？\n\n不用很大，做得到的就好。"), 16)
	talk.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(talk)
	_content.add_child(row)
	_content.add_child(UIKit.label(Language.text("選一個，或寫下你自己的約定："), 13, FieldTheme.MUTED))
	for p in PRESETS:
		var b := UIKit.chip(Language.text(p))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var text: String = Language.text(p)
		b.pressed.connect(func(): submit(text))
		_content.add_child(b)
	if WebBridge.is_web():
		WebBridge.show_text_bar(Language.text("寫下你自己的約定（40 字內）"), 40, Language.text("約定"))
		get_tree().create_timer(0.15, true).timeout.connect(_layout)
	else:
		var input := HBoxContainer.new()
		_line = LineEdit.new()
		_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_line.max_length = 40
		_line.placeholder_text = Language.text("寫下你自己的約定（40 字內）")
		_line.add_theme_font_size_override("font_size", UIKit.fs(15))
		_line.text_submitted.connect(submit)
		input.add_child(_line)
		var ok := UIKit.button(Language.text("約定"), true)
		ok.pressed.connect(func(): submit(_line.text))
		input.add_child(ok)
		_content.add_child(input)
	var later := UIKit.button(Language.text("我再想一想"), false, 13)
	later.pressed.connect(close)
	_footer.add_child(later)
	_layout()

# ---------------- step 2: 寫信 ----------------
func submit(raw: String) -> void:
	var promise := raw.strip_edges().left(40)
	if promise.is_empty() or busy or _step != "promise":
		return
	if FieldMemory.is_concern(promise):
		# 求救訊息不寫成約定，直接給求助資訊
		WebBridge.hide_text_bar()
		_show_letter({"title": Language.text("阿公很擔心你"), "text": Language.text(FieldMemory.HELP_TEXT), "ok": false, "concern": "self_harm"}, false)
		return
	_step = "writing"
	busy = true
	WebBridge.hide_text_bar()
	_clear()
	_heading(Language.text("水底寮的約定"))
	var lantern := UIKit.tex(LANTERN_ON, 72)
	_content.add_child(lantern)
	var waiting := UIKit.label(Language.text("阿公戴起老花眼鏡，一個字一個字慢慢寫……"), 15, FieldTheme.TEAL)
	waiting.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_content.add_child(waiting)
	_layout()
	var tw := create_tween().set_loops()
	tw.tween_property(lantern, "modulate:a", 0.55, 0.6)
	tw.tween_property(lantern, "modulate:a", 1.0, 0.6)
	var res: Dictionary = await AIClient.post("/api/letter", {"promise": promise, "state": Journey.state_for_ai()}, 45.0)
	tw.kill()
	busy = false
	if not is_open:
		return
	var letter: Dictionary
	if res.ok and str(res.data.get("letter", "")).length() > 20:
		letter = {"title": str(res.data.get("title", "水底寮的約定")), "text": str(res.data.letter),
			"echo": str(res.data.get("promise_echo", promise)), "ok": bool(res.data.get("promise_ok", true)),
			"concern": str(res.data.get("concern", "none")), "offline": false}
	else:
		letter = offline_letter(promise)
	if letter.ok:
		Journey.promise = promise
		Journey.letter = letter
		Journey.save()
		InventoryManager.add_item("Grandpa_Letter")
		QuestManager.set_flag("promise_made")
		GameFeel.play_cue("reward")
	_show_letter(letter, true)

## 連不上 AI 時，用旅程紀錄組一封信（不產生新的事實）
static func _sep() -> String:
	return ", " if Language.locale == "en" else "、"

static func offline_letter(promise: String) -> Dictionary:
	var parts := PackedStringArray()
	parts.append(Language.text("阿安："))
	if QuestManager.stage >= 7:
		parts.append(Language.text("今天你替阿公跑完了巡守隊的工作，臂章戴起來真好看。"))
	elif QuestManager.flag("slider_reported"):
		parts.append(Language.text("今天你替阿公巡守，看到紅耳龜沒有抓，是拍照、記下來。"))
	elif QuestManager.stage >= 1:
		parts.append(Language.text("今天你替阿公跑了一段巡守的路。"))
	else:
		parts.append(Language.text("今天你陪阿公坐了一下午。"))
	var traps := QuestManager.count("traps_removed")
	if traps > 0:
		parts.append(Language.text("你拆掉了 %d 個捕獸籠，山上的食蛇龜會謝謝你。" % traps))
	var lit := Journey.lit_ids().map(func(id): return FieldMemory.topic(id).get("lantern", ""))
	if not lit.is_empty():
		parts.append(Language.text("你問得溫柔，阿公想起了「%s」的故事。" % _sep().join(PackedStringArray(lit))))
	var names := Journey.photo_names()
	if not names.is_empty():
		parts.append(Language.text("你在自己住的地方拍了%s，只拍照、沒有帶走，這就是巡守隊。" % _sep().join(PackedStringArray(names.slice(0, 3)))))
	if not Journey.questions.is_empty():
		parts.append(Language.text("你問的問題，阿公答不出來，年輕人下次回永安，會帶去問庄裡的叔叔。"))
	parts.append(Language.text("你說要「%s」。阿公記住了，你也要記住。" % promise))
	parts.append(Language.text("水底寮沉在水下，可是有人記得，它就不會不見。"))
	parts.append(Language.text("阿公"))
	return {"title": Language.text("水底寮的約定"), "text": "\n".join(parts), "echo": promise, "ok": true, "offline": true}

# ---------------- step 3: 信 ----------------
func _show_letter(letter: Dictionary, fresh: bool) -> void:
	_step = "letter"
	_clear()
	_heading(str(letter.get("title", "水底寮的約定")))
	if not letter.get("offline", false) and str(letter.get("concern", "none")) == "none" and letter.get("ok", true):
		var ai_note := UIKit.label(Language.text("這封信由 AI 依你這次的旅程寫成。"), 11, FieldTheme.MUTED)
		ai_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_content.add_child(ai_note)
	var body := UIKit.label(str(letter.get("text", "")), 16, Color("3b2a1a"))
	body.add_theme_constant_override("line_spacing", 6)
	_content.add_child(body)
	var typing: Tween = null
	if fresh:
		body.visible_ratio = 0.0
		typing = create_tween()
		typing.tween_property(body, "visible_ratio", 1.0, clampf(body.text.length() / 26.0, 2.0, 9.0))
	if str(letter.get("concern", "none")) != "none":
		if not str(letter.get("text", "")).contains("1925"):
			_content.add_child(UIKit.label(Language.text(FieldMemory.HELP_TEXT), 14, Color("6b2416")))
		var back_help := UIKit.button(Language.text("回到永安"), true)
		back_help.pressed.connect(close)
		_footer.add_child(back_help)
		_layout()
		return
	if not letter.get("ok", true):
		var redo := UIKit.label(Language.text("阿公想請你換一個對自然、對別人都好的約定。"), 14, Color("8e3b2e"))
		_content.add_child(redo)
		var again := UIKit.button(Language.text("重新寫約定"), true)
		again.pressed.connect(_show_promise)
		_content.add_child(again)
		_layout()
		return
	var lanterns := HBoxContainer.new()
	lanterns.alignment = BoxContainer.ALIGNMENT_CENTER
	for id in Journey.lit_ids():
		var icon := UIKit.tex(LANTERN_ON, 26)
		icon.tooltip_text = FieldMemory.topic(id).get("lantern", "")
		lanterns.add_child(icon)
	if lanterns.get_child_count() > 0:
		_content.add_child(lanterns)
	var echo := str(letter.get("echo", Journey.promise))
	if not echo.is_empty():
		var p := UIKit.label(Language.text("我的約定：") + echo, 15, FieldTheme.TEAL)
		p.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_content.add_child(p)
	if not Journey.questions.is_empty():
		_content.add_child(UIKit.label(Language.text("問題簿裡的 %d 個問題，會由田野團隊帶回永安，請教庄裡的長輩。" % Journey.questions.size()), 12, FieldTheme.MUTED))
	var credit := UIKit.label(Language.text("本作中的永安故事，來自在地長輩的口述。謝謝你成為小小巡守隊員。"), 11, FieldTheme.MUTED)
	credit.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_content.add_child(credit)
	var buttons := _footer
	var save := UIKit.button(Language.text("存成圖片"), false)
	save.pressed.connect(_save_image)
	buttons.add_child(save)
	if typing:
		# 信還沒寫完就截圖會只截到半封
		save.disabled = true
		typing.finished.connect(func():
			if is_instance_valid(save):
				save.disabled = false)
	var rewrite := UIKit.button(Language.text("重新約定"), false)
	rewrite.pressed.connect(_show_promise)      # 新的信寫好之前，舊的信留著
	buttons.add_child(rewrite)
	var back := UIKit.button(Language.text("回到永安"), true)
	back.pressed.connect(close)
	buttons.add_child(back)
	_layout()

func _save_image() -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var png := img.save_png_to_buffer()
	if WebBridge.is_web():
		WebBridge.download_png(png, "水底寮的約定.png")
	else:
		var f := FileAccess.open("user://水底寮的約定.png", FileAccess.WRITE)
		if f:
			f.store_buffer(png)
			f.close()

# ---------------- 螢火蟲 ----------------
func _fireflies() -> void:
	_fly_token += 1
	var token := _fly_token
	var tex: Texture2D = load(FIREFLY)
	while is_open and is_instance_valid(_sky) and token == _fly_token:
		var vp := get_viewport().get_visible_rect().size
		var fly := TextureRect.new()
		fly.texture = tex
		fly.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var s := randf_range(10.0, 22.0)
		fly.size = Vector2(s, s)
		fly.position = Vector2(randf_range(0, vp.x), vp.y + 10)
		fly.modulate.a = 0.0
		_sky.add_child(fly)
		var dur := randf_range(6.0, 11.0)
		var tw := create_tween().set_parallel(true)
		tw.tween_property(fly, "position:y", randf_range(-20, vp.y * 0.4), dur).set_trans(Tween.TRANS_SINE)
		tw.tween_property(fly, "position:x", fly.position.x + randf_range(-60, 60), dur).set_trans(Tween.TRANS_SINE)
		var fade := create_tween()
		fade.tween_property(fly, "modulate:a", randf_range(0.5, 0.95), 1.2)
		fade.tween_interval(maxf(0.5, dur - 2.6))
		fade.tween_property(fly, "modulate:a", 0.0, 1.4)
		fade.tween_callback(fly.queue_free)
		await get_tree().create_timer(randf_range(0.25, 0.6), true).timeout

func _relayout_soon() -> void:
	for i in range(3):
		await get_tree().process_frame
		_layout()
