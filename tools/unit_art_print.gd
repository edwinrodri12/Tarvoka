extends RefCounted

# Numbers that tell whether the factories still make a unit as it was when its
# file was baked: what each piece measures, where it is and how it is painted,
# added up with weights into a few sums. Sums and not a hash, so that the last
# decimals of another processor do not matter.
const SUMS := 32
const SAMPLES := 9
const PICTURES := ["albedo_texture","roughness_texture","metallic_texture","normal_texture"]
const PAINT := ["metallic","roughness","metallic_specular","normal_scale","clearcoat","clearcoat_roughness","cull_mode","transparency"]

var _known := {}

func of(model: Node) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	out.resize(SUMS)
	var nodes := [model]
	var n := 0
	while not nodes.is_empty():
		var node: Node = nodes.pop_back()
		nodes.append_array(node.get_children())
		n += 1
		var says := PackedFloat64Array([1.0])
		if node is Node3D and node != model:
			says.append(1.0 if node.visible else 0.0)
			for v in [node.transform.origin,node.transform.basis.x,node.transform.basis.y,node.transform.basis.z]:
				says.append_array([v.x,v.y,v.z])
		if node is GeometryInstance3D:
			says.append(float(node.cast_shadow))
			var mesh: Mesh = null
			if node is MeshInstance3D:
				mesh = node.mesh
			elif node is MultiMeshInstance3D and node.multimesh != null:
				mesh = node.multimesh.mesh
				says.append(float(node.multimesh.instance_count))
			if mesh != null:
				says.append_array(_shape(mesh))
				for s in mesh.get_surface_count():
					var coat: Material = node.material_override
					if coat == null and node is MeshInstance3D:
						coat = node.get_surface_override_material(s)
					says.append_array(_paint(coat if coat != null else mesh.surface_get_material(s)))
		var sum := 0.0
		for i in says.size():
			sum += says[i]*(0.5+fposmod((i+1)*0.6180339887+n*0.7548776662,1.0))
		out[n%SUMS] += sum
	out[0] += n
	return out

# The first sum that is not the same, or -1.
static func differs(a: PackedFloat64Array, b: PackedFloat64Array) -> int:
	if a.size() != b.size():
		return 0
	for i in a.size():
		if absf(a[i]-b[i]) > 0.004+absf(a[i])*0.00001:
			return i
	return -1

func _shape(mesh: Mesh) -> PackedFloat64Array:
	if _known.has(mesh):
		return _known[mesh]
	var out := PackedFloat64Array()
	for s in mesh.get_surface_count():
		var arrays: Array = mesh.get_mesh_arrays() if mesh is PrimitiveMesh else mesh.surface_get_arrays(s)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: Variant = arrays[Mesh.ARRAY_NORMAL]
		var colours: Variant = arrays[Mesh.ARRAY_COLOR]
		var corners: Variant = arrays[Mesh.ARRAY_INDEX]
		out.append_array([points.size()*0.01,(corners.size() if corners != null else 0)*0.01])
		for i in SAMPLES:
			var v: int = (points.size()-1)*i/(SAMPLES-1)
			out.append_array([points[v].x,points[v].y,points[v].z])
			if normals != null:
				out.append_array([normals[v].x*0.1,normals[v].y*0.1,normals[v].z*0.1])
			if colours != null:
				out.append_array([colours[v].r,colours[v].g,colours[v].b,colours[v].a])
	if mesh is PrimitiveMesh:
		out.append(1.0 if mesh.flip_faces else 0.0)
	_known[mesh] = out
	return out

func _paint(coat: Material) -> PackedFloat64Array:
	if coat == null:
		return PackedFloat64Array()
	if _known.has(coat):
		return _known[coat]
	var out := PackedFloat64Array([1.0])
	if coat is StandardMaterial3D:
		out.append_array([coat.albedo_color.r,coat.albedo_color.g,coat.albedo_color.b,coat.albedo_color.a])
		for property in PAINT:
			out.append(float(coat.get(property)))
		if coat.emission_enabled:
			out.append_array([coat.emission.r,coat.emission.g,coat.emission.b,coat.emission_energy_multiplier])
		for property in PICTURES:
			if coat.get(property) != null:
				out.append_array(_picture(coat.get(property)))
	_known[coat] = out
	return out

func _picture(texture: Texture2D) -> PackedFloat64Array:
	if _known.has(texture):
		return _known[texture]
	var out := PackedFloat64Array()
	var image := texture.get_image()
	if image != null:
		if image.is_compressed():
			image.decompress()
		out.append_array([image.get_width()*0.01,image.get_height()*0.01])
		for i in SAMPLES:
			var c := image.get_pixel((image.get_width()-1)*i/(SAMPLES-1),(image.get_height()-1)*(i*4%SAMPLES)/(SAMPLES-1))
			# One tone of 255 more or less is another processor, not another picture.
			out.append_array([c.r*0.2,c.g*0.2,c.b*0.2])
	_known[texture] = out
	return out