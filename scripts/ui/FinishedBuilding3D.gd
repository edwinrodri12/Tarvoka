extends RefCounted

# The approved final buildings in battle (Edwin, 24-dic: "asegúrate de que
# estemos viendo las mejores versiones de todo"), whatever the quality: each one
# is a single mesh, cheaper than the stand-ins it replaces. The meshes are baked
# from the Studio models by tools/bake_battle_buildings.gd; only the colours
# and the crest depend on the nation.
const Style = preload("res://scripts/ui/VisualStyle.gd")
const FOLDER := "res://assets/buildings/finished"
# Each one fills its 2.4 m tile, with a margin; no level goes over it.
const WIDEST := 2.2
const SCALES := {"headquarters":0.156,"city":0.132,"barracks":0.129,"workshop":0.135,"airbase":0.159,"naval_base":0.141}
const FLAG := "tarvoka_finished_building"
# Tiles of a battle scene with one of these buildings.
const CELLS := "finished_building_cells"
# Off, a battle keeps the stand-ins that it had before (for their own tests).
static var enabled := true
# Its ground stands just above the coloured tiles of moves and attacks, which
# used to stain it; the colour shows around it (see BattleRanges3D).
const LIFT := 0.075

static var _meshes: Dictionary = {}
static var _paints: Dictionary = {}

static func path_for(kind: String, level: int) -> String:
	return "%s/%s_%d.res" % [FOLDER,kind,level]

static func mesh_for(kind: String, level: int) -> ArrayMesh:
	var path: String = path_for(kind,level)
	if not _meshes.has(path):
		_meshes[path] = load(path) if SCALES.has(kind) and ResourceLoader.exists(path) else null
	return _meshes[path]

# Damaged looks stay with the stand-ins, which have all five of them.
static func ready(kind: String, level: int, faction: int, damage: int = 0) -> bool:
	return enabled and damage == 0 and faction >= -1 and faction < Style.FACTIONS.size() and mesh_for(kind,level) != null

static func build(kind: String, level: int, faction: int, damage: int = 0) -> MeshInstance3D:
	if not ready(kind,level,faction,damage):
		return null
	var mesh: ArrayMesh = mesh_for(kind,level)
	var model := MeshInstance3D.new()
	model.name = "EdificioFinal_"+kind
	model.mesh = mesh
	var ground: Vector3 = mesh.get_aabb().size
	model.scale = Vector3.ONE*minf(SCALES[kind],WIDEST/maxf(ground.x,ground.z))
	model.set_meta(FLAG,kind)
	var tints: Dictionary = mesh.get_meta("tints",{})
	for surface in tints:
		model.set_surface_override_material(surface,_paint(kind,level,faction,surface,mesh,tints[surface]))
	return model

# Swaps the stand-in of a site for the final building. The site node, its
# place, owner and data stay as they are.
static func dress(site: Node3D, kind: String, level: int, faction: int, damage: int) -> bool:
	if site == null:
		return false
	var model: MeshInstance3D = build(kind,level,faction,damage)
	if model == null:
		return false
	model.scale /= site.scale
	model.position.y = LIFT/site.scale.y
	for part in site.get_children():
		site.remove_child(part)
		part.free()
	site.add_child(model)
	site.set_meta(FLAG,kind)
	return true

# The drone centre is already its approved model: only its ground rises.
static func lift(site: Node3D) -> bool:
	if not enabled:
		return false
	for part in site.get_children():
		if part is Node3D:
			part.position.y += LIFT*2.0/site.scale.y # Its ground is thinner.
	site.set_meta(FLAG,"drone_center")
	return true

static func _paint(kind: String, level: int, faction: int, surface: int, mesh: ArrayMesh, tint: Variant) -> Material:
	var key: String = "%s|%d|%d|%d" % [kind,level,faction,surface]
	if not _paints.has(key):
		var paint: Material = mesh.surface_get_material(surface).duplicate()
		if tint is Array:
			var colours: Array = []
			for nations in tint:
				var colour: Color = nations[faction if faction >= 0 else Style.FACTIONS.size()]
				colours.append(Vector4(colour.r,colour.g,colour.b,1.0))
			colours.resize(32)
			for empty in range(tint.size(),32):
				colours[empty] = Vector4.ONE
			paint.set_shader_parameter("paints",colours)
		elif faction >= 0:
			paint.albedo_texture = Style.emblem_texture(faction)
		else:
			paint.albedo_color = Color("#4a4d49") # Nobody's: the bare plate.
		_paints[key] = paint
	return _paints[key]