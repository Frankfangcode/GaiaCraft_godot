extends Node2D

func _ready() -> void:
	var map: Sprite2D = $MapLayered/Base
	var camera: Camera2D = $Player/Camera2D
	# 用世界尺寸（texture 像素 × sprite scale）設定相機邊界
	var world_size := map.texture.get_size() * map.scale

	camera.limit_left = int(map.position.x)
	camera.limit_top = int(map.position.y)
	camera.limit_right = int(map.position.x + world_size.x)
	camera.limit_bottom = int(map.position.y + world_size.y)
