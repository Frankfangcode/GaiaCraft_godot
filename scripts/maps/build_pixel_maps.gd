extends SceneTree
## Run with Godot --headless --path . --script res://scripts/maps/build_pixel_maps.gd
## Rebuild only generated scenes/maps; main-scene quest nodes remain editable.

func _initialize() -> void:
	var art: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/pixel/art.json"))
	for map_name in ["TownMapScene", "WatermapScene"]:
		build_map(map_name, art)
	quit()

func own(node: Node, parent: Node, root: Node) -> void:
	parent.add_child(node)
	node.owner = root

func build_map(map_name: String, art: Dictionary) -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/pixel/" + map_name + ".json"))
	var root := Node2D.new()
	root.name = "PixelMap"
	root.y_sort_enabled = true
	root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var tiles := TileSet.new()
	tiles.tile_size = Vector2i(32, 32)
	tiles.add_physics_layer()
	tiles.set_physics_layer_collision_layer(0, 1)
	var atlas := TileSetAtlasSource.new()
	atlas.texture = load("res://assets/tilesets/yongan/terrain.png")
	atlas.texture_region_size = Vector2i(32, 32)
	tiles.add_source(atlas, 0)
	for i in range(14):
		atlas.create_tile(Vector2i(i, 0))
		if i == 2:
			var td := atlas.get_tile_data(Vector2i(i, 0), 0)
			td.set_collision_polygons_count(0, 1)
			td.set_collision_polygon_points(0, 0, PackedVector2Array([Vector2(-16,-16),Vector2(16,-16),Vector2(16,16),Vector2(-16,16)]))
	var terrain := TileMapLayer.new()
	terrain.name = "Terrain"
	terrain.z_index = -10
	terrain.position = Vector2(-16, -16)
	terrain.tile_set = tiles
	if data.underwater:
		terrain.modulate = Color(0.58, 0.79, 0.83)
	own(terrain, root, root)
	var grid: Array = data.terrain
	for y in range(grid.size()):
		for x in range(grid[y].size()):
			var tile: int = grid[y][x]
			if tile == 1:
				var left: bool = x > 0 and grid[y][x-1] == 1
				var right: bool = x < grid[y].size()-1 and grid[y][x+1] == 1
				var up: bool = y > 0 and grid[y-1][x] == 1
				var down: bool = y < grid.size()-1 and grid[y+1][x] == 1
				var col: int = 1 if left and right else (0 if not left else 2)
				var row: int = 1 if up and down else (0 if not up else 2)
				tile = 5 + row * 3 + col
			terrain.set_cell(Vector2i(x,y),0,Vector2i(tile,0))
	var props := Node2D.new()
	props.name = "Props"
	props.y_sort_enabled = true
	own(props, root, root)
	for entry in data.objects:
		var definition: Dictionary = art.props[entry.kind]
		var body := StaticBody2D.new()
		body.name = entry.id
		if entry.kind in ["tree", "shrub", "house"]:
			body.set_script(load("res://scripts/maps/PixelMapProp.gd"))
		body.position = Vector2(entry.cell[0]*32, entry.cell[1]*32)
		own(body, props, root)
		var sprite := Sprite2D.new()
		sprite.name = "Artwork"
		sprite.texture = load(definition.texture)
		sprite.position.y = -sprite.texture.get_height()/2.0 + 16
		if data.underwater:
			sprite.modulate = Color(0.48, 0.73, 0.76)
		own(sprite, body, root)
		var collision := CollisionShape2D.new()
		collision.name = "Footprint"
		var shape := RectangleShape2D.new()
		shape.size = Vector2(definition.collision_size[0], definition.collision_size[1])
		collision.shape = shape
		collision.position = Vector2(definition.collision_offset[0], definition.collision_offset[1])
		own(collision, body, root)
	var packed := PackedScene.new()
	packed.pack(root)
	var error := ResourceSaver.save(packed,"res://scenes/maps/" + map_name + "_Pixel.tscn")
	assert(error == OK)
	print("Saved ",map_name," with ",data.objects.size()," separate props.")
	root.free()
