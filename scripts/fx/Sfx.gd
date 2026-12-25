extends RefCounted
## 幾個用程式合成的短音效（鐘、敲鍋子、蓋章），不必另外帶音檔。
## 用法：const Sfx = preload("res://scripts/fx/Sfx.gd")；Sfx.play(owner, Sfx.bell())

const RATE := 22050
static var _cache := {}

static func _wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in range(samples.size()):
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 30000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = data
	return wav

## 學校的鐘：幾個不成整數倍的泛音疊在一起，慢慢消失。
static func bell(hz: float = 392.0, seconds: float = 1.9) -> AudioStreamWAV:
	var key := "bell_%d" % int(hz)
	if _cache.has(key):
		return _cache[key]
	var n := int(RATE * seconds)
	var out := PackedFloat32Array()
	out.resize(n)
	var partials := [[1.0, 0.50, 2.2], [2.01, 0.28, 3.2], [2.76, 0.20, 4.5], [5.40, 0.10, 7.0], [8.93, 0.05, 10.0]]
	for i in range(n):
		var t := float(i) / RATE
		var v := 0.0
		for p in partials:
			v += sin(TAU * hz * p[0] * t) * p[1] * exp(-t * p[2])
		out[i] = v * minf(1.0, t * 400.0) * 0.6
	_cache[key] = _wav(out)
	return _cache[key]

## 敲鍋子：短、亮、帶一點雜音。
static func clang() -> AudioStreamWAV:
	if _cache.has("clang"):
		return _cache["clang"]
	var n := int(RATE * 0.55)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in range(n):
		var t := float(i) / RATE
		var v := sin(TAU * 1180.0 * t) * 0.34 + sin(TAU * 1873.0 * t) * 0.26 + sin(TAU * 2960.0 * t) * 0.18 + sin(TAU * 742.0 * t) * 0.20
		v += rng.randf_range(-1.0, 1.0) * 0.5 * exp(-t * 60.0)
		out[i] = v * exp(-t * 7.5) * minf(1.0, t * 900.0) * 0.7
	_cache["clang"] = _wav(out)
	return _cache["clang"]

## 蓋章：悶悶的一聲。
static func thump() -> AudioStreamWAV:
	if _cache.has("thump"):
		return _cache["thump"]
	var n := int(RATE * 0.22)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in range(n):
		var t := float(i) / RATE
		out[i] = sin(TAU * (150.0 - 300.0 * t) * t) * exp(-t * 22.0) * 0.9
	_cache["thump"] = _wav(out)
	return _cache["thump"]

static func play(owner: Node, stream: AudioStream, volume_db: float = -8.0, pitch: float = 1.0) -> AudioStreamPlayer:
	var audio := AudioStreamPlayer.new()
	audio.stream = stream
	audio.volume_db = volume_db
	audio.pitch_scale = pitch
	if AudioServer.get_bus_index("SFX") >= 0:
		audio.bus = "SFX"
	owner.add_child(audio)
	audio.finished.connect(audio.queue_free)
	audio.play()
	return audio
