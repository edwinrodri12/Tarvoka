extends SceneTree

# Edwin (24-dic): "perdieron mucha calidad los edificios y no son los modelos
# 3d que dejamos definidos al final". In every quality each building of a
# battle must be the approved final one, in the colours of its nation, and
# nobody's colours when the viewer cannot see whose it is.
const Finished = preload("res://scripts/ui/FinishedBuilding3D.gd")
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const FullBoard = preload("res://scripts/ui/FullBoardCamera.gd")
const Ranges = preload("res://scripts/ui/BattleRanges3D.gd")
const City = preload("res://scripts/ui/CivilianCityBattle3D.gd")
const Barracks = preload("res://scripts/ui/InfantryBarracksBattle3D.gd")
const Headquarters = preload("res://scripts/ui/HeadquartersBattle3D.gd")
const Templates = preload("res://scripts/ui/UnitModelTemplateCache.gd")
# What a stand-in says about its own pieces, which a finished building has not.
const OWN_PIECES := ["actual_3d_meshes","city_drawable_count","city_mesh_count","city_version","static_mesh_batches",
	"static_meshes_merged","removed_render_meshes","visual_massing","hq_art_family","native_curved_arches","hq_material_surfaces","hq_visual_quality","hq_native_geometry"]
const PIECES := {"headquarters":30000,"city":3000,"barracks":2000,"workshop":5000,"airbase":8000,"naval_base":50000}

var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("finished buildings: "+label)

func _site(scene: Node3D, cell: Vector2i) -> Node3D:
	for node in scene.get_children():
		if node.has_meta("kind") and node.get_meta("battle_cell",null) == cell:
			return node
	return null

# A battle dresses a bare node instead of making the whole stand-in to throw it
# away: nobody may notice the difference.
func _dressed_the_same(whole: Node3D, light: Node3D, kind: String, label: String) -> void:
	_check(whole != null and light != null and light.get_child_count() == 0,label+": nothing made beforehand")
	if whole == null or light == null:
		return
	for model in [whole,light]:
		_check(Terrain._finish_site(model,kind),label+": dressed")
	_check(whole.name == light.name and whole.transform == light.transform and whole.visible == light.visible,label+": same name and place")
	_check(whole.get_child_count() == 1 and light.get_child_count() == 1,label+": the building and nothing else")
	var one: MeshInstance3D = whole.get_child(0)
	var other: MeshInstance3D = light.get_child(0)
	_check(one.mesh == other.mesh and one.transform.is_equal_approx(other.transform) and one.name == other.name,label+": same building")
	for surface in one.mesh.get_surface_count():
		_check(one.get_active_material(surface) == other.get_active_material(surface),label+": same colours")
	for mark in whole.get_meta_list():
		if str(mark) not in OWN_PIECES:
			_check(light.has_meta(mark) and light.get_meta(mark) == whole.get_meta(mark),"%s: says %s" % [label,mark])
	for mark in light.get_meta_list():
		_check(whole.has_meta(mark),"%s: invents %s" % [label,mark])
	whole.free()
	light.free()

func _bare_ones(state: Dictionary) -> void:
	var capitals := 0
	for level in [1,2,3]:
		for owner in [-1,0,1]:
			for site in state["economy"]["sites"]:
				site = site.duplicate(true)
				site["visual_level"] = level
				var label := "%s %d of %d" % [site["kind"],level,owner]
				if site["kind"] == "city":
					var whole: Node3D = Headquarters.build_site(state,site,owner)
					if whole != null:
						capitals += 1
						_dressed_the_same(whole,Headquarters.build_site(state,site,owner,true,true),"headquarters","headquarters, "+label)
					for lod in [0,2]:
						_dressed_the_same(City.build_site(state,site,owner,lod),City.build_site(state,site,owner,lod,true),"city",label)
				elif site["kind"] == "factory":
					_dressed_the_same(Barracks.build_site(state,site,owner),Barracks.build_site(state,site,owner,true),"barracks",label)
	_check(capitals >= 6,"both capitals were compared (%d)" % capitals)
	# Without its final building there is still a stand-in, whoever asks.
	var hurt: Dictionary = state["economy"]["sites"].filter(func(site): return site["kind"] == "factory")[0].duplicate(true)
	hurt["visual_damage_stage"] = 2
	var damaged: Node3D = Barracks.build_site(state,hurt,0,true)
	_check(damaged != null and damaged.get_child_count() > 0,"a damaged building is a whole stand-in")
	damaged.free()

