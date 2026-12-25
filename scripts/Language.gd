extends Node
## Chinese remains the canonical quest/data text. Translate only at display boundaries.
signal changed
const SETTINGS := "user://preferences.cfg"
var locale := "zh_Hant"
var catalog: Dictionary = {}
var _templates: Array[Dictionary] = []
var _segments: Array = []
var _cache := {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	catalog = JSON.parse_string(FileAccess.get_file_as_string("res://assets/i18n/en.json"))
	var translation := Translation.new()
	translation.locale = "en"
	var chinese := Translation.new()
	chinese.locale = "zh_Hant"
	var placeholder := RegEx.new()
	placeholder.compile("%(?:0[0-9]+)?[dsf]")
	for source: String in catalog:
		translation.add_message(source, catalog[source])
		chinese.add_message(source, source)
		var matches := placeholder.search_all(source)
		if matches.is_empty():
			_segments.append(source)
			continue
		var pattern := "(?s)^"
		var cursor := 0
		var formats: Array[String] = []
		for found in matches:
			pattern += _escape(source.substr(cursor, found.get_start() - cursor).replace("%%", "%"))
			var format := found.get_string()
			formats.append(format)
			pattern += "(-?[0-9]+)" if format.ends_with("d") else "(.+?)"
			cursor = found.get_end()
		pattern += _escape(source.substr(cursor).replace("%%", "%")) + "$"
		var regex := RegEx.new()
		regex.compile(pattern)
		_templates.append({"regex": regex, "formats": formats, "english": catalog[source]})
	_segments.sort_custom(func(a: String, b: String): return a.length() > b.length())
	TranslationServer.add_translation(translation)
	TranslationServer.add_translation(chinese)
	var settings := ConfigFile.new()
	settings.load(SETTINGS)
	var preferred := "zh_Hant" if OS.get_locale_language() == "zh" else "en"
	var saved: String = settings.get_value("game", "language", preferred)
	if OS.has_feature("web"):
		var browser_value = JavaScriptBridge.eval("try { localStorage.getItem('yongan.language') || ''; } catch(e) { ''; }", true)
		if browser_value in ["en", "zh_Hant"]:
			saved = browser_value
	set_language(saved, false)

func _escape(value: String) -> String:
	var result := ""
	for ch in value:
		if ch in "\\.^$|?*+()[]{}":
			result += "\\"
		result += ch
	return result

func set_language(value: String, persist: bool = true) -> void:
	locale = "en" if value == "en" else "zh_Hant"
	TranslationServer.set_locale(locale)
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_title(text("水底寮的約定"))
	if persist:
		var settings := ConfigFile.new()
		settings.load(SETTINGS)
		settings.set_value("game", "language", locale)
		settings.save(SETTINGS)
		if OS.has_feature("web"):
			JavaScriptBridge.eval("try { localStorage.setItem('yongan.language', '%s'); } catch(e) {}" % locale, true)
	changed.emit()

func text(source: String) -> String:
	if locale != "en":
		return source
	if not _cache.has(source):
		if _cache.size() > 1024:
			_cache.clear()
		_cache[source] = _translate(source, 0)
	return _cache[source]

func _translate(source: String, depth: int) -> String:
	if catalog.has(source):
		return catalog[source]
	if depth > 8:
		return source
	# Existing game data includes formatted counters and composed field-guide cards.
	# Match the complete source template, translate its arguments, then format English.
	for entry in _templates:
		var found: RegExMatch = entry.regex.search(source)
		if found == null:
			continue
		var values := []
		for i in range(entry.formats.size()):
			var value := found.get_string(i + 1)
			if entry.formats[i].ends_with("d"):
				values.append(int(value))
			elif entry.formats[i].ends_with("f"):
				values.append(float(value))
			else:
				values.append(_translate(value, depth + 1))
		return entry.english % values
	# Translate authored sentence fragments after composition, longest first.
	var result := source
	for segment: String in _segments:
		if result.contains(segment):
			result = result.replace(segment, catalog[segment])
	return result
