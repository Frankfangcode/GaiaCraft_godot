extends Node
## Restrained navigation HUD and short, locally synthesized interface cues.
const FieldTheme = preload("res://scripts/FieldTheme.gd")
const Places = preload("res://scripts/maps/Places.gd")
var _place: Label
var _hint: Label
var _layer: CanvasLayer
var _sounds := {}
var _last_place := ""
var _near_id := ""

func _ready() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 8
	add_child(_layer)
	_place = Label.new()
	_place.position = Vector2(16, 16)
	_place.add_theme_stylebox_override("normal", FieldTheme.panel(true, 10))
	_place.add_theme_font_size_override("font_size", 13)
	_place.add_theme_color_override("font_color", FieldTheme.PAPER)
	_place.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_place)
	_hint = Label.new()
	_hint.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_hint.offset_left = 16
	_hint.offset_top = -36
	_hint.offset_bottom = -12
	_hint.text = "WASD / 方向鍵 移動    Z 互動    I 旅人背包"
	_hint.add_theme_font_size_override("font_size", 11)
	_hint.add_theme_stylebox_override("normal", FieldTheme.panel(true, 6))
	_hint.add_theme_color_override("font_color", FieldTheme.PAPER)
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_hint)

func _process(_delta: float) -> void:
	var scene := get_tree().current_scene
	var playing := scene != null and scene.get_node_or_null("Player") != null
	_layer.visible = playing and not SceneChanger.is_transitioning and not Finale.playing
	if not playing:
		return
	_hint.visible = not TouchControls.enabled and not DialogueManager.is_active
	var player: Node2D = scene.get_node("Player")
	var place := "碧山村  /  水下記憶"
	if scene.name != "WatermapScene":
		var here: Dictionary = Places.nearest(player.global_position)
		var d: float = Places.at(here.id).distance_to(player.global_position)
		# 兩個地名中間走來走去時不要一直閃：新的地方要明顯比較近才換
		if here.id != _near_id and (_near_id.is_empty() or d + 48.0 < Places.at(_near_id).distance_to(player.global_position)):
			_near_id = here.id
		if d < 224.0 and here.has("label") and SaveGame.session_active and not QuestManager.flag("been_" + here.id):
			QuestManager.set_flag("been_" + here.id)
		for p in Places.LIST + Places.ROADS:
			if p.id == _near_id:
				here = p
		place = "%s  /  %s" % [Language.text(here.name), Language.text(here.sub)]
	else:
		place = Language.text(place)
	if place != _last_place:
		_last_place = place
		_place.text = place
		_place.modulate.a = 0.0
		create_tween().tween_property(_place, "modulate:a", 1.0, 0.45)

func play_cue(kind: String = "tick") -> void:
	if not _sounds.has(kind):
		var rate := 22050
		var duration := 0.34 if kind == "reward" else 0.075
		var count := int(rate * duration)
		var data := PackedByteArray()
		data.resize(count * 2)
		for i in range(count):
			var t := float(i) / rate
			var hz := 740.0 if kind == "open" else 980.0
			if kind == "reward":
				hz = [523.25, 659.25, 783.99][mini(2, int(t / 0.10))]
			var env := minf(1.0, t * 180.0) * pow(1.0 - float(i) / count, 2.0)
			var sample := int(sin(TAU * hz * t) * env * 4800.0)
			data.encode_s16(i * 2, sample)
		var wav := AudioStreamWAV.new()
		wav.format = AudioStreamWAV.FORMAT_16_BITS
		wav.mix_rate = rate
		wav.data = data
		_sounds[kind] = wav
	var audio := AudioStreamPlayer.new()
	audio.stream = _sounds[kind]
	audio.volume_db = -12
	if AudioServer.get_bus_index("SFX") >= 0:
		audio.bus = "SFX"
	add_child(audio)
	audio.finished.connect(audio.queue_free)
	audio.play()
