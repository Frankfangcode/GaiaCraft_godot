extends Node
const FieldTheme = preload("res://scripts/FieldTheme.gd")
var _layer: CanvasLayer
var _button: Button
var _shade: ColorRect
var _center: CenterContainer
var _was_paused := false
var is_open := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_layer = CanvasLayer.new()
	_layer.layer = 30
	add_child(_layer)
	_button = Button.new()
	_button.text = "EN / 繁中"
	_button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_button.add_theme_stylebox_override("normal", FieldTheme.panel(true, 8))
	_button.add_theme_color_override("font_color", FieldTheme.PAPER)
	_button.add_theme_font_size_override("font_size", 14)
	_button.pressed.connect(open)
	_layer.add_child(_button)
	_shade = ColorRect.new()
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade.color = Color(0.03, 0.12, 0.10, 0.7)
	_shade.visible = false
	_layer.add_child(_shade)
	_center = CenterContainer.new()
	_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_center.visible = false
	_layer.add_child(_center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(300, 0)
	panel.add_theme_stylebox_override("panel", FieldTheme.panel())
	_center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	var title := Label.new()
	title.text = "Language / 語言"
	title.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", FieldTheme.INK)
	box.add_child(title)
	for entry in [["繁體中文", "zh_Hant"], ["English", "en"]]:
		var choice := Button.new()
		choice.text = entry[0]
		choice.name = entry[1]
		choice.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		choice.custom_minimum_size.y = 52
		choice.add_theme_stylebox_override("normal", FieldTheme.panel(false, 10))
		choice.add_theme_color_override("font_color", FieldTheme.INK)
		choice.pressed.connect(func(): select(entry[1]))
		box.add_child(choice)
	var close_button := Button.new()
	close_button.text = "Close / 關閉"
	close_button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	close_button.custom_minimum_size.y = 40
	close_button.pressed.connect(close)
	box.add_child(close_button)

func _process(_delta: float) -> void:
	var scene := get_tree().current_scene
	var playing := scene != null and scene.get_node_or_null("Player") != null
	_button.position = Vector2(get_viewport().get_visible_rect().size.x - 112, 176 if playing and TouchControls.enabled else 12)
	_button.size = Vector2(98, 36)
	_button.visible = not is_open and not FieldBook.is_open and not Finale.playing and not DialogueManager.is_active and not SceneChanger.is_transitioning

func open() -> void:
	if is_open or DialogueManager.is_active or SceneChanger.is_transitioning:
		return
	is_open = true
	_was_paused = get_tree().paused
	TouchControls.set_cinematic_mode(true)
	get_tree().paused = true
	_shade.visible = true
	_center.visible = true

func select(locale: String) -> void:
	Language.set_language(locale)
	close()

func close() -> void:
	if not is_open:
		return
	is_open = false
	_shade.visible = false
	_center.visible = false
	TouchControls.set_cinematic_mode(false)
	get_tree().paused = _was_paused

func _unhandled_input(event: InputEvent) -> void:
	if is_open and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
