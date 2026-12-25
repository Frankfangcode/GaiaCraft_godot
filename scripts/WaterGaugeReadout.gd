extends PanelContainer
## Live simulation readout; values always come from the same quest state as water tint.
const FieldTheme = preload("res://scripts/FieldTheme.gd")
var _value: Label
var _status: Label
var _bar: ProgressBar
var _tween: Tween

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_CENTER_TOP)
	offset_left = -120
	offset_right = 120
	offset_top = 82
	custom_minimum_size = Vector2(240, 0)
	add_theme_stylebox_override("panel", FieldTheme.panel(false, 12))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	add_child(box)
	var title := Label.new()
	title.text = "翡翠水庫  /  水位觀測"
	title.add_theme_font_size_override("font_size", 12)
	title.add_theme_color_override("font_color", FieldTheme.MUTED)
	box.add_child(title)
	_value = Label.new()
	_value.add_theme_font_size_override("font_size", 30)
	_value.add_theme_color_override("font_color", FieldTheme.INK)
	box.add_child(_value)
	_bar = ProgressBar.new()
	_bar.custom_minimum_size.y = 10
	_bar.show_percentage = false
	var track := FieldTheme.panel(false, 0)
	track.bg_color = Color("e1dac0")
	track.shadow_size = 0
	track.set_border_width_all(0)
	_bar.add_theme_stylebox_override("background", track)
	var fill := track.duplicate() as StyleBoxFlat
	fill.bg_color = FieldTheme.TEAL
	_bar.add_theme_stylebox_override("fill", fill)
	box.add_child(_bar)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_font_size_override("font_size", 11)
	_status.add_theme_color_override("font_color", FieldTheme.MUTED)
	box.add_child(_status)
	Language.changed.connect(refresh)
	QuestManager.changed.connect(refresh)
	refresh()

func refresh() -> void:
	var values := {"high": 95, "mid": 62, "low": 35}
	var names := {"high": "豐水期", "mid": "枯水期", "low": "乾旱期"}
	var percent: int = values.get(QuestManager.water_level, 62)
	_value.text = "%d%%" % percent
	_status.text = Language.text("%s · 遊戲模擬，非即時資料" % names.get(QuestManager.water_level, "枯水期"))
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(_bar, "value", float(percent), 0.65).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
