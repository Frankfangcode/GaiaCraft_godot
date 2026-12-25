extends Node
## 左上角的任務提示：「巡守任務 n/6：標題」＋目前目標。任務更新時閃一下。

const FieldTheme = preload("res://scripts/FieldTheme.gd")
var _progress: ProgressBar
var _layer: CanvasLayer
var _panel: PanelContainer
var _title: Label
var _obj: Label
var _style: StyleBoxFlat
var _layout_scale := 0.0
var _layout_viewport := Vector2.ZERO
var _layout_language_rect := Rect2()
var _lead: Button
var _skip: Button
var _saved: Label
var _actions: HBoxContainer
var _toggle: Button
var _expanded := true

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_layer = CanvasLayer.new()
	_layer.layer = 9
	add_child(_layer)
	# 手機版：字放大 1.4 倍，並改放左上角（右上角是背包／造型鈕）
	var tc := get_node_or_null("/root/TouchControls")
	var s: float = tc.ui_scale() if tc and tc.has_method("ui_scale") else 1.0
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style = FieldTheme.panel(false, 12)
	_panel.add_theme_stylebox_override("panel", _style)
	_layer.add_child(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 5)
	_panel.add_child(box)
	_title = Label.new()
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title.add_theme_font_size_override("font_size", int(round(13 * s)))
	_title.add_theme_color_override("font_color", FieldTheme.INK)
	box.add_child(_title)
	_obj = Label.new()
	_obj.add_theme_font_size_override("font_size", int(round(12 * s)))
	_obj.add_theme_color_override("font_color", FieldTheme.MUTED)
	_obj.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_obj.custom_minimum_size = Vector2.ZERO
	box.add_child(_obj)
	_progress = ProgressBar.new()
	_progress.custom_minimum_size.y = 4
	_progress.show_percentage = false
	_progress.max_value = QuestManager.TOTAL_QUESTS
	var track := StyleBoxFlat.new()
	track.bg_color = Color("e4dcc3")
	track.set_corner_radius_all(2)
	_progress.add_theme_stylebox_override("background", track)
	var fill := track.duplicate() as StyleBoxFlat
	fill.bg_color = FieldTheme.TEAL
	_progress.add_theme_stylebox_override("fill", fill)
	box.add_child(_progress)
	_actions = HBoxContainer.new()
	_actions.add_theme_constant_override("separation", 6)
	box.add_child(_actions)
	_lead = Button.new()
	_lead.text = "帶我過去"
	_lead.custom_minimum_size.y = 40
	_lead.pressed.connect(func(): AdventureGuide.lead())
	_actions.add_child(_lead)
	_skip = Button.new()
	_skip.text = "略過操作教學"
	_skip.custom_minimum_size.y = 36
	_skip.pressed.connect(func(): AdventureGuide.skip())
	_actions.add_child(_skip)
	_toggle = Button.new()
	_toggle.custom_minimum_size = Vector2(44, 36)
	_toggle.pressed.connect(_toggle_instructions)
	_actions.add_child(_toggle)
	for button in [_lead, _skip, _toggle]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size", 14)
		var normal := FieldTheme.panel(true, 6)
		var hover := normal.duplicate() as StyleBoxFlat
		hover.bg_color = FieldTheme.TEAL
		var pressed := normal.duplicate() as StyleBoxFlat
		pressed.bg_color = Color("1d4039")
		button.add_theme_stylebox_override("normal", normal)
		button.add_theme_stylebox_override("hover", hover)
		button.add_theme_stylebox_override("pressed", pressed)
		button.add_theme_color_override("font_color", FieldTheme.PAPER)
		button.add_theme_color_override("font_hover_color", FieldTheme.PAPER)
		button.add_theme_color_override("font_pressed_color", FieldTheme.PAPER)
	_toggle.add_theme_font_size_override("font_size", 12)
	_toggle.size_flags_horizontal = Control.SIZE_SHRINK_END
	_saved = Label.new()
	_saved.add_theme_font_size_override("font_size", 12)
	_saved.add_theme_color_override("font_color", FieldTheme.MUTED)
	_saved.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_saved)
	_panel.visible = false
	Language.changed.connect(_refresh)
	QuestManager.changed.connect(_refresh)
	_refresh()

