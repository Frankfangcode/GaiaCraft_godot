extends Control
## 開場標題：地圖緩慢推移 + 標題淡入，按任意鍵／點擊開始。

const FieldTheme = preload("res://scripts/FieldTheme.gd")
const UIKit = preload("res://scripts/ai/UIKit.gd")
const START_SCENE := "res://scenes/main/TownMapScene.tscn"
const START_POS := Vector2(384, 704)

var _started := false
var _menu: VBoxContainer
var _confirm: ConfirmationDialog
@onready var _bg: TextureRect = $Background
@onready var _title: Control = $TitleBlock
@onready var _hint: Label = $Hint

func _ready() -> void:
	Language.changed.connect(_localize_layout)
	_localize_layout()
	_hint.add_theme_stylebox_override("normal", FieldTheme.panel(false, 10))
	_hint.add_theme_color_override("font_color", FieldTheme.INK)
	_hint.text = "Z  開始這段旅程"
	var bold := FontVariation.new()
	bold.base_font = $TitleBlock/Title.get_theme_font("font")
	bold.variation_embolden = 0.9
	$TitleBlock/Title.add_theme_font_override("font", bold)
	var emblem := TextureRect.new()
	emblem.texture = preload("res://assets/characters/coco/portrait.png")
	emblem.custom_minimum_size = Vector2(64, 58)
	emblem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	emblem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	emblem.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_title.add_child(emblem)
	_title.move_child(emblem, 0)
	if Atmosphere.quality > 0:
		var world := SubViewportContainer.new()
		world.name = "World"
		world.set_script(preload("res://scripts/ui/TitleWorld.gd"))
		add_child(world)
		move_child(world, _bg.get_index() + 1)
	# Passive title art must let taps reach _unhandled_input. The language
	# menu is a separate overlay and consumes its own GUI events first.
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for control in find_children("*", "Control", true, false):
		control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_start_menu()

	_bg.pivot_offset = _bg.size * 0.5
	_bg.scale = Vector2(1.08, 1.08)
	var pan := create_tween().set_loops()
	pan.tween_property(_bg, "scale", Vector2(1.16, 1.16), 14.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	pan.tween_property(_bg, "scale", Vector2(1.08, 1.08), 14.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_title.modulate.a = 0.0
	create_tween().tween_property(_title, "modulate:a", 1.0, 1.4).set_delay(0.4)
	var blink := create_tween().set_loops()
	blink.tween_property(_hint, "modulate:a", 0.72, 0.7).set_trans(Tween.TRANS_SINE)
	blink.tween_property(_hint, "modulate:a", 1.0, 0.7).set_trans(Tween.TRANS_SINE)

func _unhandled_input(event: InputEvent) -> void:
	if _started or _confirm.visible:
		return
	if SaveGame.has_save():
		if event.is_action_pressed("interact") and not event.is_echo():
			_continue_game()
		return
	var go := false
	if event is InputEventKey and event.pressed and not event.echo:
		go = true
	elif event is InputEventMouseButton and event.pressed:
		go = true
	elif event is InputEventScreenTouch and event.pressed:
		go = true
	elif event.is_action_pressed("interact"):
		go = true
	if go:
		get_viewport().set_input_as_handled()
		_new_game()

func _build_start_menu() -> void:
	_hint.hide()
	_menu = VBoxContainer.new()
	_menu.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_menu.offset_left = -145
	_menu.offset_right = 145
	_menu.offset_top = -150
	_menu.offset_bottom = -20
	_menu.add_theme_constant_override("separation", 8)
	add_child(_menu)
	if SaveGame.has_save():
		var resume := UIKit.button("繼續冒險", true, 16)
		resume.custom_minimum_size.y = 46
		resume.pressed.connect(_continue_game)
		_menu.add_child(resume)
	var fresh := UIKit.button("開始新旅程", not SaveGame.has_save(), 16)
	fresh.custom_minimum_size.y = 42
	fresh.pressed.connect(_ask_new_game)
	_menu.add_child(fresh)
	var notice := Label.new()
	notice.text = SaveGame.status if not SaveGame.status.is_empty() else "進度會自動儲存在這台裝置"
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	notice.add_theme_font_size_override("font_size", 13)
	notice.add_theme_color_override("font_color", Color("fff6dc"))
	notice.add_theme_color_override("font_outline_color", Color(0.05, 0.12, 0.11, 0.9))
	notice.add_theme_constant_override("outline_size", 4)
	_menu.add_child(notice)
	_confirm = ConfirmationDialog.new()
	_confirm.dialog_text = "開始新旅程會取代目前的冒險進度。要重新開始嗎？"
	_confirm.confirmed.connect(_new_game)
	add_child(_confirm)
	_confirm.get_ok_button().text = "重新開始"
	_confirm.get_cancel_button().text = "保留存檔"
	_confirm.dialog_autowrap = true
	_confirm.title = "開始新旅程"
	var paper := FieldTheme.panel(false, 16)
	paper.shadow_size = 0
	paper.set_corner_radius_all(0)
	_confirm.add_theme_stylebox_override("panel", paper)
	_confirm.add_theme_color_override("title_color", FieldTheme.PAPER)
	var border := FieldTheme.panel(true, 0)
	border.expand_margin_top = 34
	border.shadow_size = 0
	_confirm.add_theme_stylebox_override("embedded_border", border)
	_confirm.add_theme_stylebox_override("embedded_unfocused_border", border)
	_confirm.get_label().add_theme_color_override("font_color", FieldTheme.INK)
	for button: Button in [_confirm.get_ok_button(), _confirm.get_cancel_button()]:
		var skin := UIKit.button("", button == _confirm.get_ok_button(), 14)
		for state in ["normal", "hover", "pressed", "focus"]:
			button.add_theme_stylebox_override(state, skin.get_theme_stylebox(state))
		for tint in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			button.add_theme_color_override(tint, skin.get_theme_color(tint))
		skin.free()

func _ask_new_game() -> void:
	if _started:
		return
	if SaveGame.has_save():
		_confirm.popup_centered(Vector2i(mini(440, int(size.x) - 30), 190))
	else:
		_new_game()

func _new_game() -> void:
	if _started:
		return
	_started = true
	SaveGame.start_new()

func _continue_game() -> void:
	if _started:
		return
	_started = true
	SaveGame.resume_game()

func _localize_layout() -> void:
	$TitleBlock/Title.add_theme_font_size_override("font_size", 42 if Language.locale == "en" else 52)
	for node in [$TitleBlock/Title, $TitleBlock/Subtitle, $TitleBlock/Tagline]:
		node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
