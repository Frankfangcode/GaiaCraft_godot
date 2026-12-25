extends Node
## 探險手冊（autoload：FieldBook）——永安護照、地圖、設定都收在這一本。
## 開關：Esc／Tab／M，或畫面右上角的「手冊」。開著的時候遊戲暫停。

const FieldTheme = preload("res://scripts/FieldTheme.gd")
const UIKit = preload("res://scripts/ai/UIKit.gd")
const Seal = preload("res://scripts/ui/StampSeal.gd")
const SETTINGS := "user://preferences.cfg"
const TABS := [["passport", "護照"], ["map", "地圖"], ["settings", "設定"]]
const TIME_MODES := [["story", -1.0, "跟著故事"], ["fixed", 10.0, "白天"], ["fixed", 17.6, "黃昏"], ["fixed", 20.3, "夜晚"], ["cycle", -1.0, "自己流動"]]
const SURFACE := {
	"g": Color("5fa862"), "f": Color("2f7350"), "d": Color("c9a66b"), "t": Color("7fb24f"), "s": Color("e3d3a2"),
	"c": Color("a9a9a0"), "r": Color("5c5f66"), "w": Color("3fa39a"), "p": Color("b98b54"),
}

## 地圖上的地名（世界座標）
const Places = preload("res://scripts/maps/Places.gd")
const MAP_PICTURE := "res://assets/maps/world/minimap.png"

var is_open := false
var music_volume := 0.7
var sfx_volume := 0.8
var _hud: CanvasLayer
var _button: Button
var _layer: CanvasLayer
var _root: Control
var _panel: PanelContainer
var _body: Control
var _detail: Label
var _tab_buttons := {}
var _tab := "passport"
var _was_paused := false
var _map_tex: Texture2D
var _map_rows := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	music_volume = clampf(float(cfg.get_value("audio", "music", 0.7)), 0.0, 1.0)
	sfx_volume = clampf(float(cfg.get_value("audio", "sfx", 0.8)), 0.0, 1.0)
	_hud = CanvasLayer.new()
	_hud.layer = 30
	add_child(_hud)
	_button = Button.new()
	_button.text = "手冊"
	_button.focus_mode = Control.FOCUS_NONE
	_button.add_theme_stylebox_override("normal", FieldTheme.panel(true, 8))
	_button.add_theme_color_override("font_color", FieldTheme.PAPER)
	_button.add_theme_font_size_override("font_size", 14)
	_button.pressed.connect(func(): open())
	_button.visible = false
	_hud.add_child(_button)
	_apply_audio.call_deferred()

func volume_to_db(v: float) -> float:
	return -80.0 if v <= 0.005 else MusicManager.VOLUME_DB + linear_to_db(v / 0.7)

func _apply_audio() -> void:
	MusicManager.set_volume_db(volume_to_db(music_volume))
	Soundscape.set_volume(sfx_volume)

func _save() -> void:
	if "--script" in OS.get_cmdline_args():
		return
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	cfg.set_value("audio", "music", music_volume)
	cfg.set_value("audio", "sfx", sfx_volume)
	cfg.save(SETTINGS)

func _playing() -> bool:
	var scene := get_tree().current_scene
	return scene != null and scene.get_node_or_null("Player") != null

func _blocked() -> bool:
	return DialogueManager.is_active or SceneChanger.is_transitioning or GrandpaChat.is_open or PhotoJournal.is_open \
		or EndingLetter.is_open or InventoryUI.is_open or LanguageMenu.is_open or Finale.playing or CharacterCreatorUI.get("is_open") == true

func _process(_delta: float) -> void:
	var lang: Button = LanguageMenu.get("_button")
	var show := _playing() and not is_open and not _blocked() and not get_tree().paused
	_button.visible = show
	if show and is_instance_valid(lang):
		_button.size = Vector2(58, 36)
		_button.position = lang.position - Vector2(_button.size.x + 8.0, 0.0)
	if is_open and is_instance_valid(_root):
		var vp := get_viewport().get_visible_rect().size
		if _root.get_meta("vp", Vector2.ZERO) != vp:
			_root.set_meta("vp", vp)
			_layout()

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var key: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
	if is_open:
		if key in [KEY_ESCAPE, KEY_TAB, KEY_M]:
			get_viewport().set_input_as_handled()
			close()
		return
	if key in [KEY_ESCAPE, KEY_TAB, KEY_M] and _playing() and not _blocked() and not get_tree().paused:
		var focus := get_viewport().gui_get_focus_owner()
		if focus is LineEdit or focus is TextEdit:
			return
		get_viewport().set_input_as_handled()
		open("map" if key == KEY_M else "")

