extends Node
## 全域背景音樂：遊戲一啟動就循環播放，切場景不會中斷。

const BGM_PATH := "res://assets/audio/bgm_yongan.ogg"  # 原創合成配樂，生成程式見 docs/sanhao/make_bgm.py
const VOLUME_DB := -8.0

var _player: AudioStreamPlayer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_player = AudioStreamPlayer.new()
	# Web defaults to Sample, which decodes and copies this entire 10-minute
	# track (about 220 MiB per stereo float buffer) before the title appears.
	# Stream keeps a small mixing buffer instead; short UI sounds keep Sample.
	_player.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	_player.bus = "Master"
	_player.volume_db = VOLUME_DB
	var stream := load(BGM_PATH)
	if stream == null:
		push_warning("MusicManager: 找不到 %s" % BGM_PATH)
		return
	if stream is AudioStreamMP3 or stream is AudioStreamOggVorbis:
		stream.loop = true
	_player.stream = stream
	add_child(_player)
	_player.play()


## 瀏覽器要等玩家第一次點擊/按鍵後才允許出聲，這裡在第一次輸入時補播。
func _input(event: InputEvent) -> void:
	if _player == null or _player.playing:
		return
	if event is InputEventMouseButton or event is InputEventScreenTouch or event is InputEventKey:
		_player.play()


func set_music_enabled(enabled: bool) -> void:
	if _player == null:
		return
	if enabled and not _player.playing:
		_player.play()
	elif not enabled:
		_player.stop()


func set_volume_db(db: float) -> void:
	if _player:
		_player.volume_db = db

var _volume_tween: Tween

func get_volume_db() -> float:
	return _player.volume_db if is_instance_valid(_player) else VOLUME_DB

func fade_to(db: float, seconds: float) -> void:
	if not is_instance_valid(_player):
		return
	if _volume_tween:
		_volume_tween.kill()
	_volume_tween = create_tween()
	_volume_tween.tween_property(_player, "volume_db", db, seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
