extends Node2D
## 角色腳底的橢圓陰影。掛在有 Sprite2D 的節點底下即可，會自動量出腳底位置與寬度。
@export var alpha := 0.32
@export var width_ratio := 0.42   # 陰影寬 = 圖寬 × 此值
@export var height_ratio := 0.42  # 陰影高 = 陰影寬 × 此值
@export var foot_offset := Vector2.ZERO  # 圖框底部有留白時往上修

var _rx := 8.0
var _ry := 3.5
var _foot := Vector2.ZERO

func _ready() -> void:
	z_index = -1
	z_as_relative = true
	var sprite := get_parent().get_node_or_null("Sprite2D") as Sprite2D
	if sprite and sprite.texture:
		var size := sprite.texture.get_size()
		if sprite.hframes > 1 or sprite.vframes > 1:
			size = Vector2(size.x / sprite.hframes, size.y / sprite.vframes)
		size *= sprite.scale
		var top := sprite.position.y - (size.y * 0.5 if sprite.centered else 0.0) + sprite.offset.y * sprite.scale.y
		_foot = Vector2(sprite.position.x + (0.0 if sprite.centered else size.x * 0.5), top + size.y - 1.0) + foot_offset
		_rx = maxf(4.0, size.x * width_ratio)
		_ry = maxf(2.0, _rx * height_ratio)
	queue_redraw()

func _draw() -> void:
	draw_set_transform(_foot, 0.0, Vector2(1.0, _ry / _rx))
	draw_circle(Vector2.ZERO, _rx, Color(0, 0, 0, alpha))
