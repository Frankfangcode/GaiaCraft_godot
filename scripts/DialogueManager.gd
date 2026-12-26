extends Node
## 對話框：打字機文字、可選附圖（圖鑑卡）、以及選項式問答（鍵盤上下＋Z、或直接點按鈕）。

signal dialogue_ended
signal choice_made(index: int)
signal typing_finished

var is_active := false

const FieldTheme = preload("res://scripts/FieldTheme.gd")
const CHARS_PER_SEC := 38.0
const IMAGE_SIZE := 92.0
const CHOICE_H := 36.0

var _canvas_layer: CanvasLayer
var _panel: Panel
var _label: Label
var _arrow: Label
var _image: TextureRect
var _image_frame: Panel
var _choice_box: VBoxContainer
var _choice_buttons: Array[Button] = []
var _choice_index := 0
var _choosing := false
var _full_text := ""
var _shown := 0.0
var _typing := false
var _speaker: Label
const REOPEN_GUARD_MS := 300
var _closed_at := -REOPEN_GUARD_MS
var _speaker_name := ""
var _pages: Array[String] = []
var _portrait: Texture2D
var _measure: Label
var _choice_scroll: ScrollContainer
var _pending_options: Array = []
var _layout_size := Vector2.ZERO
var _layout_scale := 0.0
var _panel_pressed := false
var _panel_press_position := Vector2.ZERO
var _page_has_speaker := true

func _ready() -> void:
	_build_ui()

