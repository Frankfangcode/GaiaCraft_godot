extends Node2D

func _ready() -> void:
	var map: Sprite2D = $MapLayered/Base
	var camera: Camera2D = $Player/Camera2D
	var world_size := map.texture.get_size() * map.scale

	camera.limit_left = int(map.position.x)
	camera.limit_top = int(map.position.y)
	camera.limit_right = int(map.position.x + world_size.x)
	camera.limit_bottom = int(map.position.y + world_size.y)
	_fit_camera()
	get_viewport().size_changed.connect(_fit_camera)

## Tall phones must not reveal the empty canvas above/below this smaller map.
func _fit_camera() -> void:
	var map: Sprite2D = $MapLayered/Base
	var world_size := map.texture.get_size() * map.scale
	var viewport_size := get_viewport().get_visible_rect().size
	var fill := maxf(1.0, maxf(viewport_size.x / world_size.x, viewport_size.y / world_size.y))
	$Player/Camera2D.zoom = Vector2.ONE * fill
