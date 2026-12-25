class_name UIKit
## 參賽版新介面共用的樣式（沿用 FieldTheme 的紙張／深綠／金色）。

const FieldTheme = preload("res://scripts/FieldTheme.gd")
const PAPER_DARK := Color("efe2c2")
const TEAL_DARK := Color("244d46")
const RED_INK := Color("b8352a")

static func scale() -> float:
	var tc = Engine.get_main_loop().root.get_node_or_null("/root/TouchControls")
	if tc and tc.has_method("ui_scale"):
		return tc.ui_scale()
	return 1.0

static func fs(size: float) -> int:
	return int(round(size * scale()))

static func label(text: String, size: float = 15.0, color: Color = FieldTheme.INK, wrap: bool = true) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", fs(size))
	l.add_theme_color_override("font_color", color)
	l.add_theme_constant_override("line_spacing", 3)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

static func button(text: String, primary: bool = false, size: float = 15.0) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", fs(size))
	var normal := FieldTheme.panel(primary, 8)
	normal.shadow_size = 0
	normal.set_corner_radius_all(10)
	if not primary:
		normal.bg_color = Color("f0e7cf")
		normal.border_color = Color("d8c69d")
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color("2f665d") if primary else Color("dbe9ce")
	hover.border_color = FieldTheme.GOLD if primary else FieldTheme.TEAL
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = normal.bg_color.darkened(0.08)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.add_theme_stylebox_override("disabled", disabled)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var fg := FieldTheme.PAPER if primary else FieldTheme.INK
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(key, fg)
	b.add_theme_color_override("font_disabled_color", fg.darkened(0.3) if primary else FieldTheme.MUTED)
	b.custom_minimum_size.y = 34.0 * scale()
	return b

static func chip(text: String) -> Button:
	var b := button(text, false, 13.0)
	var s := b.get_theme_stylebox("normal").duplicate() as StyleBoxFlat
	s.set_corner_radius_all(16)
	s.bg_color = Color("fbf3de")
	s.border_color = FieldTheme.GOLD
	s.set_content_margin_all(6)
	s.content_margin_left = 12
	s.content_margin_right = 12
	b.add_theme_stylebox_override("normal", s)
	b.custom_minimum_size.y = 30.0 * scale()
	return b

static func paper(margin: int = 16) -> StyleBoxFlat:
	var s := FieldTheme.panel(false, margin)
	s.shadow_size = 12
	s.shadow_color = Color(0.03, 0.1, 0.08, 0.35)
	return s

static func bubble(grandpa: bool) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = PAPER_DARK if grandpa else FieldTheme.TEAL
	s.border_color = Color("d8c69d") if grandpa else Color("2a5f56")
	s.set_border_width_all(2)
	s.set_corner_radius_all(14)
	if grandpa:
		s.corner_radius_top_left = 4
	else:
		s.corner_radius_top_right = 4
	s.set_content_margin_all(10)
	s.content_margin_left = 13
	s.content_margin_right = 13
	return s

static func backdrop() -> ColorRect:
	var c := ColorRect.new()
	c.color = Color(0.05, 0.12, 0.1, 0.62)
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	return c

static func tex(path: String, size: float, filter_nearest: bool = false) -> TextureRect:
	var t := TextureRect.new()
	t.texture = load(path)
	t.custom_minimum_size = Vector2(size, size) * scale()
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if filter_nearest else CanvasItem.TEXTURE_FILTER_LINEAR
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t

## 讓面板在任何尺寸（640×480 桌機到直式手機）都置中並留邊
static func fit_center(panel: Control, viewport: Vector2, max_size: Vector2) -> void:
	var w := minf(max_size.x * scale(), viewport.x - 20.0)
	var h := minf(max_size.y * scale(), viewport.y - 20.0)
	panel.size = Vector2(w, h)
	panel.position = (viewport - panel.size) * 0.5
