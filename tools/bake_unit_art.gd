extends SceneTree

# Makes assets/units/finished: every unit of the game, finished and in a single
# mesh, for scripts/ui/UnitArtShelf.gd. Needs a window (the graphics chip says
# which triangles can be seen):
#   godot --path . --rendering-method gl_compatibility --script tools/bake_unit_art.gd
# UNITS="tank,apc" makes only those; OUT="user://somewhere/" writes elsewhere.
# PRINTS=1 only writes again in each file how the factories make that unit (see
# tools/unit_art_print.gd), for a change of theirs that nobody can see, and how
# far its mesh reaches.
const Bench = preload("res://tools/unit_art_bench.gd")
const Sweep = preload("res://tools/unit_art_sweep.gd")
const Print = preload("res://tools/unit_art_print.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Arsenal = preload("res://scripts/core/ModernArsenal.gd")

func _initialize() -> void:
	_go.call_deferred()

func _go() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("Hace falta una ventana para ver qué triángulos se ven.")
		quit(1)
		return
	var folder: String = OS.get_environment("OUT") if OS.get_environment("OUT") != "" else Bench.Shelf.FOLDER
	DirAccess.make_dir_recursive_absolute(folder)
	var only: Array = Array(OS.get_environment("UNITS").split(",",false))
	var host := Node3D.new()
	root.add_child(host)
	var sweep := Sweep.new()
	root.add_child(sweep)
	await process_frame
	var total := 0
	for role in Roles.ORDER+Arsenal.ORDER:
		if not only.is_empty() and role not in only:
			continue
		if OS.get_environment("PRINTS") == "1":
			var art: Resource = load(folder.path_join(role+".res"))
			art.set_meta("prints",_prints(role))
			art.set_meta("tips",Bench.tips(art.get_meta("mesh"),art.get_meta("parts").size()+1))
			print("HUELLA ",role," ",error_string(ResourceSaver.save(art,folder.path_join(role+".res"),ResourceSaver.FLAG_COMPRESS)))
			continue
		var before := Time.get_ticks_msec()
		var bench := Bench.new(host,role)
		var made := bench.bake()
		if made.is_empty():
			printerr("NO SE PUEDE ",role," ",bench.notes)
			continue
		host.visible = false
		var mesh: ArrayMesh = await bench.solid(made,sweep)
		host.visible = true
		var file := bench.pack(made,mesh)
		if file != null:
			file.set_meta("prints",_prints(role))
		var path := folder.path_join(role+".res")
		if file == null or ResourceSaver.save(file,path,ResourceSaver.FLAG_COMPRESS) != OK:
			printerr("NO SE GUARDA ",role," ",bench.notes)
			continue
		var bytes := FileAccess.get_file_as_bytes(path).size()
		total += bytes
		print("HECHO %-18s %5d KB en %d s  acabados %d pinturas %d dibujos %d  %s" % [role,bytes/1024,(Time.get_ticks_msec()-before)/1000,
			bench._finishes.size(),bench._paints.size(),bench._pictures.size(),bench.notes])
		for model in made["models"]:
			model.free()
		await process_frame
	print("EN TOTAL ",total/1024," KB en ",folder)
	quit()

func _prints(role: String) -> Array:
	var out := []
	for nation in Bench.NATIONS:
		var model: Node3D = Bench.Terrain.finished_model(role,nation)
		out.append(Print.new().of(model))
		model.free()
	return out