extends Area2D
const Focus = preload("res://scripts/InteractionFocus.gd")

@export var item_name: String = ""

var _can_pickup := false
var _prompt: Label

func _ready() -> void:
	if InventoryManager.has_item(item_name):
		queue_free()
		return
	add_to_group("world_interactables")
	$Sprite2D.texture = InventoryManager.get_item_icon(item_name)
	# Share the bag illustration while preserving the original 32px world footprint.
	if $Sprite2D.texture:
		$Sprite2D.scale = Vector2.ONE * (32.0 / $Sprite2D.texture.get_width())
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	_create_prompt()

func _create_prompt() -> void:
	_prompt = Label.new()
	_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt.text = "Z  拾取"
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.position = Vector2(-10, -30)
	var theme = preload("res://scripts/FieldTheme.gd")
	_prompt.add_theme_font_size_override("font_size", 12)
	_prompt.add_theme_color_override("font_color", theme.INK)
	_prompt.add_theme_stylebox_override("normal", theme.panel(false, 6))
	_prompt.visible = false
	Atmosphere.lift_prompt(_prompt, self)
	_prompt.top_level = true
	_prompt.global_position = global_position + Vector2(-36, -58)

func _unhandled_input(event: InputEvent) -> void:
	if _can_pickup and event.is_action_pressed("interact") and not DialogueManager.is_active:
		get_viewport().set_input_as_handled()
		request_interaction(get_tree().get_first_node_in_group("player"))

func interaction_point(_from: Vector2) -> Vector2:
	return global_position

func interaction_reach() -> float:
	return 48.0

func request_interaction(player: CharacterBody2D) -> void:
	if is_queued_for_deletion() or DialogueManager.is_active or SceneChanger.is_transitioning or not Focus.reachable_from(player, self, player.global_position):
		return
	InventoryManager.add_item(item_name)
	var data := InventoryManager.get_item_data(item_name)
	var display_name: String = data.get("name", item_name)
	DialogueManager.show_notice("撿到了「%s」！" % display_name)
	queue_free()

func _on_body_entered(body: Node2D) -> void:
	if body is CharacterBody2D:
		_can_pickup = true
		if not DialogueManager.is_active:
			_prompt.visible = true

func _on_body_exited(body: Node2D) -> void:
	if body is CharacterBody2D:
		_can_pickup = false
		_prompt.visible = false
