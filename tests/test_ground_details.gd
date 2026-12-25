extends SceneTree

# What stands on a road stands on its asphalt and not in it, the shadow of an
# aircraft is seen there as well, and the drawing of the sea has no seams.
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const Finish = preload("res://scripts/ui/TerrainSurfaceFinish3D.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
var checks := 0
var failures := 0

func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL "+what)

func _initialize() -> void:
	_go.call_deferred()

# The lowest point of what is seen of a unit, but its own shadow.
static func _lowest(node: Node3D, up: Transform3D = Transform3D.IDENTITY) -> float:
	var low := INF
	if not node.visible or str(node.name) == "SombraAereaEnCasilla":
		return low
	var here: Transform3D = up*node.transform
	if node is MeshInstance3D and node.mesh != null and node.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
		var box: AABB = node.mesh.get_aabb()
		for i in range(8):
			low = minf(low,(here*box.get_endpoint(i)).y)
	for child in node.get_children():
		if child is Node3D:
			low = minf(low,_lowest(child,here))
	return low

func _go() -> void:
	for role in ["line","bulwark","infantry_sniper","infantry_medic","tank","apc","spg","mlrs","sam","attack_heli","fighter","uav_recon"]:
		var depths := []
		for road in [false,true]:
			var map := []
			for y in range(8):
				var row := []
				row.resize(10)
				row.fill("road" if road and y == 3 else "plain")
				map.append(row)
			var scene: Node3D = Terrain.build({"units":[Roles.make_unit("a",0,Vector2i(4,3),role)],"terrain":map,"faction":0},"",0,false,false,false,false,false,true)
			root.add_child(scene)
			var cells: Dictionary = scene.get_meta("public_cells")
			var floor: float = Terrain.height_at(cells,Vector2i(4,3))+(Terrain.ROAD_LIFT if road else 0.0)
			var model := scene.get_node_or_null("Unidad3D_a") as Node3D
			_check(is_equal_approx(Terrain.model_surface_y(cells,Vector2i(4,3)),floor),"%s the ground of its tile" % role)
			depths.append(_lowest(model)-floor)
			var shade := model.get_node_or_null("SombraAereaEnCasilla") as Node3D
			if shade != null:
				var at: float = (model.transform*shade.transform).origin.y
				_check(at > floor+0.01 and at < floor+0.15,"%s its shadow lies on the ground: %.3f" % [role,at-floor])
			scene.free()
		_check(absf(depths[0]-depths[1]) < 0.03,"%s stands on asphalt as on grass: %.3f and %.3f" % [role,depths[1],depths[0]])
		print("%s %.3f %.3f" % [role,depths[0],depths[1]])
	_sea()
	print("PASS ground details: %d checks" % checks if failures == 0 else "FAIL ground details: %d of %d" % [failures,checks])
	quit(0 if failures == 0 else 1)

# Side by side, nobody can tell where one copy of the drawing ends.
func _sea() -> void:
	for sharp in [false,true]:
		var picture: Image = (Finish.texture("water",sharp) as ImageTexture).get_image()
		picture.convert(Image.FORMAT_L8)
		var side: int = picture.get_width()
		for upright in [false,true]:
			var steps := []
			for i in range(side):
				var gap := 0.0
				for k in range(side):
					var a := Vector2i(i,k) if upright else Vector2i(k,i)
					var b := Vector2i((i+1)%side,k) if upright else Vector2i(k,(i+1)%side)
					gap += absf(picture.get_pixelv(a).r-picture.get_pixelv(b).r)
				steps.append(gap/side)
			var seam: float = steps.pop_back()
			_check(seam <= steps.max()*1.05,"the sea meets itself: %.4f, and %.4f inside" % [seam,steps.max()])
