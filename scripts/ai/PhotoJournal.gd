extends Node
## 第一章「拍照，不帶走」：巡守相機。玩家在真實世界拍一張生物照片，
## AI 認出是什麼、教怎麼認、提醒對牠最好的做法，做成一張巡守圖鑑卡。

signal closed

const FieldTheme = preload("res://scripts/FieldTheme.gd")
const CAMERA := "res://assets/items/patrol_camera.png"
const STAMP := "res://assets/ai/stamp_keep.png"
const PORTRAIT := "res://assets/ai/grandpa_portrait.png"
const CONFIDENCE := {"high": "很有把握", "medium": "大概是", "low": "不太確定"}

var is_open := false
var busy := false

var _layer: CanvasLayer
var _root: Control
var _panel: PanelContainer
var _body: VBoxContainer
var _grid: GridContainer
var _stage: VBoxContainer
var _take: Button
var _file_dialog: FileDialog

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	WebBridge.photo_picked.connect(_on_picked)
	WebBridge.photo_failed.connect(func(_r): _set_take_enabled(true))
	WebBridge.photo_cancelled.connect(func(): _set_take_enabled(true))
	get_viewport().size_changed.connect(_layout)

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
	_refresh_grid()
	if Journey.photos.is_empty():
		_show_intro()
	else:
		_show_card(Journey.photos[0], false)

func close() -> void:
	if not is_open or busy:
		return
	is_open = false
	WebBridge.hide_photo_picker()
	if is_instance_valid(_layer):
		_layer.queue_free()
	get_tree().paused = false
	TouchControls.set_cinematic_mode(false)
	closed.emit()

func _unhandled_input(event: InputEvent) -> void:
	if is_open and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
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
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_panel.add_child(scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 10)
	scroll.add_child(_body)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	_body.add_child(head)
	head.add_child(UIKit.tex(CAMERA, 46))
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.add_theme_constant_override("separation", 0)
	head.add_child(titles)
	var title := UIKit.label(Language.text("巡守相機 · 拍照，不帶走"), 18, FieldTheme.INK, false)
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.clip_text = true
	titles.add_child(title)
	titles.add_child(UIKit.label(Language.text("把遊戲裡的巡守，帶回你真實生活的地方。辨認由 AI 產生，可能會認錯。"), 12, FieldTheme.MUTED))
	var leave := UIKit.button(Language.text("離開"), true, 14)
	leave.pressed.connect(close)
	head.add_child(leave)

	_stage = VBoxContainer.new()
	_stage.add_theme_constant_override("separation", 8)
	_body.add_child(_stage)

	_take = UIKit.button(Language.text("拍一張給阿公看"), true, 16)
	_take.custom_minimum_size.y = 44 * UIKit.scale()
	_take.pressed.connect(_pick)
	_body.add_child(_take)

	_body.add_child(UIKit.label(Language.text("我的巡守日誌"), 14, FieldTheme.TEAL, false))
	_grid = GridContainer.new()
	_grid.columns = 4
	_grid.add_theme_constant_override("h_separation", 8)
	_grid.add_theme_constant_override("v_separation", 8)
	_body.add_child(_grid)
	var privacy := UIKit.label(AIClient.photo_privacy_text(), 11, FieldTheme.MUTED)
	_body.add_child(privacy)
	_layout()

func _layout() -> void:
	if not is_open or not is_instance_valid(_panel):
		return
	var vp := get_viewport().get_visible_rect().size
	UIKit.fit_center(_panel, vp, Vector2(560, 860))
	_grid.columns = 4 if _panel.size.x > 380 else 3

func _clear_stage() -> void:
	for c in _stage.get_children():
		c.queue_free()

