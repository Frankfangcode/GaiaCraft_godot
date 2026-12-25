extends Node2D
## 圖塊大地圖的道具層：樹、屋頂這類高的圖，玩家走到後面時變半透明。
## 只處理有 metadata/fade 的 Sprite2D；資訊道具（MapPropInfo）自己會淡出。

@export_range(0.1, 1.0) var faded_alpha := 0.45
@export var check_radius := 360.0

var _items: Array[Sprite2D] = []
var _player: Node2D


func _ready() -> void:
	for child in get_children():
		if child is Sprite2D and child.has_meta("fade"):
			_items.append(child)


func _process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node2D
		if _player == null:
			return
	var p := _player.global_position
	var probe := p + Vector2(0, -20)
	var step := delta * 5.0
	for s in _items:
		var target := 1.0
		var sp := s.global_position
		if p.y < sp.y - 8.0 and absf(sp.x - p.x) < check_radius and sp.y - p.y < check_radius:
			if s.get_rect().has_point(s.to_local(probe)):
				target = faded_alpha
		var a := s.modulate.a
		if a != target:
			s.modulate.a = move_toward(a, target, step)