func _refresh() -> void:
	_toggle.text = Language.text("隱藏" if _expanded else "顯示指示")
	_toggle.tooltip_text = Language.text("隱藏指示" if _expanded else "顯示指示")
	_toggle.size_flags_horizontal = Control.SIZE_SHRINK_END if _expanded else Control.SIZE_EXPAND_FILL
	var guide := get_node_or_null("/root/AdventureGuide")
	var guided: bool = guide != null and not guide.info.is_empty()
	_title.visible = _expanded
	_obj.visible = _expanded
	_lead.visible = _expanded and guided and (not guide.info.target.is_empty() or guide.tutorial_step() == 0)
	_skip.visible = _expanded and guided and guide.tutorial_step() < 3
	_saved.visible = _expanded and guided
	_progress.visible = _expanded and QuestManager.quest_no > 0
	_layout()
	if guided:
		_title.text = Language.text(guide.info.title)
		_obj.text = Language.text(guide.info.objective)
		_progress.value = maxi(0, QuestManager.quest_no - 1)
		return
	if QuestManager.quest_no <= 0:
		_panel.visible = false
		return
	var was := _panel.visible and _obj.text == QuestManager.objective
	_panel.visible = true
	_title.text = Language.text("巡守日誌  %02d / %02d · %s" % [QuestManager.quest_no, QuestManager.TOTAL_QUESTS, QuestManager.quest_title])
	_obj.text = Language.text(QuestManager.objective)
	_progress.value = QuestManager.TOTAL_QUESTS if QuestManager.stage >= 7 else maxi(0, QuestManager.quest_no - 1)
	if not was:
		var t := create_tween()
		t.tween_property(_style, "border_color", FieldTheme.TEAL, 0.15)
		t.tween_property(_style, "border_color", FieldTheme.GOLD, 0.6)

func _process(_delta: float) -> void:
	var language_rect := LanguageMenu._button.get_global_rect() if is_instance_valid(LanguageMenu._button) else Rect2()
	if _layout_scale != TouchControls.ui_scale() or _layout_viewport != get_viewport().get_visible_rect().size or (not _expanded and _layout_language_rect != language_rect):
		_layout()
	# Containers grow immediately but do not shrink after wrapped text reflows.
	# Use the settled content minimum after width/language changes.
	_panel.size.y = _panel.get_combined_minimum_size().y
	var scene := get_tree().current_scene
	var guided := SaveGame.session_active and not AdventureGuide.info.is_empty()
	_saved.text = Language.text(SaveGame.status)
	_panel.visible = (QuestManager.quest_no > 0 or guided) and scene != null and scene.get_node_or_null("Player") != null and not DialogueManager.is_active and not get_tree().paused and not InventoryUI.is_open and not CharacterCreatorUI._visible and not SceneChanger.is_transitioning

func _layout() -> void:
	_layout_scale = TouchControls.ui_scale()
	_layout_viewport = get_viewport().get_visible_rect().size
	_layout_language_rect = LanguageMenu._button.get_global_rect() if is_instance_valid(LanguageMenu._button) else Rect2(Vector2(_layout_viewport.x - 112.0, 12.0), Vector2(98, 36))
	var mobile := TouchControls.enabled
	var width := minf(350.0 if mobile else 300.0, _layout_viewport.x - 150.0) if _expanded else minf(150.0, _layout_viewport.x - 20.0)
	var dock_left := mobile and _expanded
	if not _expanded:
		_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		_panel.grow_horizontal = Control.GROW_DIRECTION_END
		_panel.offset_left = _layout_language_rect.end.x - width
		_panel.offset_right = _layout_language_rect.end.x
		_panel.offset_top = _layout_language_rect.end.y + 8.0
	else:
		_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT if dock_left else Control.PRESET_TOP_RIGHT)
		_panel.grow_horizontal = Control.GROW_DIRECTION_END if dock_left else Control.GROW_DIRECTION_BEGIN
		_panel.offset_left = 10.0 if dock_left else -10.0 - width
		_panel.offset_right = 10.0 + width if dock_left else -10.0
		_panel.offset_top = 64.0
	_panel.custom_minimum_size = Vector2(width, 0)
	var text_scale := _layout_scale if _layout_viewport.y >= 600 else 1.0
	_title.add_theme_font_size_override("font_size", int(round(13 * text_scale)))
	_obj.add_theme_font_size_override("font_size", int(round(12 * text_scale)))
	_panel.reset_size()

func _toggle_instructions() -> void:
	_expanded = not _expanded
	_refresh()

func is_collapsed() -> bool:
	return not _expanded