# ---------------------------------------------------------------- 開關
func open(tab: String = "") -> void:
	if is_open or not _playing() or _blocked():
		return
	is_open = true
	if not tab.is_empty():
		_tab = tab
	_was_paused = get_tree().paused
	get_tree().paused = true
	GameFeel.play_cue("open")
	_layer = CanvasLayer.new()
	_layer.layer = 26
	add_child(_layer)
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(_root)
	var shade := UIKit.backdrop()
	shade.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed:
			close())
	_root.add_child(shade)
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", UIKit.paper(14))
	_root.add_child(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	_panel.add_child(box)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	box.add_child(head)
	var title := UIKit.label("探險手冊", 17, FieldTheme.INK, false)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	_tab_buttons.clear()
	for t in TABS:
		var b := UIKit.button(t[1], false, 14)
		b.custom_minimum_size.x = 62.0 * UIKit.scale()
		b.pressed.connect(func(): _show(t[0]))
		head.add_child(b)
		_tab_buttons[t[0]] = b
	var x := UIKit.button("×", false, 14)
	x.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	x.custom_minimum_size.x = 36.0 * UIKit.scale()
	x.pressed.connect(close)
	head.add_child(x)
	_body = MarginContainer.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_body)
	_detail = UIKit.label("", 13, FieldTheme.MUTED)
	_detail.custom_minimum_size.y = 40.0 * UIKit.scale()
	box.add_child(_detail)
	_layout()
	_show(_tab)

func close() -> void:
	if not is_open:
		return
	is_open = false
	if is_instance_valid(_layer):
		_layer.queue_free()
	_layer = null
	_root = null
	get_tree().paused = _was_paused
	_save()

func _layout() -> void:
	if is_instance_valid(_panel):
		var vp := get_viewport().get_visible_rect().size
		UIKit.fit_center(_panel, vp, Vector2(600, maxf(440.0, vp.y * 0.62 / UIKit.scale())))

func _show(tab: String) -> void:
	_tab = tab
	for key in _tab_buttons:
		var primary: bool = key == tab
		var b: Button = _tab_buttons[key]
		var style := FieldTheme.panel(primary, 8)
		style.shadow_size = 0
		style.set_corner_radius_all(10)
		if not primary:
			style.bg_color = Color("f0e7cf")
			style.border_color = Color("d8c69d")
		b.add_theme_stylebox_override("normal", style)
		for c in ["font_color", "font_hover_color", "font_pressed_color"]:
			b.add_theme_color_override(c, FieldTheme.PAPER if primary else FieldTheme.INK)
	for child in _body.get_children():
		child.queue_free()
	_detail.text = ""
	match tab:
		"map":
			_build_map()
		"settings":
			_build_settings()
		_:
			_build_passport()

# ---------------------------------------------------------------- 護照
func _build_passport() -> void:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_body.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)
	var s := UIKit.scale()
	for axis in Passport.AXES:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		list.add_child(row)
		var swatch := ColorRect.new()
		swatch.color = Color(axis.color)
		swatch.custom_minimum_size = Vector2(6, 16) * s
		row.add_child(swatch)
		var name_label := UIKit.label(axis.name, 14, Color(axis.color), false)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_label)
		var n := Passport.axis_count(axis.id)
		var count_label := UIKit.label("%d / %d" % [n.x, n.y], 13, FieldTheme.MUTED, false)
		count_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		row.add_child(count_label)
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 4)
		flow.add_theme_constant_override("v_separation", 4)
		list.add_child(flow)
		for st in Passport.STAMPS:
			if st.axis != axis.id:
				continue
			flow.add_child(_stamp_cell(st, Color(axis.color), s))
	_detail.text = Language.text("已經蓋了 %d / %d 枚章。點一枚章，看它在哪裡。") % [Passport.count(), Passport.total()]

