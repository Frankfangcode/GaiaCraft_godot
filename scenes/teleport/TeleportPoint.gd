extends Area2D

@export_file("*.tscn") var target_scene_path: String = ""
@export var spawn_location: Vector2 = Vector2.ZERO

var _visual: Label

func _ready() -> void:
	body_entered.connect(_on_body_entered)
	_visual = Label.new()
	_visual.text = "↑  返回岸上"
	_visual.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_visual.add_theme_font_size_override("font_size", 13)
	var theme = preload("res://scripts/FieldTheme.gd")
	_visual.add_theme_stylebox_override("normal", theme.panel(true, 8))
	_visual.add_theme_color_override("font_color", theme.PAPER)
	_visual.position = Vector2(-54, -40)
	add_child(_visual)
	var tween := create_tween().set_loops()
	tween.tween_property(_visual, "position:y", -45.0, 1.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(_visual, "position:y", -40.0, 1.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func _on_body_entered(body: Node2D) -> void:
	if body is CharacterBody2D and target_scene_path != "":
		SceneChanger.change_scene(target_scene_path, spawn_location)

func _process(_delta: float) -> void:
	_visual.visible = not SceneChanger.is_transitioning
