extends Node

const FieldTheme = preload("res://scripts/FieldTheme.gd")
var is_open := false

var _canvas_layer: CanvasLayer
var _panel: PanelContainer
var _grid: GridContainer
var _desc_label: Label
var _preview: TextureRect
var _selected_item := ""
var _scroll: ScrollContainer

const GRID_COLS := 4
const GRID_SLOTS := 16

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	Language.changed.connect(_refresh_description)
	get_viewport().size_changed.connect(_fit_panel)
	_fit_panel()

func _build_ui() -> void:
	_canvas_layer = CanvasLayer.new()
	_canvas_layer.layer = 15
	add_child(_canvas_layer)

	var control := CenterContainer.new()
	control.set_anchors_preset(Control.PRESET_FULL_RECT)
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas_layer.add_child(control)

	# --- Centered panel ---
	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(320, 0)

	var style := FieldTheme.panel()
	_panel.add_theme_stylebox_override("panel", style)
	control.add_child(_panel)

	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_panel.add_child(_scroll)
	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 8)
	_scroll.add_child(vbox)

	# --- Title ---
	var title := Label.new()
	title.text = "旅人背包"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", FieldTheme.INK)
	vbox.add_child(title)
	var close := Button.new()
	close.text = "收起背包  ·  I"
	close.add_theme_stylebox_override("normal", FieldTheme.panel(true, 6))
	close.add_theme_color_override("font_color", FieldTheme.PAPER)
	close.pressed.connect(_toggle)
	vbox.add_child(close)

	# --- Grid ---
	_grid = GridContainer.new()
	_grid.columns = GRID_COLS
	_grid.add_theme_constant_override("h_separation", 4)
	_grid.add_theme_constant_override("v_separation", 4)
	vbox.add_child(_grid)

	# --- Separator ---
	vbox.add_child(HSeparator.new())

	# --- Description ---
	var detail := HBoxContainer.new()
	detail.add_theme_constant_override("separation", 10)
	vbox.add_child(detail)
	_preview = TextureRect.new()
	_preview.custom_minimum_size = Vector2(72, 72)
	_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_preview.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview.hide()
	detail.add_child(_preview)
	_desc_label = Label.new()
	_desc_label.text = "選擇一個道具查看描述..."
	_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc_label.custom_minimum_size = Vector2(0, 52)
	_desc_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_desc_label.add_theme_font_size_override("font_size", 13)
	_desc_label.add_theme_color_override("font_color", FieldTheme.MUTED)
	detail.add_child(_desc_label)

	_panel.visible = false

func _input(event: InputEvent) -> void:
	# 打字、看信、看照片時，按 I 不要打開背包
	if GrandpaChat.is_open or PhotoJournal.is_open or EndingLetter.is_open:
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit:
		return
	if event.is_action_pressed("open_inventory"):
		_toggle()
		get_viewport().set_input_as_handled()

func _toggle() -> void:
	if SceneChanger.is_transitioning or (DialogueManager.is_active and not is_open):
		return
	GameFeel.play_cue("open")
	is_open = not is_open
	_panel.visible = is_open
	get_tree().paused = is_open
	if is_open:
		_refresh_grid()
		_selected_item = ""
		_refresh_description()

func _refresh_grid() -> void:
	for child in _grid.get_children():
		child.queue_free()
	# Wait one frame for queue_free to take effect
	await get_tree().process_frame
	for i in range(GRID_SLOTS):
		_grid.add_child(_create_slot(i))

func _create_slot(index: int) -> PanelContainer:
	var slot := PanelContainer.new()
	slot.custom_minimum_size = Vector2(56, 56)

	var normal_style := StyleBoxFlat.new()
	normal_style.bg_color = Color("efe6ce")
	normal_style.border_color = Color("d7c9a5")
	normal_style.set_border_width_all(1)
	normal_style.set_corner_radius_all(8)
	normal_style.set_content_margin_all(4)
	slot.add_theme_stylebox_override("panel", normal_style)

	var tex_rect := TextureRect.new()
	tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	tex_rect.custom_minimum_size = Vector2(48, 48)
	tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(tex_rect)

	# Fill slot if item exists at this index
	if index < InventoryManager.items.size():
		var item_name: String = InventoryManager.items[index]
		var data: Dictionary = InventoryManager.get_item_data(item_name)
		if data.size() > 0:
			tex_rect.texture = InventoryManager.get_item_icon(item_name)

			# Hover highlight
			var hover_style := normal_style.duplicate()
			hover_style.border_color = FieldTheme.TEAL
			hover_style.set_border_width_all(2)

			slot.mouse_entered.connect(func():
				slot.add_theme_stylebox_override("panel", hover_style)
			)
			slot.mouse_exited.connect(func():
				slot.add_theme_stylebox_override("panel", normal_style)
			)

			# Click to show description
			slot.gui_input.connect(func(event: InputEvent):
				if event is InputEventMouseButton and event.pressed:
					_selected_item = item_name
					_refresh_description()
			)

	return slot

func _refresh_description() -> void:
	_preview.texture = InventoryManager.get_item_icon(_selected_item)
	_preview.visible = _preview.texture != null
	if _selected_item.is_empty():
		_desc_label.text = "選擇一個道具查看描述..."
		return
	var data := InventoryManager.get_item_data(_selected_item)
	_desc_label.text = Language.text(data["name"]) + ": " + Language.text(data["description"])

func _fit_panel() -> void:
	_scroll.custom_minimum_size = Vector2(292, minf(430.0, get_viewport().get_visible_rect().size.y - 60.0))
	_panel.reset_size()