func _build_ui() -> void:
	_canvas_layer = CanvasLayer.new()
	_canvas_layer.layer = 10
	add_child(_canvas_layer)

	_panel = Panel.new()
	_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_panel.offset_top = -132
	_panel.offset_left = 14
	_panel.offset_right = -14
	_panel.offset_bottom = -10
	_panel.visible = false
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.gui_input.connect(_on_panel_input)
	_canvas_layer.add_child(_panel)

	_panel.add_theme_stylebox_override("panel", FieldTheme.panel())

	var inner := Panel.new()
	inner.set_anchors_preset(Control.PRESET_FULL_RECT)
	inner.offset_left = 4
	inner.offset_top = 4
	inner.offset_right = -4
	inner.offset_bottom = -4
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var inner_style := StyleBoxFlat.new()
	inner_style.bg_color = Color(0, 0, 0, 0)
	inner_style.border_color = Color(0.73, 0.65, 0.44, 0.24)
	inner_style.set_border_width_all(1)
	inner_style.set_corner_radius_all(4)
	inner.add_theme_stylebox_override("panel", inner_style)
	_panel.add_child(inner)

	_speaker = Label.new()
	_speaker.position = Vector2(18, -19)
	_speaker.add_theme_font_size_override("font_size", 13)
	_speaker.add_theme_color_override("font_color", FieldTheme.PAPER)
	_speaker.add_theme_stylebox_override("normal", FieldTheme.panel(true, 7))
	_speaker.visible = false
	_panel.add_child(_speaker)

	# 圖鑑卡（左側）
	_image_frame = Panel.new()
	_image_frame.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_image_frame.offset_left = 14
	_image_frame.offset_top = 14
	_image_frame.offset_right = 14 + IMAGE_SIZE + 8
	_image_frame.offset_bottom = 14 + IMAGE_SIZE + 8
	_image_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var frame_style := StyleBoxFlat.new()
	frame_style.bg_color = Color(0.93, 0.90, 0.80, 1.0)
	frame_style.border_color = Color(0.55, 0.45, 0.30, 1.0)
	frame_style.set_border_width_all(2)
	frame_style.set_corner_radius_all(4)
	_image_frame.add_theme_stylebox_override("panel", frame_style)
	_image_frame.visible = false
	_panel.add_child(_image_frame)
	_image = TextureRect.new()
	_image.set_anchors_preset(Control.PRESET_FULL_RECT)
	_image.offset_left = 4
	_image.offset_top = 4
	_image.offset_right = -4
	_image.offset_bottom = -4
	_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_image.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_image_frame.add_child(_image)

	_label = Label.new()
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_label.offset_left = 18
	_label.offset_top = 12
	_label.offset_right = -30
	_label.offset_bottom = -12
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override("font_size", 16)
	_label.add_theme_color_override("font_color", FieldTheme.INK)
	_label.add_theme_constant_override("line_spacing", 4)
	_panel.add_child(_label)

	_measure = Label.new()
	_measure.visible = false
	_measure.autowrap_mode = _label.autowrap_mode
	_measure.add_theme_constant_override("line_spacing", 4)
	_measure.add_theme_font_override("font", _label.get_theme_font("font"))
	_canvas_layer.add_child(_measure)

	_choice_scroll = ScrollContainer.new()
	_choice_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_choice_scroll.visible = false
	_panel.add_child(_choice_scroll)
	_choice_box = VBoxContainer.new()
	_choice_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_choice_box.add_theme_constant_override("separation", 2)
	_choice_box.visible = false
	_choice_scroll.add_child(_choice_box)

	_arrow = Label.new()
	_arrow.text = "▼"
	_arrow.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_arrow.offset_left = -30
	_arrow.offset_top = -26
	_arrow.offset_right = -12
	_arrow.offset_bottom = -8
	_arrow.add_theme_font_size_override("font_size", 12)
	_arrow.add_theme_color_override("font_color", FieldTheme.TEAL)
	_arrow.visible = false
	_panel.add_child(_arrow)
	var tween := create_tween().set_loops()
	tween.tween_property(_arrow, "modulate:a", 0.4, 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(_arrow, "modulate:a", 1.0, 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

## Use the same Label shaper, font, width and line spacing as the visible text.
## Font.get_multiline_string_size alone misses Label wrapping/spacing behavior.
func _text_height(text: String, width: float, font_size: int) -> float:
	_measure.add_theme_font_size_override("font_size", font_size)
	_measure.text = text
	_measure.size = Vector2(maxf(1.0, width), 0)
	return ceilf(_measure.get_minimum_size().y)

func _metrics() -> Dictionary:
	var viewport := get_viewport().get_visible_rect().size
	var width := viewport.x - 28.0
	var max_height := viewport.y - _touch_reserved_height() - 46.0
	var choices_height := 0.0
	var choice_width := width - 36.0 - 14.0 # reserve a scrollbar without changing wrapping
	for option in _pending_options:
		choices_height += maxf(_choice_h(), _text_height("▶ " + str(option), choice_width - 16.0, _choice_font_size()) + 12.0) + 2.0
	choices_height = minf(choices_height, maxf(0.0, max_height - 120.0))
	var text_budget := minf(124.0 * _ui_scale(), max_height - choices_height - 40.0)
	var portrait_side := minf(IMAGE_SIZE + 8.0, text_budget) if _portrait else 0.0
	var text_left := 18.0 + (portrait_side + 12.0 if _portrait else 0.0)
	return {"width": width, "text_width": width - text_left - 30.0,
		"text_left": text_left, "text_budget": text_budget, "portrait_side": portrait_side,
		"choices_height": choices_height, "choice_width": choice_width}

func _paginate(text: String) -> void:
	_pages.clear()
	var metrics := _metrics()
	var page := ""
	for ch in text:
		var candidate := page + ch
		if not page.is_empty() and _text_height(candidate, metrics.text_width, _text_size()) > metrics.text_budget:
			# Prefer a word/sentence boundary; preserve the exact unread text.
			# 先找句子結束的地方；真的沒有，才在空格斷開
			var split := page.length()
			for stops in ["\n。！？；.!?;", " "]:
				for i in range(page.length() - 1, int(page.length() * 0.45), -1):
					if page[i] in stops:
						split = i + 1
						break
				if split < page.length():
					break
			_pages.append(page.left(split))
			page = page.substr(split) + ch
		else:
			page = candidate
	if not page.is_empty():
		_pages.append(page)

func _layout(image: Texture2D, choice_count: int) -> void:
	var metrics := _metrics()
	# Page-breaking whitespace belongs to the raw dialogue, but it must not create
	# empty visual rows at the bottom of the current page.
	var text_h := _text_height(_label.text, metrics.text_width, _text_size())
	var body_h := maxf(text_h, metrics.portrait_side)
	var choice_h: float = metrics.choices_height if choice_count > 0 else 0.0
	var height := body_h + 32.0 + (choice_h + 8.0 if choice_count > 0 else 0.0)
	var bottom := 10.0 + _touch_reserved_height()
	_panel.offset_bottom = -bottom
	_panel.offset_top = -bottom - height
	_image.texture = image
	_image_frame.visible = image != null
	_image_frame.position = Vector2(18, 12)
	_image_frame.size = Vector2.ONE * metrics.portrait_side
	_label.add_theme_font_size_override("font_size", _text_size())
	_label.offset_left = metrics.text_left
	_label.offset_top = 12.0
	_label.offset_bottom = -(height - 12.0 - body_h)
	_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_choice_scroll.position = Vector2(18, body_h + 20.0)
	_choice_scroll.size = Vector2(metrics.width - 36.0, choice_h)
	_fit_speaker(metrics.width - 36.0)
	_layout_size = get_viewport().get_visible_rect().size
	_layout_scale = _ui_scale()

## 名牌照「現在這個名字」重量一次大小。
## Label 換行時會拿上一個名字的寬度來算高度：前一個人叫「阿公」，下一個名字很長，
## 就會被當成好幾行，牌子變得很高、蓋住第一行字。所以先不換行，放不下才換行。
func _fit_speaker(max_width: float) -> void:
	_speaker.autowrap_mode = TextServer.AUTOWRAP_OFF
	var fitted := _speaker.get_minimum_size()
	if fitted.x > max_width:
		_speaker.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_speaker.size.x = max_width
		fitted = Vector2(max_width, _speaker.get_minimum_size().y)
	_speaker.size = fitted
	_speaker.position.y = -fitted.y + 7.0

func _reflow() -> void:
	# Keep the current page and all unread text, including intentional whitespace.
	var remaining := _full_text + "".join(_pages)
	var was_typing := _typing
	var shown := _shown
	var selected := _choice_index
	_paginate(remaining)
	_display_page(_pages.pop_front() if not _pages.is_empty() else "", _portrait)
	_shown = minf(shown, _label.get_total_character_count())
	_label.visible_characters = int(_shown)
	if not was_typing:
		_finish_typing()
	if _choosing:
		_set_choice_index(selected)

func _touch_reserved_height() -> float:
	var tc := get_node_or_null("/root/TouchControls")
	if tc and tc.has_method("yields_to_dialogue") and tc.yields_to_dialogue():
		return 0.0
	if tc and tc.has_method("get_bottom_reserved_height"):
		return tc.get_bottom_reserved_height()
	return 0.0

## 手機版文字放大倍率（桌機 1.0）
func _ui_scale() -> float:
	var tc := get_node_or_null("/root/TouchControls")
	if tc and tc.has_method("ui_scale"):
		return tc.ui_scale()
	return 1.0

func _text_size() -> int:
	return int(round(16.0 * _ui_scale()))

func _choice_font_size() -> int:
	return int(round(15.0 * _ui_scale()))

func _choice_h() -> float:
	return CHOICE_H * _ui_scale()

## 顯示一段文字（可附圖）。按 Z 跳過打字／關閉。
func set_speaker(speaker_name: String) -> void:
	_speaker_name = speaker_name

func show_dialogue(text: String, image: Texture2D = null) -> void:
	_page_has_speaker = true
	text = Language.text(text)
	_pending_options.clear()
	_portrait = image
	_paginate(text)
	_display_page(_pages.pop_front() if not _pages.is_empty() else "", image)

## 顯示不屬於角色發言的短提示，例如取得物品。
func show_notice(text: String) -> void:
	_page_has_speaker = false
	text = Language.text(text)
	_pending_options.clear()
	_portrait = null
	_paginate(text)
	_display_page(_pages.pop_front() if not _pages.is_empty() else "", null)

func _display_page(text: String, image: Texture2D) -> void:
	_panel_pressed = false
	_clear_choices()
	_speaker.text = Language.text(_speaker_name if not _speaker_name.is_empty() else "旅途筆記")
	_speaker.visible = _page_has_speaker
	_full_text = text
	_label.text = text.strip_edges(false, true).lstrip("\n")
	_layout(image, _pending_options.size() if _pages.is_empty() else 0)
	_label.visible_characters = 0
	_shown = 0.0
	_typing = true
	_arrow.visible = false
	_panel.visible = true
	_panel.modulate.a = 0.0
	create_tween().tween_property(_panel, "modulate:a", 1.0, 0.12)
	is_active = true

## 可 await 的版本：await DialogueManager.say("...")
func say(text: String, image: Texture2D = null) -> void:
	show_dialogue(text, image)
	await dialogue_ended

## 問答：文字打完後出現選項，回傳被選的索引。await DialogueManager.choose("題目", ["A", "B"])
func choose(prompt: String, options: Array, image: Texture2D = null) -> int:
	_page_has_speaker = true
	_pending_options = options.map(func(option): return Language.text(str(option)))
	_portrait = image
	_paginate(Language.text(prompt))
	_display_page(_pages.pop_front() if not _pages.is_empty() else "", image)
	var idx: int = await choice_made
	return idx

func _build_choices(options: Array) -> void:
	_clear_choices()
	for i in range(options.size()):
		var b := Button.new()
		b.text = str(options[i])
		b.flat = false
		var normal := FieldTheme.panel(false, 4)
		normal.bg_color = Color("f0e7cf")
		normal.set_border_width_all(0)
		normal.shadow_size = 0
		b.add_theme_stylebox_override("normal", normal)
		var selected := normal.duplicate() as StyleBoxFlat
		selected.bg_color = Color("dbe9ce")
		selected.border_color = FieldTheme.TEAL
		selected.set_border_width_all(1)
		b.add_theme_stylebox_override("hover", selected)
		b.add_theme_stylebox_override("pressed", selected)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.clip_text = true
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, maxf(_choice_h(), _text_height("▶ " + str(options[i]), _metrics().choice_width - 16.0, _choice_font_size()) + 12.0))
		b.add_theme_font_size_override("font_size", _choice_font_size())
		b.mouse_entered.connect(func(): _set_choice_index(i))
		b.pressed.connect(func(): _confirm_choice(i))
		_choice_box.add_child(b)
		_choice_buttons.append(b)
	_choice_scroll.visible = true
	_choice_box.visible = true
	_choosing = true
	_arrow.visible = false
	_set_choice_index(0)

func _set_choice_index(i: int) -> void:
	if _choice_index != i:
		GameFeel.play_cue()
	_choice_index = clampi(i, 0, _choice_buttons.size() - 1)
	for j in range(_choice_buttons.size()):
		var b := _choice_buttons[j]
		var sel := j == _choice_index
		var style := b.get_theme_stylebox("normal").duplicate() as StyleBoxFlat
		style.bg_color = Color("dbe9ce") if sel else Color("f0e7cf")
		b.add_theme_stylebox_override("normal", style)
		b.text = ("▶ " if sel else "   ") + b.text.trim_prefix("▶ ").trim_prefix("   ")
		b.add_theme_color_override("font_color", FieldTheme.INK if sel else FieldTheme.MUTED)
		b.add_theme_color_override("font_hover_color", FieldTheme.INK)
		b.add_theme_color_override("font_pressed_color", FieldTheme.INK)
		b.add_theme_color_override("font_focus_color", FieldTheme.INK)
	if not _choice_buttons.is_empty():
		_ensure_choice_visible.call_deferred(_choice_buttons[_choice_index])

func _ensure_choice_visible(button) -> void:
	# 選項剛建好時還沒排版，等一格再捲，不然會停在最底下
	await get_tree().process_frame
	# A fast tap may have confirmed and removed these buttons before layout settles.
	if is_instance_valid(button) and _choice_scroll.is_ancestor_of(button):
		_choice_scroll.ensure_control_visible(button)

func _clear_choices() -> void:
	for b in _choice_buttons:
		# Keep the clicked Control in the tree until GUI event dispatch finishes.
		# Removing it inside its pressed signal makes the viewport process a detached node.
		b.hide()
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.queue_free()
	_choice_buttons.clear()
	_choice_box.visible = false
	_choice_scroll.visible = false
	_choosing = false

func _confirm_choice(i: int) -> void:
	if not _choosing:
		return
	_panel_pressed = false
	GameFeel.play_cue("open")
	var idx := clampi(i, 0, _choice_buttons.size() - 1)
	_pending_options.clear()
	_clear_choices()
	_panel.visible = false
	is_active = false
	choice_made.emit(idx)

func _close() -> void:
	_panel_pressed = false
	if not _pages.is_empty():
		GameFeel.play_cue()
		_display_page(_pages.pop_front(), _portrait)
		return
	_panel.visible = false
	is_active = false
	_closed_at = Time.get_ticks_msec()
	dialogue_ended.emit()

## Godot routes mouse clicks and emulated touch clicks through the panel GUI.
## Handle only this stream so one finger tap cannot also skip the next page.
func _on_panel_input(event: InputEvent) -> void:
	if not is_active:
		_panel_pressed = false
		return
	if event is InputEventMouseMotion and _panel_pressed:
		if event.position.distance_to(_panel_press_position) >= 20.0:
			_panel_pressed = false
		return
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT:
		return
	_panel.accept_event()
	if event.pressed:
		_panel_pressed = true
		_panel_press_position = event.position
		return
	var tapped := _panel_pressed and Rect2(Vector2.ZERO, _panel.size).has_point(event.position)
	_panel_pressed = false
	if not tapped:
		return
	AdventureGuide.dialogue_tapped()
	if _typing:
		_finish_typing()
	elif not _choosing:
		# Tapping the question itself must never select an answer.
		_close()

func _process(delta: float) -> void:
	if is_active and (_layout_size != get_viewport().get_visible_rect().size or not is_equal_approx(_layout_scale, _ui_scale())):
		_reflow()
	if not _typing:
		return
	_shown += delta * CHARS_PER_SEC
	var total := _label.get_total_character_count()
	if _shown >= total:
		_finish_typing()
	else:
		_label.visible_characters = int(_shown)

func _finish_typing() -> void:
	_label.visible_characters = -1
	_typing = false
	_arrow.visible = not _choosing
	if not _pending_options.is_empty() and _pages.is_empty():
		_build_choices(_pending_options)
	typing_finished.emit()

func _input(event: InputEvent) -> void:
	if not is_active:
		# 剛關掉的那一瞬間還在連按：吃掉，不然會立刻重開同一段對話
		if event.is_action_pressed("interact") and Time.get_ticks_msec() - _closed_at < REOPEN_GUARD_MS:
			get_viewport().set_input_as_handled()
		return
	if _choosing and not _typing:
		if event.is_action_pressed("ui_up"):
			_set_choice_index(_choice_index - 1)
			get_viewport().set_input_as_handled()
			return
		if event.is_action_pressed("ui_down"):
			_set_choice_index(_choice_index + 1)
			get_viewport().set_input_as_handled()
			return
	if event.is_echo():
		return
	if not event.is_action_pressed("interact"):
		return
	get_viewport().set_input_as_handled()
	AdventureGuide.dialogue_tapped()
	if _typing:
		_finish_typing()
		return
	if _choosing:
		_confirm_choice(_choice_index)
		return
	_close()
