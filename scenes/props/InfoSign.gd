extends "res://scenes/eco/EcoInteractable.gd"
@export var sign_texture: Texture2D
@export var sign_title: String = "招牌"
@export_multiline var sign_description: String = ""

func _setup() -> void:
	if sign_texture:
		$Sprite2D.texture = sign_texture
	interaction_name = sign_title
	interaction_verb = "閱讀 · "

func interact() -> void:
	await DialogueManager.say(sign_description)
