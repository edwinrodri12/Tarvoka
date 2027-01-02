extends SceneTree

# Bakes the approved final buildings of the Art Studio (DECISIONS.md, 2-dic)
# into light meshes for the battle. The Studio models are built from up to
# 1200 separate pieces and take most of a second each; the baked ones load at
# once and draw in one to six calls. Every solid piece shares one material
# (finished_building.gdshader): colour, finish and light travel in the
# vertices. Shapes, finishes and colours are the Studio's.
#
#   godot --path . --script res://tools/bake_battle_buildings.gd
#
# Needs a real renderer (not --headless): some textures live in the GPU.
const Finished = preload("res://scripts/ui/FinishedBuilding3D.gd")
const Style = preload("res://scripts/ui/VisualStyle.gd")
const AIRBASE := ["AirbaseHangarV2","AirbaseExteriorV6","AirbaseMaterialsV7","AirbaseFinishV8","AirbaseDetailV9",
	"AirbaseStructureV10","AirbaseTrussesV11","AirbaseFractureV12"]
const NAVAL := ["NavalBaseDetailV2","NavalBaseBerthsV3","NavalMarineFinishV4","NavalYardSignalsV5",
	"NavalNightReadabilityV6","NavalBoardingDetailV7","NavalFendersV8","NavalSculptedFendersV9",
	"NavalMooringAlignmentV10","NavalContactFinishV11","NavalFinalContactV12","NavalInspectionV13"]

# Those with a finish of their own for a building nobody owns.
const OWN_NEUTRAL := ["city","barracks","workshop"]
const BUILDING := preload("res://assets/shaders/finished_building.gdshader")
const NEUTRAL := Color("#a9ada5")
const LAYER_SIDE := 128

var _noise := FastNoiseLite.new()
var _paints: Array = []
var _layers: Dictionary = {}
var _albedos: Array[Image] = []
var _bumps: Array[Image] = []

func _initialize() -> void:
	call_deferred("_run")

func _script(file: String) -> GDScript:
	return load("res://scripts/ui/%s.gd" % file)

func _chain(base: String, steps: Array, level: int, faction: int) -> Node3D:
	var model: Node3D = _script(base).build(level,faction,0)
	for step in steps:
		if not _script(step).apply(model,level,faction,0):
			push_error("%s refused level %d" % [step,level])
	return model

func _build(kind: String, level: int, faction: int) -> Node3D:
	match kind:
		"city": return _script("CivilianCityBattle3D").build(level,faction,0,0)
		"barracks": return _script("InfantryBarracksBattle3D").build(level,faction if faction >= 0 else 7,0)
		"headquarters": return _script("Headquarters3D").build(level,faction,"operativo")
		"workshop": return _script("ArmoredWorkshop3DV2").build(level,faction,0)
		"naval_base": return _chain("NavalBase3DV1",NAVAL,level,faction)
	var airbase: Node3D = _chain("Airbase3DV1",AIRBASE,level,faction)
	airbase.add_child(_script("AirbaseDoorRigV2").build(0))
	return airbase

# Every drawn piece: mesh, transform in the model and material.
func _pieces(model: Node3D) -> Array:
	var result: Array = []
	for node in model.find_children("*","GeometryInstance3D",true,false):
		if not node.is_visible_in_tree():
			continue
		var frame: Transform3D = model.global_transform.affine_inverse()*node.global_transform
		if node is MeshInstance3D and node.mesh != null:
			for surface in range(node.mesh.get_surface_count()):
				result.append([node.mesh,surface,frame,node.get_active_material(surface)])
		elif node is MultiMeshInstance3D and node.multimesh != null:
			for index in range(node.multimesh.instance_count):
				for surface in range(node.multimesh.mesh.get_surface_count()):
					var material: Material = node.material_override
					if material == null:
						material = node.multimesh.mesh.surface_get_material(surface)
					result.append([node.multimesh.mesh,surface,frame*node.multimesh.get_instance_transform(index),material])
		else:
			push_error("Not baked: "+node.get_class())
	return result

func _texture_key(texture: Texture2D) -> String:
	if texture == null:
		return ""
	return texture.get_image().get_data().hex_encode().md5_text()

func _is_crest(material: Material) -> bool:
	return material is StandardMaterial3D and material.albedo_texture != null and material.albedo_texture.get_size() == Vector2(160,160)

