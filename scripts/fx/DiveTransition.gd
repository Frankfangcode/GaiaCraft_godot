extends Control
## Seekable, resolution-independent 5.2-second dive. The scene swaps while fully covered.
const COVER_TIME := 1.85
const DURATION := 5.2
var clock := 0.0
var focal_point := Vector2(0.5, 0.5)
var _water: ColorRect
var _material: ShaderMaterial
var _title: VBoxContainer
var _skip: Button
var skip_requested := false
var _motion: Tween
var _sound: AudioStreamPlayer

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_water = ColorRect.new()
	_water.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_water.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_water.z_index = -1
	_material = ShaderMaterial.new()
	_material.shader = preload("res://assets/shaders/dive_transition.gdshader")
	_water.material = _material
	add_child(_water)
	_title = VBoxContainer.new()
	_title.set_anchors_preset(Control.PRESET_CENTER)
	_title.offset_left = -220
	_title.offset_right = 220
	_title.offset_top = -36
	_title.offset_bottom = 62
	_title.alignment = BoxContainer.ALIGNMENT_CENTER
	_title.add_theme_constant_override("separation", 8)
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_title)
	for entry in [["水 底 的 故 鄉", 12, Color("c6d9cb")], ["碧 山 村", 34, Color("fff4d8")], ["有些記憶，從未離開。", 13, Color("e0e9d8")]]:
		var label := Label.new()
		label.text = entry[0]
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", entry[1])
		label.add_theme_color_override("font_color", entry[2])
		label.add_theme_color_override("font_shadow_color", Color(0.02, 0.12, 0.15, 0.7))
		label.add_theme_constant_override("shadow_offset_y", 2)
		_title.add_child(label)
	_skip = Button.new()
	_skip.text = "略過  ·  Z"
	_skip.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_skip.offset_left = -114
	_skip.offset_right = -16
	_skip.offset_top = -42
	_skip.offset_bottom = -14
	_skip.flat = true
	_skip.add_theme_font_size_override("font_size", 12)
	_skip.add_theme_color_override("font_color", Color("d6e8df"))
	_skip.pressed.connect(func(): skip_requested = true)
	add_child(_skip)
	_sound = AudioStreamPlayer.new()
	_sound.stream = preload("res://assets/audio/dive.wav")
	_sound.volume_db = -3.0
	add_child(_sound)
	_sound.play()
	sample(0.0)

func sample(time: float) -> void:
	clock = time
	if not _material:
		return
	var immersion := smoothstep(0.62, COVER_TIME, clock)
	var reveal := smoothstep(2.10, 3.80, clock)
	var strength := smoothstep(0.0, 0.7, clock) * (1.0 - smoothstep(3.8, DURATION, clock))
	_material.set_shader_parameter("clock", clock)
	_material.set_shader_parameter("immersion", immersion)
	_material.set_shader_parameter("reveal", reveal)
	_material.set_shader_parameter("strength", strength)
	_material.set_shader_parameter("focal_point", focal_point)
	_title.modulate.a = smoothstep(2.40, 3.12, clock) * (1.0 - smoothstep(4.25, 4.95, clock))
	_title.position.y = size.y * 0.67 - 36.0 + 7.0 * (1.0 - smoothstep(2.4, 3.3, clock))
	_skip.visible = clock > 0.7 and clock < 4.6
	queue_redraw()

func advance_to(target: float, seconds: float) -> void:
	_motion = create_tween()
	_motion.tween_method(sample, clock, target, seconds)
	await _motion.finished

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("interact") and not event.is_echo() and clock > 0.7:
		skip_requested = true
		get_viewport().set_input_as_handled()

func _draw() -> void:
	var center := focal_point * size
	var ring_alpha := smoothstep(0.0, 0.25, clock) * (1.0 - smoothstep(0.75, 1.4, clock))
	for i in range(3):
		var age := maxf(0.0, clock - i * 0.13)
		var radius := 12.0 + age * (58.0 + i * 8.0)
		draw_set_transform(center, 0.0, Vector2(1, 0.48))
		draw_arc(Vector2.ZERO, radius, 0.0, TAU, 72, Color(0.98, 0.87, 0.56, ring_alpha * (0.60 - i * 0.13)), 1.2, true)
	draw_set_transform(Vector2.ZERO)
	var bubble_alpha := smoothstep(0.8, 1.65, clock) * (1.0 - smoothstep(3.4, 4.9, clock))
	for i in range(22):
		# Fixed seeds: stable across frame rates, resizes and captures.
		var seed_x := fposmod(i * 0.618034 + 0.11, 1.0)
		var depth := 0.35 + fposmod(i * 0.381966, 1.0) * 0.65
		var x := seed_x * size.x + sin(clock * 1.1 + i * 2.3) * 7.0
		var y := size.y * (1.16 - fposmod(i * 0.173 + maxf(0.0, clock - 0.7) * (0.12 + depth * 0.10), 1.32))
		var surface_y := lerpf(1.09, -0.12, smoothstep(0.62, COVER_TIME, clock))
		if clock < COVER_TIME and y / size.y < surface_y + 0.025:
			continue
		var r := 1.7 + depth * 3.1
		var p := Vector2(x, y)
		draw_circle(p, r, Color(0.65, 0.87, 0.82, bubble_alpha * 0.10))
		draw_arc(p, r, 0.0, TAU, 18, Color(0.77, 0.94, 0.88, bubble_alpha * depth * 0.43), 0.75, true)
		draw_arc(p, r * 0.65, PI * 1.1, PI * 1.6, 6, Color(0.96, 1.0, 0.90, bubble_alpha * 0.58), 1.0, true)

func _process(_delta: float) -> void:
	if skip_requested and _motion and _motion.is_running():
		_motion.set_speed_scale(5.0)
		_sound.volume_db = move_toward(_sound.volume_db, -50.0, _delta * 85.0)
