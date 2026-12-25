extends StaticBody2D
## Fade tall foreground art only while it obscures the player's upper body.
## Collision remains on the independently editable Footprint node.
@export_range(0.1, 1.0) var obscured_opacity := 0.35
@onready var artwork: Sprite2D = $Artwork

func _process(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player == null:
		return
	var behind := player.global_position.y < global_position.y - 8.0
	var overlaps := artwork.get_rect().has_point(artwork.to_local(player.global_position + Vector2(0, -16)))
	var target := obscured_opacity if behind and overlaps else 1.0
	artwork.modulate.a = move_toward(artwork.modulate.a, target, delta * 5.0)
