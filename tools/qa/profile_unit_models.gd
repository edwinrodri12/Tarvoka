extends SceneTree

# R1/A1 instrumentation: CPU build time, node count and draw-relevant mesh
# instances per tactical role model. Headless numbers exclude GPU cost.
# godot --headless --script tools/qa/profile_unit_models.gd [-- --level 8]
const Models = preload("res://scripts/ui/UnitModels3D.gd")
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const Arsenal = preload("res://scripts/core/ModernArsenal.gd")

func _initialize() -> void:
	var level := 8
	var argv := OS.get_cmdline_user_args()
	for i in range(argv.size() - 1):
		if argv[i] == "--level":
			level = int(argv[i + 1])
	var roles: Array = ["line","scout","bulwark","piercer","artillery","assault","engineer","apc","ifv","tank","spg","mlrs","mobile_aa","sam","ew","logistics","uav_recon","fpv","loitering","ucav","attack_heli","transport_heli","fighter","bomber","patrol","missile_boat","corvette","frigate","destroyer","submarine","landing_ship","usv"]
	var rows: Array = []
	for role in roles:
		var art: String = Terrain.tactical_art_role(role)
		if not Models.supports(art):
			print("%-15s unsupported art=%s" % [role, art])
			continue
		# Warm one build (static caches), then time three.
		var warm: Node3D = Models.build(art, 0, true, level)
		if warm != null:
			warm.free()
		var best := 1 << 60
		var nodes := 0
		var meshes := 0
		for i in range(3):
			var t := Time.get_ticks_usec()
			var model: Node3D = Models.build(art, i % 2, true, level)
			var dt := Time.get_ticks_usec() - t
			best = mini(best, dt)
			if model != null:
				var counts := _count(model)
				nodes = counts.x
				meshes = counts.y
				model.free()
		# Cost of cloning an already built model (shares mesh resources).
		var source: Node3D = Models.build(art, 0, true, level)
		var clone_best := 1 << 60
		if source != null:
			for i in range(3):
				var t2 := Time.get_ticks_usec()
				var copy: Node = source.duplicate()
				clone_best = mini(clone_best, Time.get_ticks_usec() - t2)
				copy.free()
			source.free()
		rows.append([role, art, best, nodes, meshes, clone_best])
	rows.sort_custom(func(a, b): return a[2] > b[2])
	for r in rows:
		print("%-15s art=%-12s build=%7.2f ms clone=%7.2f ms nodes=%5d mesh_instances=%5d" % [r[0], r[1], r[2] / 1000.0, r[5] / 1000.0, r[3], r[4]])
	print("DONE profile_unit_models level=", level)
	quit(0)

func _count(node: Node) -> Vector2i:
	var total := Vector2i(1, 1 if (node is MeshInstance3D or node is MultiMeshInstance3D) else 0)
	for child in node.get_children():
		total += _count(child)
	return total