func _grandpa_says(text: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var face := UIKit.tex(PORTRAIT, 40)
	face.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(face)
	var bubble := PanelContainer.new()
	bubble.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bubble.add_theme_stylebox_override("panel", UIKit.bubble(true))
	bubble.add_child(UIKit.label(text, 15))
	row.add_child(bubble)
	_stage.add_child(row)

func _show_intro() -> void:
	_clear_stage()
	if QuestManager.flag("slider_reported"):
		_grandpa_says(Language.text("阿安，今天在沙灘上，你看到紅耳龜，沒有抓，是拍照、記下來。巡守隊就是這樣。\n\n回到你住的地方，也這樣做好不好？公園的樹、陽台的花、路邊的鳥、牆上的蝸牛都可以。只拍照，不帶走，拍回來給阿公看。"))
	else:
		_grandpa_says(Language.text("巡守隊看到動物，不抓、不帶走，只拍照、記下來。\n\n回到你住的地方，也這樣做好不好？公園的樹、陽台的花、路邊的鳥、牆上的蝸牛都可以。只拍照，不帶走，拍回來給阿公看。"))

func _set_take_enabled(value: bool) -> void:
	if is_instance_valid(_take):
		_take.disabled = not value

func _pick() -> void:
	if busy:
		return
	_set_take_enabled(false)
	if WebBridge.is_web():
		WebBridge.show_photo_picker(Language.text("巡守相機"), Language.text("拍一張身邊的生物：植物、昆蟲、鳥、貓狗都可以。\n記得：只拍照，不帶走，也不要靠太近。\n照片會傳給 AI 辨認，請不要拍到人臉或個人資料。"))
		return
	if not is_instance_valid(_file_dialog):
		_file_dialog = FileDialog.new()
		_file_dialog.process_mode = Node.PROCESS_MODE_ALWAYS
		_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
		_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		_file_dialog.filters = PackedStringArray(["*.jpg, *.jpeg, *.png ; 照片"])
		_file_dialog.use_native_dialog = true
		_file_dialog.file_selected.connect(_on_file)
		_file_dialog.canceled.connect(func(): _set_take_enabled(true))
		add_child(_file_dialog)
	_file_dialog.popup_centered_ratio(0.8)

func _on_file(path: String) -> void:
	var img := Image.load_from_file(path)
	if img == null or img.is_empty():
		_set_take_enabled(true)
		return
	_on_picked(_encode(img, 1024, 0.82), _encode(img, 192, 0.75))

static func _encode(img: Image, max_side: int, quality: float) -> String:
	var copy := img.duplicate() as Image
	var s := minf(1.0, float(max_side) / maxf(copy.get_width(), copy.get_height()))
	if s < 1.0:
		copy.resize(maxi(1, int(copy.get_width() * s)), maxi(1, int(copy.get_height() * s)), Image.INTERPOLATE_LANCZOS)
	if copy.get_format() != Image.FORMAT_RGB8:
		copy.convert(Image.FORMAT_RGB8)
	return Marshalls.raw_to_base64(copy.save_jpg_to_buffer(quality))

static func texture_from_b64(b64: String) -> Texture2D:
	if b64.is_empty():
		return null
	var img := Image.new()
	if img.load_jpg_from_buffer(Marshalls.base64_to_raw(b64)) != OK:
		return null
	return ImageTexture.create_from_image(img)

func _on_picked(full_b64: String, thumb_b64: String) -> void:
	if not is_open:
		return
	await analyze(full_b64, thumb_b64)

## 送照片給 AI，做成卡片（測試會直接呼叫）
func analyze(full_b64: String, thumb_b64: String) -> Dictionary:
	busy = true
	_set_take_enabled(false)
	_clear_stage()
	var preview := TextureRect.new()
	preview.texture = texture_from_b64(full_b64)
	preview.custom_minimum_size = Vector2(0, 180 * UIKit.scale())
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_stage.add_child(preview)
	var waiting := UIKit.label(Language.text("阿公戴上老花眼鏡，仔細看……"), 15, FieldTheme.TEAL)
	waiting.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stage.add_child(waiting)
	var res: Dictionary = await AIClient.post("/api/photo", {"image": full_b64, "media_type": "image/jpeg"}, 45.0)
	busy = false
	_set_take_enabled(true)
	if not is_open:
		return {}
	_clear_stage()
	if not res.ok:
		if res.status == 429:
			_grandpa_says(Language.text("阿公今天看太多照片了，眼睛有點累……等一分鐘再拍給阿公看好不好？"))
		else:
			_grandpa_says(Language.text("阿公的老花眼鏡起霧了……（現在連不上辨識服務）\n照片先留在你手機裡，等一下再拍給阿公看好不好？"))
		return {}
	var d: Dictionary = res.data
	if not d.get("is_living_thing", false):
		_grandpa_says(str(d.get("grandpa_comment", "這好像不是生物喔，去外面找找看？")))
		return d
	var card := {
		"name": str(d.get("name", "")), "kind": str(d.get("kind", "")),
		"confidence": str(d.get("confidence", "low")),
		"how": str(d.get("how_to_tell", "")), "action": str(d.get("kind_action", "")),
		"comment": str(d.get("grandpa_comment", "")), "link": str(d.get("yongan_link", "")),
		"held": bool(d.get("held_or_trapped", false)),
		# 照片裡有人的話，不把縮圖留在瀏覽器裡
		"thumb": "" if d.get("has_person", false) else thumb_b64,
		"person": bool(d.get("has_person", false)),
		"date": Time.get_date_string_from_system(),
	}
	var first := Journey.keepable_photo_count() == 0
	Journey.add_photo(card)
	if not card.held:
		QuestManager.set_flag("photo_taken")
	_show_card(card, true, full_b64)
	_refresh_grid()
	if first and not card.held:
		GameFeel.play_cue("reward")
	return card

func _show_card(card: Dictionary, fresh: bool, full_b64: String = "") -> void:
	_clear_stage()
	var frame := PanelContainer.new()
	var fs := StyleBoxFlat.new()
	fs.bg_color = Color("fbf3de")
	fs.border_color = FieldTheme.GOLD
	fs.set_border_width_all(3)
	fs.set_corner_radius_all(12)
	fs.set_content_margin_all(12)
	frame.add_theme_stylebox_override("panel", fs)
	_stage.add_child(frame)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	frame.add_child(col)
	var photo_holder := Control.new()
	photo_holder.custom_minimum_size = Vector2(0, 190 * UIKit.scale())
	col.add_child(photo_holder)
	var photo := TextureRect.new()
	photo.texture = texture_from_b64(full_b64 if not full_b64.is_empty() else str(card.get("thumb", "")))
	photo.set_anchors_preset(Control.PRESET_FULL_RECT)
	photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	photo_holder.add_child(photo)
	var stamp := UIKit.tex(STAMP, 92)
	# 被抓住、還沒放回的生物不蓋「只帶走照片」章
	stamp.visible = not card.get("held", false)
	stamp.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	stamp.position = Vector2(-96, -96) * UIKit.scale()
	photo_holder.add_child(stamp)
	stamp.anchor_left = 1.0
	stamp.anchor_top = 1.0
	stamp.anchor_right = 1.0
	stamp.anchor_bottom = 1.0
	stamp.offset_left = -96 * UIKit.scale()
	stamp.offset_top = -92 * UIKit.scale()
	stamp.offset_right = -4
	stamp.offset_bottom = 0
	if fresh:
		stamp.pivot_offset = Vector2(46, 46) * UIKit.scale()
		stamp.scale = Vector2(2.2, 2.2)
		stamp.modulate.a = 0.0
		var tw := create_tween()
		tw.tween_interval(0.5)
		tw.tween_property(stamp, "modulate:a", 1.0, 0.08)
		tw.parallel().tween_property(stamp, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var title := HBoxContainer.new()
	col.add_child(title)
	var name_label := UIKit.label(str(card.get("name", "")), 20, FieldTheme.INK)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_child(name_label)
	var conf := UIKit.label(Language.text(CONFIDENCE.get(card.get("confidence", "low"), "不太確定")), 12, FieldTheme.PAPER, false)
	conf.add_theme_stylebox_override("normal", FieldTheme.panel(true, 5))
	conf.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title.add_child(conf)
	if not str(card.get("how", "")).is_empty():
		col.add_child(UIKit.label(Language.text("怎麼認：") + str(card.how), 14, FieldTheme.INK))
	if not str(card.get("action", "")).is_empty():
		col.add_child(UIKit.label(Language.text("對牠最好的做法：") + str(card.action), 14, FieldTheme.TEAL))
	if not str(card.get("link", "")).is_empty():
		col.add_child(UIKit.label(Language.text("在永安：") + str(card.link), 14, Color("8a5a1c")))
	if card.get("held", false):
		var warn := UIKit.label(Language.text("這張還不算數：先把牠放回原來的地方，再拍一張牠自由的樣子給阿公看。"), 14, Color("8e3b2e"))
		col.add_child(warn)
	if card.get("person", false):
		col.add_child(UIKit.label(Language.text("照片裡有人，所以阿公沒有把照片留下來。下次只拍生物就好。"), 12, FieldTheme.MUTED))
	col.add_child(UIKit.label(str(card.get("date", "")), 11, FieldTheme.MUTED, false))
	if not str(card.get("comment", "")).is_empty():
		_grandpa_says(str(card.comment))

func _refresh_grid() -> void:
	if not is_instance_valid(_grid):
		return
	for c in _grid.get_children():
		c.queue_free()
	if Journey.photos.is_empty():
		_grid.add_child(UIKit.label(Language.text("還沒有照片。"), 13, FieldTheme.MUTED, false))
		return
	for card in Journey.photos:
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(96, 112) * UIKit.scale()
		b.tooltip_text = str(card.get("name", ""))
		var s := StyleBoxFlat.new()
		s.bg_color = Color("fbf3de")
		s.border_color = Color("d8c69d")
		s.set_border_width_all(2)
		s.set_corner_radius_all(8)
		b.add_theme_stylebox_override("normal", s)
		var hs := s.duplicate() as StyleBoxFlat
		hs.border_color = FieldTheme.TEAL
		b.add_theme_stylebox_override("hover", hs)
		b.add_theme_stylebox_override("pressed", hs)
		var v := VBoxContainer.new()
		v.set_anchors_preset(Control.PRESET_FULL_RECT)
		v.offset_left = 4
		v.offset_top = 4
		v.offset_right = -4
		v.offset_bottom = -4
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(v)
		var t := TextureRect.new()
		t.texture = texture_from_b64(str(card.get("thumb", "")))
		t.size_flags_vertical = Control.SIZE_EXPAND_FILL
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(t)
		var n := UIKit.label(str(card.get("name", "")).left(8), 11, FieldTheme.INK, false)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		n.clip_text = true
		v.add_child(n)
		var data: Dictionary = card
		b.pressed.connect(func(): _show_card(data, false))
		_grid.add_child(b)

func _relayout_soon() -> void:
	for i in range(3):
		await get_tree().process_frame
		_layout()