func _stamp_cell(st: Dictionary, color: Color, s: float) -> Control:
	var earned := Passport.has(st.id)
	var cell := Button.new()
	cell.focus_mode = Control.FOCUS_NONE
	var en := Language.locale == "en"
	var height := 88.0 if en else 70.0      # 英文名稱比較長，要三行
	cell.custom_minimum_size = Vector2(76, height) * s
	var flat := StyleBoxFlat.new()
	flat.bg_color = Color(1, 1, 1, 0.35 if earned else 0.12)
	flat.set_corner_radius_all(8)
	cell.add_theme_stylebox_override("normal", flat)
	var hover := flat.duplicate() as StyleBoxFlat
	hover.bg_color = Color(1, 1, 1, 0.6)
	cell.add_theme_stylebox_override("hover", hover)
	cell.add_theme_stylebox_override("pressed", hover)
	cell.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var seal := Seal.new()
	seal.color = color
	seal.earned = earned
	seal.label = Passport.seal_text(st.id)
	seal.size = Vector2(40, 40) * s
	seal.position = Vector2(18, 4) * s
	seal.tilt = -0.18 + 0.09 * (hash(st.id) % 5)
	cell.add_child(seal)
	var label := UIKit.label(st.name, 9.0 if en else 10.5, FieldTheme.INK if earned else FieldTheme.MUTED)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	label.add_theme_constant_override("line_spacing", 0)
	label.size = Vector2(74, height - 46.0) * s
	label.position = Vector2(1, 44) * s
	label.clip_text = false
	cell.add_child(label)
	cell.pressed.connect(func(): _describe(st))
	return cell

func _describe(st: Dictionary) -> void:
	GameFeel.play_cue("open")
	var text := "【%s】" % Language.text(st.name)
	if Passport.has(st.id):
		text += Language.text("已蓋章。")
	else:
		text += Language.text(st.hint)
		if st.has("parts"):
			text += "（%d/%d）" % [Passport.parts_done(st.id), st.parts.size()]
	_detail.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_detail.text = text

# ---------------------------------------------------------------- 地圖
func _minimap() -> Texture2D:
	if _map_tex != null:
		return _map_tex
	Atmosphere.meta()
	var rows: PackedStringArray = Atmosphere.surface_rows
	if rows.is_empty():
		return null
	_map_rows = rows.size()
	# 整張地圖縮小的樣子；讀不到才用格子顏色拼一張
	if ResourceLoader.exists(MAP_PICTURE):
		_map_tex = load(MAP_PICTURE)
		return _map_tex
	var w := rows[0].length()
	var img := Image.create(w, rows.size(), false, Image.FORMAT_RGB8)
	for y in range(rows.size()):
		var line := rows[y]
		for x in range(w):
			var c: Color = SURFACE.get(line[x], SURFACE.g)
			if (x + y) % 2 == 0:
				c = c.darkened(0.04)
			img.set_pixel(x, y, c)
	_map_rows = rows.size()
	_map_tex = ImageTexture.create_from_image(img)
	return _map_tex

func _build_map() -> void:
	var scene := get_tree().current_scene
	var tex := _minimap() if scene and scene.scene_file_path == SaveGame.TOWN else null
	if tex == null:
		var note := UIKit.label("這裡沒有地圖。回到地面再打開看看。", 14, FieldTheme.MUTED)
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_body.add_child(note)
		return
	var view := Control.new()
	view.clip_contents = true
	view.set_script(preload("res://scripts/ui/MiniMap.gd"))
	view.set("texture", tex)
	view.set("origin", Atmosphere.surface_origin)
	view.set("cells", Vector2(Atmosphere.surface_rows[0].length(), Atmosphere.surface_rows.size()))
	var marks: Array = []
	var player := scene.get_node_or_null("Player") as Node2D
	if player:
		marks.append({"pos": player.global_position, "kind": "player", "name": "你在這裡"})
	for node in get_tree().get_nodes_in_group("world_interactables"):
		if not (node is Node2D) or not node.is_visible_in_tree():
			continue
		var id = node.get("stamp_id")
		var role = node.get("role")
		if node.name == "Grandpa":
			marks.append({"pos": node.global_position, "kind": "npc", "name": "阿公"})
		elif role is String and not role.is_empty():
			marks.append({"pos": node.global_position, "kind": "npc", "name": node.get("interaction_name")})
		elif id is String and not id.is_empty() and not QuestManager.flag("stamp_" + id):
			marks.append({"pos": node.global_position, "kind": "todo", "name": node.get("info_title")})
	view.set("marks", marks)
	var spots: Array = []
	for p in Places.LIST:
		spots.append({"id": p.id, "pos": Places.at(p.id), "name": p.name, "label": p.label, "been": Places.visited(p.id)})
	view.set("places", spots)
	_body.add_child(view)
	var go := UIKit.button("直接過去", true, 14)
	go.visible = false
	go.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	go.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	go.grow_vertical = Control.GROW_DIRECTION_BEGIN
	go.offset_right = -10
	go.offset_bottom = -10
	view.add_child(go)
	view.connect("picked", func(text: String):
		_detail.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		_detail.text = text)
	view.connect("place_picked", func(id: String):
		var p: Dictionary = Places.by_id(id)
		GameFeel.play_cue("open")
		_detail.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		_detail.text = "【%s】%s　%s" % [Language.text(p.name), Language.text(p.sub), Language.text("走過了，可以直接過去。" if Places.visited(id) else "還沒去過。先走一趟，之後就可以直接過去。")]
		go.visible = Places.visited(id)
		go.set_meta("place", id))
	go.pressed.connect(func():
		var there: Vector2 = Places.at(str(go.get_meta("place", "")))
		close()
		SceneChanger.travel(player, there))
	_detail.text = "綠點是你，黃點是可以聊天的人，白色小點是還沒蓋章的地方。點地名，走過的地方可以直接過去。"

