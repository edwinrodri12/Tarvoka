extends SceneTree

# A tap on the exact centre or edge of a tile lies where the terrain triangles
# meet. Rounding let the ray slip between them and the tap did nothing (seen
# on the CI machine at tile (1, 7), 21-dic). Every ray aimed at a tile must
# hit the board, and a centre must return its own tile.
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const Picker = preload("res://scripts/ui/BattleTerrainPicker3D.gd")
const Adapter = preload("res://scripts/ui/TerrainVisualMapBridge3D.gd")

func _initialize() -> void:
	var terrain: Array = []
	for y in 18:
		var row: Array = []
		for x in 24:
			row.append("water" if x > 18 else ("mountain" if (x * 7 + y * 3) % 11 == 0 else "plain"))
		terrain.append(row)
	var cells := {}
	for y in range(0, 18, Adapter.CHUNK_SIDE):
		for x in range(0, 24, Adapter.CHUNK_SIDE):
			for tile in Adapter.collect(terrain, Vector2i(x, y), Vector2i(Adapter.CHUNK_SIDE, Adapter.CHUNK_SIDE), {}, {}, false)["cells"]:
				cells[tile["cell"]] = tile
	var rays := 0
	var missed := 0
	var wrong := 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for view in 120:
		# Half of them squared with the board, like the full-screen map.
		var yaw := 0.0 if view % 2 == 0 else view * 0.157
		var tilt := rng.randf_range(deg_to_rad(25.0), deg_to_rad(85.0))
		var back := Vector3(sin(yaw) * cos(tilt), sin(tilt), cos(yaw) * cos(tilt))
		for cell in cells:
			var centre: Vector3 = Terrain.world_at(cell) + Vector3(0, Terrain._cell_height(cells[cell]), 0)
			# What projecting to the screen and back leaves: a few microns.
			var off := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * pow(10.0, rng.randf_range(-7.0, -4.0))
			var hit: Dictionary = Picker.cast(cells, centre + off + back * rng.randf_range(20.0, 60.0), -back)
			rays += 1
			if hit.is_empty():
				missed += 1
			elif hit["cell"] != cell and str(cells[hit["cell"]]["kind"]) == "plain" and str(cells[cell]["kind"]) == "plain":
				wrong += 1
	print("rays=%d missed=%d wrong=%d" % [rays, missed, wrong])
	if missed == 0 and wrong == 0:
		print("PASS tile picker seams: %d rays" % rays)
	else:
		push_error("tile picker seams: %d missed, %d wrong" % [missed, wrong])
	quit(mini(missed + wrong, 1))