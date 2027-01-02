extends SceneTree

# A1 · Godot port of tools/qa/probe_catalog_duplicates.py, which needs
# Pillow. Same roster, layout, threshold and report; runs with --headless:
#   godot --headless --path . --script res://tools/qa/probe_catalog_duplicates.gd
# Append -- --require-distinct to fail on one near-duplicate in any faction.
# Reads the committed atlas PNGs only. Writes nothing.

const TILE := 128
const COLUMNS := 7
const THRESHOLD := 8
const NEAR_LIMIT := 163  # 1% of 16384

func _roles() -> Array:
	var roles: Array = []
	var pattern := RegEx.new()
	pattern.compile("\"([a-z_]+)\"")
	for module in ["UnitRoles", "ModernArsenal"]:
		var source := FileAccess.get_file_as_string("res://scripts/core/%s.gd" % module)
		var order: String = source.split("static var ORDER := [", true, 1)[1].split("]", true, 1)[0]
		for found in pattern.search_all(order):
			roles.append(found.get_string(1))
	return roles

func _tile(image: Image, index: int) -> Image:
	return image.get_region(Rect2i(index % COLUMNS * TILE, index / COLUMNS * TILE, TILE, TILE))

func _difference(a: Image, b: Image) -> Vector2i:
	var peak := 0
	var count := 0
	for y in range(TILE):
		for x in range(TILE):
			var ca: Color = a.get_pixel(x, y)
			var cb: Color = b.get_pixel(x, y)
			var d := maxi(maxi(absi(ca.r8 - cb.r8), absi(ca.g8 - cb.g8)), maxi(absi(ca.b8 - cb.b8), absi(ca.a8 - cb.a8)))
			peak = maxi(peak, d)
			if d > THRESHOLD:
				count += 1
	return Vector2i(peak, count)

func _initialize() -> void:
	var roles := _roles()
	var unique := {}
	for role in roles:
		unique[role] = true
	if unique.size() != roles.size() or roles.size() != 32:
		printerr("A1 PROBE: review roster and tile order (%d roles)" % roles.size())
		quit(1)
		return
	var pairs: Array = []
	for i in range(roles.size()):
		for j in range(i + 1, roles.size()):
			pairs.append([i, j, []])
	for faction in range(8):
		var image := Image.load_from_file(ProjectSettings.globalize_path("res://assets/catalog/faction_%d.png" % faction))
		if image == null or image.get_size() != Vector2i(896, 768):
			printerr("A1 PROBE: review ModelCatalog3D layout (faction %d)" % faction)
			quit(1)
			return
		image.convert(Image.FORMAT_RGBA8)
		var tiles: Array = []
		for i in range(roles.size()):
			var tile := _tile(image, i)
			if tile.get_used_rect().size == Vector2i.ZERO:
				printerr("A1 PROBE: empty tile ", roles[i])
				quit(1)
				return
			tiles.append(tile)
		for pair in pairs:
			pair[2].append(_difference(tiles[pair[0]], tiles[pair[1]]))
	var minimum := TILE*TILE
	print("Pairs with <= 1% of tile pixels differing by >8/255 in every faction")
	for pair in pairs:
		var low := 1 << 30
		var high := 0
		for value in pair[2]:
			low = mini(low, value.y)
			high = maxi(high, value.y)
		minimum = mini(minimum,low)
		if high <= NEAR_LIMIT:
			print(roles[pair[0]], " ", roles[pair[1]], " pixels ", low, " ", high, " of 16384")
	print("Exact matches by faction (0-7)")
	for pair in pairs:
		var exact: Array = []
		for faction in range(8):
			if pair[2][faction] == Vector2i.ZERO:
				exact.append(faction)
		if not exact.is_empty():
			print(roles[pair[0]], " ", roles[pair[1]], " ", exact)
	print("A1 PROBE DONE: ", roles.size(), " roles, ", pairs.size(), " pairs, 8 factions")
	print("Minimum changed pixels: ",minimum)
	quit(1 if minimum <= NEAR_LIMIT and "--require-distinct" in OS.get_cmdline_user_args() else 0)