func _run() -> void:
	for kind in Finished.SCALES:
		for level in [1,2,3]:
			var label := "%s %d" % [kind,level]
			var blue: MeshInstance3D = Finished.build(kind,level,0)
			var red: MeshInstance3D = Finished.build(kind,level,1)
			var nobody: MeshInstance3D = Finished.build(kind,level,-1)
			_check(blue != null and red != null and nobody != null,label+": exists")
			if blue == null or red == null or nobody == null:
				continue
			_check(blue.mesh == red.mesh,label+": one mesh for every nation")
			_check(blue.mesh.get_faces().size()/3 >= PIECES[kind],label+": keeps the detail of the final model")
			_check(blue.mesh.get_surface_count() <= 8,label+": few draw calls")
			var width: float = blue.mesh.get_aabb().size.x*blue.scale.x
			_check(width > 1.6 and width <= 2.3,label+": fits its tile (%.2f)" % width)
			var painted := 0
			for surface in range(blue.mesh.get_surface_count()):
				_check(blue.get_active_material(surface) != null,label+": every surface has a material")
				if blue.get_active_material(surface) != red.get_active_material(surface):
					painted += 1
					_check(nobody.get_active_material(surface) != blue.get_active_material(surface),label+": no colours when it is nobody's")
			_check(painted > 0,label+": shows its nation")
			for model in [blue,red,nobody]:
				model.free()
		_check(Finished.build(kind,1,0,2) == null,kind+": damaged looks stay with the older models")
	_check(Finished.build("relay",1,0) == null and Finished.build("city",1,99) == null,"nothing invented")

	var main: Control = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var board = main.board
	board.autosave_enabled = false
	board.new_game(0,false,true,false,false,true,true,0,7,Vector2i(16,12))
	var state: Dictionary = board.state.duplicate(true)
	_bare_ones(state)
	Templates.clear()
	var final: Node3D = Terrain.build(state,"",0,false,false,false,false,false,true)
	var light: Node3D = Terrain.build(state,"",0,false,false,false,false,false,false)
	root.add_child(final)
	root.add_child(light)
	var seen := 0
	for site in state["economy"]["sites"]:
		var node: Node3D = _site(final,site["pos"])
		if node == null:
			continue
		seen += 1
		var kind: String = site["kind"]
		for scene in [final,light]:
			node = _site(scene,site["pos"])
			_check(node.has_meta(Finished.FLAG),kind+": final model in battle")
			if kind != "drone_center":
				_check(node.get_child_count() == 1,kind+": nothing left of the stand-in")
			_check(scene.get_meta(Finished.CELLS,{}).has(site["pos"]),kind+": its tile is known")
		_check(_site(final,site["pos"]).transform == _site(light,site["pos"]).transform,kind+": the same with battery saver")
	_check(seen >= 6,"the base is in the scene (%d)" % seen)
	_check(not Templates._templates.keys().any(func(key): return str(key).begins_with("site_city|") or str(key).begins_with("site_barracks|") or str(key).begins_with("site_hq|")),
		"no stand-in was made for them")
	_check(light.find_children("*LOD_Camara","",true,false).is_empty(),"nobody changes them with the distance")
	# The other headquarters, in the fog, says nothing about its owner.
	for node in final.get_children():
		if node.has_meta(Finished.FLAG) and int(node.get_meta("owner_public",-1)) < 0:
			_check(int(node.get_meta("visual_faction",-1)) in [-1,7],"unknown owner, neutral colours")
	# Full screen lowers the units, not the fronts of the buildings.
	var city: Node3D = _site(final,state["economy"]["sites"][0]["pos"])
	var tall: float = (city.global_transform.basis*Vector3.UP).length()
	FullBoard.apply(final,true)
	_check(is_equal_approx((city.global_transform.basis*Vector3.UP).length()/tall,FullBoard.BUILDING_RELIEF),"full screen keeps the fronts")
	FullBoard.apply(final,false)
	_check(is_equal_approx((city.global_transform.basis*Vector3.UP).length(),tall),"and leaving it restores them")
	# The colour of a move goes around the building, stronger; not over it.
	var paint := Node3D.new()
	final.add_child(paint)
	var cells: Array[Vector2i] = [state["economy"]["sites"][0]["pos"]]
	Ranges.paint(paint,cells,final.get_meta("public_cells"),final,Ranges.MOVEMENT,"Prueba")
	var tint: Color = (paint.get_child(0).mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_COLOR][0]
	_check(tint.a > Ranges.MOVEMENT.a*2.0,"stronger colour around a building")
	final.free()
	light.free()
	main.free()
	print("%s finished buildings: %d checks, %d failures" % ["PASS" if failures == 0 else "FAIL",checks,failures])
	quit(1 if failures else 0)