# The marine finishes are world-space noise at Studio scale: costly per pixel
# and wrong at board scale. The same formula per vertex.
func _shader_colour(material: ShaderMaterial, at: Vector3) -> Color:
	var porous: float = clampf(_noise.get_noise_3dv(at*1.58)*0.5+0.5,0.0,1.0)
	if material.shader.resource_path.ends_with("naval_rubber_pbr_v9.gdshader"):
		var base: Color = _uniform(material,"rubber_base",Color(0.115,0.161,0.181))
		var damp: Color = _uniform(material,"wet_rubber",Color(0.072,0.115,0.132))
		return _scaled(base,0.88+porous*0.23).lerp(damp,(1.0-smoothstep(0.07,0.53,at.y))*0.36)
	var band: float = 1.0-smoothstep(0.10,0.72,absf(at.y-float(_uniform(material,"tide_height",0.20))))
	var wetness: float = clampf(band*float(_uniform(material,"salt_level",0.42))*(0.78+porous*0.34),0.0,1.0)
	var oxidation: float = smoothstep(0.62,0.84,porous)*float(_uniform(material,"marine_wear",0.28))*(0.65+band*0.5)
	var dry: Color = _scaled(_uniform(material,"base_color",Color(0.52,0.60,0.62)),0.80+0.36*porous)
	var wet: Color = dry.lerp(_uniform(material,"wet_color",Color(0.18,0.28,0.31)),wetness*0.82)
	return wet.lerp(_uniform(material,"weather_color",Color(0.43,0.31,0.25)),oxidation)

func _uniform(material: ShaderMaterial, name: String, fallback: Variant) -> Variant:
	var value: Variant = material.get_shader_parameter(name)
	return fallback if value == null else value

func _scaled(colour: Color, amount: float) -> Color:
	return Color(colour.r*amount,colour.g*amount,colour.b*amount,colour.a)

func _colours(sets: Array, index: int, property: String) -> PackedColorArray:
	var result := PackedColorArray()
	for pieces in sets:
		var material: Material = pieces[index][3]
		result.append(material.get(property) if material is StandardMaterial3D else Color.WHITE)
	if result.size() == Style.FACTIONS.size():
		result.append(_neutral(result) if _varies(result) else result[0])
	return result

# Same light as the nation colours, without any of them.
func _neutral(colours: PackedColorArray) -> Color:
	var light := 0.0
	for colour in colours:
		light += colour.get_luminance()/colours.size()
	var grey: Color = NEUTRAL*(light/NEUTRAL.get_luminance())
	return Color(minf(grey.r,1.0),minf(grey.g,1.0),minf(grey.b,1.0),colours[0].a)

func _varies(colours: PackedColorArray) -> bool:
	for colour in colours:
		if not colour.is_equal_approx(colours[0]):
			return true
	return false

# Place of a colour in the shared list, counted from 1.
func _paint(colours: PackedColorArray) -> int:
	var place: int = _paints.find(colours)
	if place < 0:
		_paints.append(colours)
		place = _paints.size()-1
	assert(_paints.size() <= 32)
	return place+1

func _layer(material: StandardMaterial3D) -> int:
	if material == null or (material.albedo_texture == null and material.normal_texture == null):
		return 0
	var key: String = "%s|%s|%.2f" % [_texture_key(material.albedo_texture),_texture_key(material.normal_texture),material.normal_scale]
	if not _layers.has(key):
		_layers[key] = _albedos.size()
		_albedos.append(_square(material.albedo_texture,Color.WHITE))
		var bump: Image = _square(material.normal_texture,Color(0.5,0.5,1.0))
		for y in range(LAYER_SIDE):
			for x in range(LAYER_SIDE):
				var at: Color = bump.get_pixel(x,y)
				bump.set_pixel(x,y,Color(clampf(0.5+(at.r-0.5)*material.normal_scale,0.0,1.0),clampf(0.5+(at.g-0.5)*material.normal_scale,0.0,1.0),1.0))
		bump.generate_mipmaps()
		_bumps.append(bump)
	return _layers[key]

func _square(texture: Texture2D, blank: Color) -> Image:
	var image := Image.create(LAYER_SIDE,LAYER_SIDE,false,Image.FORMAT_RGB8)
	image.fill(blank)
	if texture != null:
		image = texture.get_image().duplicate()
		if image.is_compressed():
			image.decompress()
		image.clear_mipmaps()
		image.convert(Image.FORMAT_RGB8)
		image.resize(LAYER_SIDE,LAYER_SIDE,Image.INTERPOLATE_LANCZOS)
	image.generate_mipmaps()
	return image

