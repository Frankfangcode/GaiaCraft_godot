extends Node
## 環境聲與腳步聲（autoload：Soundscape）。
## 靠近湖邊聽得到水聲、白天有鳥、入夜換成蟲鳴，走在草地、泥土、沙灘、柏油、棧橋上腳步聲都不一樣。
## 聲音檔由 scripts/audio/make_soundscape.py 合成；檔案不在也不會出錯，只是沒聲音。
## 音量走獨立的「SFX」匯流排，探險手冊的設定頁可以調。

const DIR := "res://assets/audio/sfx/"
const LOOPS := {"lake": 0.9, "birds": 0.55, "crickets": 0.6, "wind": 0.5}      # 各自的上限音量
const STEP_KIND := {"g": "grass", "t": "grass", "f": "grass", "d": "dirt", "s": "sand", "w": "sand", "r": "stone", "c": "stone", "p": "wood"}

var volume := 0.8
var _bus := -1
var _players := {}
var _levels := {}
var _targets := {}
var _steps := {}
var _step_player: AudioStreamPlayer
var _tick := 0.0
var _last_cell := Vector2i(-9999, -9999)
var _last_pos := Vector2.ZERO
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_bus = AudioServer.get_bus_index("SFX")
	if _bus < 0:
		AudioServer.add_bus()
		_bus = AudioServer.bus_count - 1
		AudioServer.set_bus_name(_bus, "SFX")
		AudioServer.set_bus_send(_bus, "Master")
	for key in LOOPS:
		var path: String = DIR + "amb_" + key + ".ogg"
		_levels[key] = 0.0
		_targets[key] = 0.0
		if not ResourceLoader.exists(path):
			continue
		var stream = load(path)
		if stream is AudioStreamOggVorbis:
			stream.loop = true
		var p := AudioStreamPlayer.new()
		p.stream = stream
		p.bus = "SFX"
		p.volume_db = -60.0
		add_child(p)
		_players[key] = p
	for kind in ["grass", "dirt", "sand", "stone", "wood"]:
		_steps[kind] = []
		for i in range(1, 4):
			var path := "%sstep_%s_%d.wav" % [DIR, kind, i]
			if ResourceLoader.exists(path):
				_steps[kind].append(load(path))
	_step_player = AudioStreamPlayer.new()
	_step_player.bus = "SFX"
	_step_player.volume_db = -15.0
	add_child(_step_player)
	set_volume(volume)

func set_volume(v: float) -> void:
	volume = clampf(v, 0.0, 1.0)
	AudioServer.set_bus_mute(_bus, volume <= 0.005)
	AudioServer.set_bus_volume_db(_bus, linear_to_db(maxf(volume, 0.01) / 0.8))

func _near(world: Vector2, kinds: String, reach: int) -> float:
	# 往八個方向看，最近的目標地表有多近（1 = 就在腳邊，0 = reach 格外）
	var best := float(reach)
	for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		for step in range(0, reach):
			var s := Atmosphere.surface_at(world + d * 32.0 * step)
			if not s.is_empty() and kinds.contains(s):
				best = minf(best, float(step))
				break
	return clampf(1.0 - best / float(reach), 0.0, 1.0)

func _process(delta: float) -> void:
	var scene := get_tree().current_scene
	var player := scene.get_node_or_null("Player") as Node2D if scene else null
	var town := player != null and scene.scene_file_path == SaveGame.TOWN
	_tick += delta
	if _tick >= 0.25:
		_tick = 0.0
		if town:
			var day: float = Atmosphere._state.daylight
			var night: float = Atmosphere._state.lights
			var water := _near(player.global_position, "w", 8)
			var woods := _near(player.global_position, "f", 6)
			_targets.lake = water
			_targets.birds = day * (0.45 + 0.55 * woods) * (1.0 - 0.5 * water)
			_targets.crickets = night * (0.6 + 0.4 * woods)
			_targets.wind = 0.35 + 0.35 * woods
		else:
			for key in _targets:
				_targets[key] = 0.0
	for key in _players:
		var p: AudioStreamPlayer = _players[key]
		_levels[key] = move_toward(_levels[key], _targets[key], delta * 0.6)
		var level: float = _levels[key] * LOOPS[key]
		if level > 0.004:
			if not p.playing:
				p.play(_rng.randf() * 2.0)
			p.volume_db = linear_to_db(level) - 9.0
		elif p.playing:
			p.stop()
	if not town or get_tree().paused:
		return
	var cell := Vector2i(((player.global_position - Atmosphere.surface_origin) / 32.0).floor())
	if cell != _last_cell:
		var walked := player.global_position.distance_to(_last_pos) < 72.0
		_last_cell = cell
		_last_pos = player.global_position
		if walked and not SceneChanger.is_transitioning:
			_footstep(Atmosphere.surface_at(player.global_position))

func _footstep(surface: String) -> void:
	var pool: Array = _steps.get(STEP_KIND.get(surface, "grass"), [])
	if pool.is_empty():
		return
	_step_player.stream = pool[_rng.randi() % pool.size()]
	_step_player.pitch_scale = _rng.randf_range(0.9, 1.12)
	_step_player.play()
