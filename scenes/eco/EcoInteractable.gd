extends StaticBody2D
## One focused target, world-space reach and an input consumed exactly once.
const Focus = preload("res://scripts/InteractionFocus.gd")
const FieldTheme = preload("res://scripts/FieldTheme.gd")
@export var interaction_name := ""
@export var interaction_verb := "查看"
@export var interaction_radius := 82.0
var can_interact := false
var _prompt: Label
var _busy := false
var _player: CharacterBody2D

func _ready() -> void:
	add_to_group("eco_interactables")
	add_to_group("world_interactables")
	_prompt = Label.new()
	_prompt.top_level = true
	_prompt.z_index = 100
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.add_theme_font_size_override("font_size", 13)
	_prompt.add_theme_color_override("font_color", FieldTheme.INK)
	_prompt.add_theme_stylebox_override("normal", FieldTheme.panel(false, 6))
	_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt.visible = false
	Atmosphere.lift_prompt(_prompt, self)
	_setup()

func _setup() -> void:
	pass

func _process(_delta: float) -> void:
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as CharacterBody2D
	can_interact = is_instance_valid(_player) and _focused_target() == self
	_prompt.visible = can_interact and not _busy and not DialogueManager.is_active and not SceneChanger.is_transitioning
	if not _prompt.visible:
		return
	var key := "輕觸" if TouchControls.enabled else "Z"
	_prompt.text = "%s  %s %s" % [Language.text(key), Language.text(interaction_verb).strip_edges(), Language.text(interaction_name)]
	_prompt.reset_size()
	var s := get_node_or_null("Sprite2D") as Sprite2D
	var top := global_position.y - 38.0
	if s and s.texture:
		top = s.global_position.y - s.texture.get_height() / float(s.vframes) * absf(s.global_scale.y) * 0.5 - 30.0
	_prompt.global_position = Vector2(global_position.x - _prompt.size.x * 0.5, top)

func interaction_point(_from: Vector2) -> Vector2:
	return global_position

func interaction_reach() -> float:
	return interaction_radius

func _focused_target() -> Node:
	return Focus.nearest(_player)

func _unhandled_input(event: InputEvent) -> void:
	if not can_interact or _busy or DialogueManager.is_active or SceneChanger.is_transitioning:
		return
	if not event.is_action_pressed("interact") or event.is_echo():
		return
	get_viewport().set_input_as_handled()
	request_interaction(_player)

func request_interaction(player: CharacterBody2D) -> void:
	if _busy or DialogueManager.is_active or SceneChanger.is_transitioning or not Focus.reachable_from(player, self, player.global_position):
		return
	_prompt.visible = false
	_busy = true
	AdventureGuide.talked(self)
	DialogueManager.set_speaker(interaction_name)
	GameFeel.play_cue("open")
	await interact()
	DialogueManager.set_speaker("")
	_busy = false

func interact() -> void:
	pass