func _bake(kind: String, level: int) -> void:
	_paints = []
	_layers = {}
	_albedos = [_square(null,Color.WHITE)]
	_bumps = [_square(null,Color(0.5,0.5,1.0))]
	var sets: Array = []
	for faction in range(Style.FACTIONS.size()+(1 if kind in OWN_NEUTRAL else 0)):
		var model: Node3D = _build(kind,level,faction if faction < Style.FACTIONS.size() else -1)
		root.add_child(model)
		sets.append(_pieces(model))
		model.visible = false
	for pieces in sets:
		if pieces.size() != sets[0].size():
			push_error("%s %d: a nation has other pieces" % [kind,level])
			quit(1)
			return
	var groups: Dictionary = {}
	var order: Array = []
	for index in range(sets[0].size()):
		var piece: Array = sets[0][index]
		var source: Material = piece[3]
		var shader := source as ShaderMaterial
		var plain := source as StandardMaterial3D
		var key: Array = ["solid"]
		if shader != null and (shader.shader.resource_path.contains("water") or shader.shader.resource_path.contains("foam")):
			key = ["shader",shader.shader.resource_path]
			for uniform in shader.shader.get_shader_uniform_list():
				key.append(shader.get_shader_parameter(uniform["name"]))
		elif shader != null and not shader.shader.resource_path.contains("naval_"):
			push_error("Unknown finish: "+shader.shader.resource_path)
		elif _is_crest(source):
			key = ["crest"]
		elif plain != null and plain.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			key = ["glass",plain.transparency,_texture_key(plain.albedo_texture),snappedf(plain.metallic,0.2),snappedf(plain.roughness,0.2),plain.cull_mode,
				plain.emission_enabled]
			if plain.emission_enabled:
				key.append_array([_colours(sets,index,"emission"),plain.emission_energy_multiplier])
		if not groups.has(key):
			groups[key] = {"tool":SurfaceTool.new(),"source":source,"key":key}
			groups[key]["tool"].begin(Mesh.PRIMITIVE_TRIANGLES)
			if key[0] == "solid":
				groups[key]["tool"].set_custom_format(0,SurfaceTool.CUSTOM_RGBA_FLOAT)
			order.append(key)
		_add_piece(groups[key]["tool"],piece,key[0],_colours(sets,index,"albedo_color"),
			_colours(sets,index,"emission") if plain != null and plain.emission_enabled else PackedColorArray())
	var mesh := ArrayMesh.new()
	var tints: Dictionary = {}
	for key in order:
		var tool: SurfaceTool = groups[key]["tool"]
		tool.index()
		tool.optimize_indices_for_cache()
		if key[0] == "solid":
			tints[mesh.get_surface_count()] = _paints
		elif key[0] == "crest":
			tints[mesh.get_surface_count()] = "crest"
		tool.set_material(_final_material(groups[key]))
		mesh = tool.commit(mesh,Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES if key[0] == "solid" else 0)
	mesh.set_meta("tints",tints)
	mesh.set_meta("source",kind)
	var path: String = Finished.path_for(kind,level)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	assert(ResourceSaver.save(mesh,path,ResourceSaver.FLAG_COMPRESS) == OK)
	var file := FileAccess.open(path,FileAccess.READ)
	print("BAKED %s %d: %d pieces -> %d surfaces, %d paints, %d layers, %d triangles, %d KB" % [kind,level,sets[0].size(),
		mesh.get_surface_count(),_paints.size(),_albedos.size(),mesh.get_faces().size()/3,file.get_length()/1024])
	for child in root.get_children():
		child.queue_free()

