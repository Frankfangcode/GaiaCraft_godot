extends SceneTree
## 湖岸「失落的村莊」：觀景點鏡頭、石碑說明、水面光影、湖底村子的水色層。
var failures := 0
const TOWN := "res://scenes/main/TownMapScene.tscn"

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	print("PASS " if ok else "FAIL ", message)
	if not ok:
		failures += 1

func run() -> void:
	var save = root.get_node("SaveGame")
	await save.start_new()
	for i in range(10):
		await process_frame
	var scene := current_scene
	check(scene.scene_file_path == TOWN, "town loaded")
	var view := scene.get_node_or_null("MapLayered/SunkenViewpoint")
	check(view != null, "sunken viewpoint exists")
	var fx := scene.get_node_or_null("MapLayered/WaterFX") as ColorRect
	check(fx != null and fx.material is ShaderMaterial, "water light effect has its shader")
	var stele := scene.get_node_or_null("MapLayered/Props/lost_village_stele")
	check(stele != null and stele.info_title == "失落的村莊", "lost village stone marker is readable")
	var tint := scene.get_node("WaterTint") as Sprite2D
	check(tint.texture != null and tint.texture.get_width() > 200, "sunken village water layer present")
	if view == null:
		quit(failures)
		return
	var player := scene.get_node("Player") as CharacterBody2D
	var camera := player.get_node("Camera2D") as Camera2D
	check(not root.get_node("QuestManager").flag("seen_sunken_village"), "view not seen yet")
	player.global_position = view.global_position
	var moved := false
	for i in range(90):
		await physics_frame
		if camera.offset.length() > 60.0:
			moved = true
	check(root.get_node("QuestManager").flag("seen_sunken_village"), "walking to the shore marks the view as seen")
	check(moved, "camera pans out over the sunken village")
	check(not player.is_physics_processing(), "player waits during the pan")
	for i in range(600):
		await physics_frame
		if player.is_physics_processing():
			break
	check(player.is_physics_processing(), "player can move again after the pan")
	check(camera.offset.length() < 1.0, "camera returns to the player")
	# the view plays only once
	player.global_position += Vector2(0, 64)
	await physics_frame
	player.global_position = view.global_position
	for i in range(30):
		await physics_frame
	check(player.is_physics_processing() and camera.offset.length() < 1.0, "view does not replay")
	print("SUNKEN VIEW TEST: %d failures" % failures)
	quit(failures)