# ---------------------------------------------------------------- 設定
func _row(list: VBoxContainer, text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	list.add_child(row)
	var label := UIKit.label(text, 14, FieldTheme.INK, false)
	label.custom_minimum_size.x = 110.0 * UIKit.scale()
	row.add_child(label)
	return row

func _slider(row: HBoxContainer, value: float, changed: Callable) -> void:
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.value = value
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.custom_minimum_size.y = 26.0 * UIKit.scale()
	slider.focus_mode = Control.FOCUS_NONE
	for spec in [["slider", Color("d8c69d")], ["grabber_area", FieldTheme.TEAL], ["grabber_area_highlight", FieldTheme.TEAL]]:
		var bar := StyleBoxFlat.new()
		bar.bg_color = spec[1]
		bar.set_corner_radius_all(4)
		bar.content_margin_top = 4
		bar.content_margin_bottom = 4
		slider.add_theme_stylebox_override(spec[0], bar)
	slider.value_changed.connect(changed)
	row.add_child(slider)

func _choices(row: HBoxContainer, labels: Array, current: int, picked: Callable) -> void:
	var flow := HFlowContainer.new()
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flow.add_theme_constant_override("h_separation", 4)
	flow.add_theme_constant_override("v_separation", 4)
	row.add_child(flow)
	for i in range(labels.size()):
		var b := UIKit.button(labels[i], i == current, 13)
		b.pressed.connect(func():
			picked.call(i)
			_show("settings"))
		flow.add_child(b)

func _build_settings() -> void:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_body.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 10)
	scroll.add_child(list)
	_slider(_row(list, "音樂"), music_volume, func(v: float):
		music_volume = v
		MusicManager.set_volume_db(volume_to_db(v)))
	_slider(_row(list, "音效與環境聲"), sfx_volume, func(v: float):
		sfx_volume = v
		Soundscape.set_volume(v))
	var current := 0
	for i in range(TIME_MODES.size()):
		var m: Array = TIME_MODES[i]
		if m[0] == Atmosphere.mode and (m[0] != "fixed" or is_equal_approx(m[1], Atmosphere.fixed_clock)):
			current = i
	_choices(_row(list, "天色"), TIME_MODES.map(func(m): return m[2]), current, func(i: int):
		var m: Array = TIME_MODES[i]
		Atmosphere.set_mode(m[0], m[1]))
	_choices(_row(list, "畫面效果"), ["完整", "精簡"], 0 if Atmosphere.quality > 0 else 1, func(i: int):
		Atmosphere.set_quality(1 - i))
	var misc := _row(list, "其他")
	var flow := HFlowContainer.new()
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flow.add_theme_constant_override("h_separation", 4)
	flow.add_theme_constant_override("v_separation", 4)
	misc.add_child(flow)
	var lang := UIKit.button("EN / 繁中", false, 13)
	lang.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	lang.pressed.connect(func():
		close()
		LanguageMenu.open())
	flow.add_child(lang)
	var scene := get_tree().current_scene
	if QuestManager.flag("finale_seen") and scene and scene.scene_file_path == SaveGame.TOWN:
		var again := UIKit.button("重看結尾", false, 13)
		again.pressed.connect(func():
			close()
			Finale.play())
		flow.add_child(again)
	var title := UIKit.button("回到標題畫面", false, 13)
	title.pressed.connect(func():
		close()
		SaveGame.save_now()
		SceneChanger.change_scene("res://scenes/main/TitleScene.tscn", Vector2.ZERO))
	flow.add_child(title)
	_detail.text = "進度會自動儲存在這台裝置。「天色」選「跟著故事」時，時間會隨著巡守進度從早晨走到夜晚。"