func _add_piece(tool: SurfaceTool, piece: Array, group: String, albedo: PackedColorArray, glow: PackedColorArray) -> void:
	var plain := piece[3] as StandardMaterial3D
	var shader := piece[3] as ShaderMaterial if group == "solid" else null
	var source: Mesh = piece[0]
	var layer: int = _layer(plain) if group == "solid" else 0
	var arrays: Array = source.surface_get_arrays(piece[1])
	if layer > 0 and arrays[Mesh.ARRAY_TANGENT] == null and arrays[Mesh.ARRAY_TEX_UV] != null and arrays[Mesh.ARRAY_NORMAL] != null:
		var helper := SurfaceTool.new()
		helper.create_from(source,piece[1])
		helper.generate_tangents()
		arrays = helper.commit_to_arrays()
	var frame: Transform3D = piece[2]
	var turned: Basis = frame.basis.inverse().transposed()
	var mirrored: bool = frame.basis.determinant() < 0.0
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: Variant = arrays[Mesh.ARRAY_NORMAL]
	var uvs: Variant = arrays[Mesh.ARRAY_TEX_UV]
	var own: Variant = arrays[Mesh.ARRAY_COLOR]
	var tangents: Variant = arrays[Mesh.ARRAY_TANGENT]
	var corners: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(points.size()))
	var spread := Vector2(plain.uv1_scale.x,plain.uv1_scale.y) if plain != null else Vector2.ONE
	var tinted: bool = group == "solid" and _varies(albedo)
	var finish := Color(0.1,0.75,0.5,0.0) if shader != null else Color(0.0,0.8,0.5,0.0)
	if plain != null:
		finish = Color(plain.metallic,plain.roughness,plain.metallic_specular,clampf(plain.emission_energy_multiplier/8.0,0.0,1.0))
	var packed := Color(_pair(roundi(finish.r*255.0),roundi(finish.g*255.0)),_pair(roundi(finish.b*255.0),roundi(finish.a*255.0)),
		_pair(_paint(albedo) if tinted else 0,_paint(glow) if group == "solid" and not glow.is_empty() else 0),
		_pair(layer,1 if plain != null and plain.cull_mode != BaseMaterial3D.CULL_BACK else 0))
	for corner in range(0,corners.size(),3):
		var face: Array = [corners[corner],corners[corner+2],corners[corner+1]] if mirrored else [corners[corner],corners[corner+1],corners[corner+2]]
		for point in face:
			var at: Vector3 = frame*points[point]
			var paint: Color = Color.WHITE if tinted or plain == null else albedo[0]
			if shader != null:
				paint = _shader_colour(shader,at)
			elif own != null and plain != null and plain.vertex_color_use_as_albedo:
				paint *= own[point]
			var normal: Vector3 = (turned*normals[point]).normalized() if normals != null else Vector3.UP
			tool.set_color(paint)
			tool.set_uv(uvs[point]*spread if uvs != null else Vector2.ZERO)
			tool.set_normal(normal)
			if group == "solid":
				var along: Vector3 = normal.cross(Vector3.RIGHT if absf(normal.x) < 0.8 else Vector3.UP).normalized()
				var side := 1.0
				if layer > 0 and tangents != null:
					var given := Vector3(tangents[point*4],tangents[point*4+1],tangents[point*4+2])
					var moved: Vector3 = (frame.basis*given).slide(normal)
					if moved.is_finite() and moved.length() > 0.0001:
						along = moved.normalized()
						side = tangents[point*4+3]*(-1.0 if mirrored else 1.0)
				tool.set_tangent(Plane(along,side))
				tool.set_custom(0,packed)
			tool.add_vertex(at)

func _pair(low: int, high: int) -> float:
	return float(clampi(low,0,255)+clampi(high,0,255)*256)

func _final_material(group: Dictionary) -> Material:
	var key: Array = group["key"]
	if key[0] == "shader":
		return group["source"].duplicate()
	if key[0] == "solid":
		var solid := ShaderMaterial.new()
		solid.shader = BUILDING
		for pair in [["surfaces",_albedos],["bumps",_bumps]]:
			var layers := Texture2DArray.new()
			layers.create_from_images(pair[1])
			solid.set_shader_parameter(pair[0],layers)
		return solid
	var source := group["source"] as StandardMaterial3D
	var result := StandardMaterial3D.new()
	result.vertex_color_use_as_albedo = true
	result.vertex_color_is_srgb = true
	result.cull_mode = source.cull_mode
	if key[0] == "crest":
		result.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		return result
	result.transparency = source.transparency
	result.metallic = source.metallic
	result.roughness = source.roughness
	result.metallic_specular = source.metallic_specular
	if source.albedo_texture != null:
		var image: Image = source.albedo_texture.get_image()
		if not image.has_mipmaps():
			image.generate_mipmaps()
		result.albedo_texture = ImageTexture.create_from_image(image)
	if source.emission_enabled:
		result.emission_enabled = true
		result.emission = source.emission
		result.emission_energy_multiplier = source.emission_energy_multiplier
	return result

func _run() -> void:
	_noise.noise_type = FastNoiseLite.TYPE_VALUE
	_noise.frequency = 1.0
	_noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	for kind in Finished.SCALES:
		for level in [1,2,3]:
			_bake(kind,level)
			await process_frame
	print("PASS baked buildings")
	quit()