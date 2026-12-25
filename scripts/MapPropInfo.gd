extends "res://scripts/MapProp.gd"
## Preserve inherited descriptions and use every physical footprint as an approach edge.
const Focus = preload("res://scripts/InteractionFocus.gd")
const FieldTheme = preload("res://scripts/FieldTheme.gd")
@export var info_title: String = ""
@export_multiline var info_description: String = ""
@export var zone_margin := 48.0
## 牆上有圖的物件：提示要讓出這個高度，不要蓋住圖（0 = 不讓）
@export var prompt_clear := 0.0

var can_interact := false
var _prompt: Label
var _player: CharacterBody2D
var _footprints: Array[CollisionShape2D] = []
var _busy := false

func _ready() -> void:
	add_to_group("map_info_props")
	if not info_description.is_empty():
		add_to_group("world_interactables")
	for child in get_children():
		if child is CollisionShape2D:
			_footprints.append(child)
	_prompt = Label.new()
	_prompt.top_level = true
	_prompt.z_index = 100
	_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.add_theme_font_size_override("font_size", 13)
	_prompt.add_theme_color_override("font_color", FieldTheme.INK)
	_prompt.add_theme_stylebox_override("normal", FieldTheme.panel(false, 6))
	_prompt.visible = false
	Atmosphere.lift_prompt(_prompt, self)

func interaction_point(from: Vector2) -> Vector2:
	var nearest := global_position
	var distance := INF
	for footprint in _footprints:
		if footprint.disabled or footprint.shape == null:
			continue
		var bounds := footprint.shape.get_rect()
		var local := footprint.to_local(from)
		var point := footprint.to_global(local.clamp(bounds.position, bounds.end))
		var d := from.distance_squared_to(point)
		if d < distance:
			distance = d
			nearest = point
	return nearest

func interaction_reach() -> float:
	return zone_margin

func _focused_target() -> Node:
	return Focus.nearest(_player)

func _process(delta: float) -> void:
	super._process(delta)
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as CharacterBody2D
	can_interact = is_instance_valid(_player) and _focused_target() == self
	_prompt.visible = can_interact and not _busy and not DialogueManager.is_active and not SceneChanger.is_transitioning
	if not _prompt.visible:
		return
	_prompt.text = Language.text("%s  閱讀 · %s" % ["輕觸" if TouchControls.enabled else "Z", info_title])
	_prompt.reset_size()
	# Anchor near the approached edge; roofs and distant object origins cannot hide the hint.
	var point := interaction_point(_player.global_position)
	_prompt.global_position = point + Vector2(-_prompt.size.x * 0.5, -44)
	if prompt_clear > 0.0:
		_prompt.global_position.y = minf(_prompt.global_position.y, global_position.y - prompt_clear - _prompt.size.y)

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
	_busy = true
	_prompt.visible = false
	DialogueManager.set_speaker(info_title)
	GameFeel.play_cue("open")
	await DialogueManager.say(info_description)
	DialogueManager.set_speaker("")
	_busy = false
