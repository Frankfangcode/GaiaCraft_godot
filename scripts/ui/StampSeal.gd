extends Control
## 一枚印章：雙圈、兩個字。沒蓋到的章只畫虛線圈。

@export var color := Color("397f73")
@export var label := ""
@export var earned := true
@export var tilt := -0.14

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.5 - 2.0
	if not earned:
		var ghost := Color(0.45, 0.42, 0.36, 0.45)
		for i in range(16):
			var a0 := TAU * i / 16.0
			draw_arc(c, r, a0, a0 + TAU / 32.0, 4, ghost, 1.5, true)
		return
	draw_set_transform(c, tilt, Vector2.ONE)
	var ink := color
	ink.a = 0.92
	draw_arc(Vector2.ZERO, r, 0, TAU, 40, ink, 2.0, true)
	draw_arc(Vector2.ZERO, r - 3.5, 0, TAU, 40, ink, 1.0, true)
	var font := get_theme_default_font()
	var fs := int(r * 0.78)
	var text := label
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, fs).x
	draw_string(font, Vector2(-w * 0.5, fs * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
