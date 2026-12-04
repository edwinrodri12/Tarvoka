extends RefCounted
class_name TarvokaLogisticStudioCanteenReview

# Isolated candidate: never called by the published Studio or tactical factory.
# Geometry source: InfantryVariantsV4.gd at ac0bb3598d73c032a444290dde6702d4151ea0c4
# (blob 45ef0f523b4930940760cf47ca182f3c91808dfe).
# The V94.5 pack, V93 medical snapshot and V97 sniper remain unmodified.
const Pack = preload("res://scripts/ui/LogisticStudioPackReview.gd")
const Kit = preload("res://scripts/ui/MedicStudioKitReview.gd")
const Sculpt = preload("res://scripts/ui/MedicStudioSculptReview.gd")
const Rig = preload("res://scripts/ui/InfantryFamilyV1.gd")
const PREVIEW_FLAG := "tarvoka_logistic_studio_preview_v94"

# Only accept a disposable clean V94.5 review instance. A failed finish
# must be discarded by the caller, never substituted for a published model.
static func apply_candidate(model: Node3D)->bool:
    if model==null or not bool(model.get_meta(PREVIEW_FLAG,false)) or str(model.get_meta("tarvoka_infantry_role",""))!="infantry_logistic" or Rig.damage_stage(model)!=0:
        return false
    if model.has_meta(LOGISTIC_CANTEEN_V95) or not Pack.logistic_pack_visible_v94(model):
        return false
    var bottles: Array[MeshInstance3D]=[]
    for side in [-1,1]:
        var part: MeshInstance3D=Kit._node(model,"V4_CantimploraSuministro_%d"%side) as MeshInstance3D
        # Published V93's classifier deliberately has no canteen branch.
        # Do not require or mutate its absent damage palette.
        if part==null or not part.mesh is CylinderMesh or not part.material_override is StandardMaterial3D or part.has_meta(Sculpt.STAGE_MATS):
            return false
        bottles.append(part)
    # Original mesh function validates both physical supports before changing either.
    if not _refine_logistic_canteens_v95(model,"infantry_logistic",true):
        return false
    # Apply only the new V95 armor material branch; never edit the pinned
    # V93 classifier or run its global finish pass again.
    var clean: StandardMaterial3D=bottles[0].material_override as StandardMaterial3D
    var palette: Array[StandardMaterial3D]=_stage_canteen_material(clean)
    for bottle in bottles:
        bottle.material_override=palette[0]
        bottle.set_meta(Sculpt.CLEAN_MAT,palette[0])
        bottle.set_meta(Sculpt.STAGE_MATS,palette)
    return candidate_visible(model)

# Exact armor/hero subset of V95's finish pipeline (8fbf3a21).
# Shared V93 texture and normal caches; five materials for both bottles.
static func _stage_canteen_material(source: StandardMaterial3D)->Array[StandardMaterial3D]:
    var clean: StandardMaterial3D=source.duplicate() as StandardMaterial3D
    clean.transparency=BaseMaterial3D.TRANSPARENCY_DISABLED
    var opaque: Color=clean.albedo_color
    opaque.a=1.0
    clean.albedo_color=opaque
    clean.cull_mode=BaseMaterial3D.CULL_BACK
    clean.albedo_texture=Sculpt._family_texture("armor","infantry_logistic")
    clean.uv1_triplanar=true
    clean.uv1_world_triplanar=false
    clean.uv1_scale=Vector3.ONE*4.0
    clean.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
    clean.normal_enabled=true
    clean.normal_texture=Sculpt._family_normal("armor","infantry_logistic")
    var pbr: Vector4=Sculpt.material_profile_v38("infantry_logistic","armor")
    clean.roughness=pbr.x
    clean.metallic=pbr.y
    clean.metallic_specular=pbr.z
    clean.normal_scale=pbr.w
    var stages: Array[StandardMaterial3D]=[clean]
    for stage in range(1,5):
        var weathered: StandardMaterial3D=clean.duplicate() as StandardMaterial3D
        var color: Color=clean.albedo_color.lerp(Color("#39352e"),float(stage)*0.11)
        color.a=1.0
        weathered.albedo_color=color
        weathered.roughness=minf(1.0,clean.roughness+float(stage)*0.065)
        weathered.metallic_specular=clean.metallic_specular*(1.0-0.075*float(stage))
        weathered.metallic=clean.metallic*(1.0-0.06*float(stage))
        weathered.normal_scale=clean.normal_scale*(1.0+0.035*float(stage))
        stages.append(weathered)
    return stages

static func candidate_visible(model: Node3D)->bool:
    if model==null or int(model.get_meta(LOGISTIC_CANTEEN_V95,0))!=2 or not Pack.logistic_pack_visible_v94(model):
        return false
    var stage: int=Rig.damage_stage(model)
    if stage<0 or stage>4:
        return false
    var mesh: Mesh=null
    var material: Material=null
    for side in [-1,1]:
        var part: MeshInstance3D=Kit._node(model,"V4_CantimploraSuministro_%d"%side) as MeshInstance3D
        var module: MeshInstance3D=Kit._node(model,"V4_ModuloSuministro_%d"%side) as MeshInstance3D
        if part==null or module==null or not part.visible or not part.mesh is ArrayMesh or part.get_parent()!=module.get_parent() or not bool(part.get_meta(LOGISTIC_CANTEEN_V95,false)):
            return false
        if Pack._logistic_render_triangles_v94(part.mesh).size()!=1728 or not _canteen_mount_v95(module,module.transform.affine_inverse()*part.transform,part.mesh as ArrayMesh):
            return false
        var palette: Array=part.get_meta(Sculpt.STAGE_MATS,[])
        var mat: StandardMaterial3D=part.material_override as StandardMaterial3D
        if palette.size()!=5 or mat==null or mat!=palette[stage] or not mat.vertex_color_use_as_albedo or mat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or mat.albedo_color.a<0.999:
            return false
        if mesh!=null and (part.mesh!=mesh or mat!=material):
            return false
        mesh=part.mesh
        material=mat
    return true

# V95: two sealed canteens with a molded body, raised protective band,
# tapered neck, knurled cap and concealed upper retention stem.
# A shared mesh and one vertex-colored material replace two cylinders.
# No new nodes or surfaces, no changes to mobile LOD or other roles.
const LOGISTIC_CANTEEN_V95 := "tarvoka_logistic_canteen_v95"
const CANTEEN_SIDES_V95 := 16
# (X radius, Y height, Z radius), zone, alternating rim relief.
const CANTEEN_PROFILE_V95 := [
    [Vector3(0.040,-0.120,0.030),0,0.0],
    [Vector3(0.055,-0.112,0.039),0,0.0],
    [Vector3(0.060,-0.097,0.043),1,0.0],
    [Vector3(0.060,-0.065,0.043),1,0.0],
    [Vector3(0.056,-0.050,0.040),1,0.0],
    [Vector3(0.057,-0.044,0.041),0,0.0],
    [Vector3(0.057,-0.034,0.041),0,0.0],
    [Vector3(0.060,-0.027,0.043),1,0.0],
    [Vector3(0.060,0.015,0.043),1,0.0],
    [Vector3(0.052,0.038,0.038),1,0.0],
    [Vector3(0.031,0.057,0.027),1,0.0],
    [Vector3(0.027,0.065,0.025),2,0.0],
    [Vector3(0.027,0.072,0.025),2,0.0],
    [Vector3(0.035,0.076,0.031),2,0.0],
    [Vector3(0.035,0.094,0.031),2,0.09],
    [Vector3(0.031,0.102,0.027),2,0.0],
    [Vector3(0.025,0.112,0.023),2,0.0],
    [Vector3(0.025,0.125,0.023),2,0.0]
]
const CANTEEN_COLORS_V95 := [Color("#293430"),Color("#687653"),Color("#39444a")]

static func _canteen_triangle_v95(tool: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,tone: Color)->void:
    for point in [a,b,c]:
        tool.set_color(tone)
        tool.add_vertex(point)

static func _canteen_mesh_v95()->ArrayMesh:
    var rings: Array[PackedVector3Array]=[]
    for record in CANTEEN_PROFILE_V95:
        var profile: Vector3=record[0]
        var ring:=PackedVector3Array()
        for i in range(CANTEEN_SIDES_V95):
            var angle: float=TAU*float(i)/float(CANTEEN_SIDES_V95)
            var relief: float=1.0-float(record[2])*float(i%2)
            ring.append(Vector3(profile.x*cos(angle)*relief,profile.y,profile.z*sin(angle)*relief))
        rings.append(ring)
    var tool:=SurfaceTool.new()
    tool.begin(Mesh.PRIMITIVE_TRIANGLES)
    for row in range(rings.size()-1):
        var tone: Color=CANTEEN_COLORS_V95[int(CANTEEN_PROFILE_V95[row][1])]
        for i in range(CANTEEN_SIDES_V95):
            var j: int=(i+1)%CANTEEN_SIDES_V95
            _canteen_triangle_v95(tool,rings[row][i],rings[row][j],rings[row+1][i],tone)
            _canteen_triangle_v95(tool,rings[row][j],rings[row+1][j],rings[row+1][i],tone)
    for i in range(CANTEEN_SIDES_V95):
        var j: int=(i+1)%CANTEEN_SIDES_V95
        _canteen_triangle_v95(tool,Vector3(0,-0.120,0),rings[0][j],rings[0][i],CANTEEN_COLORS_V95[0])
        _canteen_triangle_v95(tool,Vector3(0,0.125,0),rings[-1][i],rings[-1][j],CANTEEN_COLORS_V95[2])
    tool.generate_normals()
    return tool.commit()

# Actual module support: vertical interval via the same signed-edge
# triangle-plane solver, after transforming axes. No AABB-only attachment.
static func _canteen_mount_v95(module: MeshInstance3D,relative: Transform3D,mesh: ArrayMesh)->bool:
    var raw: PackedVector3Array=Pack._logistic_render_triangles_v94(module.mesh)
    if raw.is_empty():
        return false
    var lower_faces:=PackedVector3Array()
    var upper_faces:=PackedVector3Array()
    for p in raw:
        lower_faces.append(Vector3(p.x,p.z,-p.y))
        upper_faces.append(Vector3(p.x,p.z,p.y))
    var top: Dictionary={}
    for p in Pack._logistic_render_triangles_v94(mesh):
        if absf(p.y-0.125)>0.000001:
            continue
        top[p]=true
    if top.size()!=CANTEEN_SIDES_V95+1:
        return false
    for p in top:
        var q: Vector3=relative*p
        var low: float=-Pack._logistic_shell_plane_v94(lower_faces,q.x,q.z)
        var high: float=Pack._logistic_shell_plane_v94(upper_faces,q.x,q.z)
        if not is_finite(low) or not is_finite(high) or q.y-low<0.010 or q.y-low>0.050 or q.y>=high:
            return false
    return true

static func _refine_logistic_canteens_v95(model: Node3D,role: String,hero: bool)->bool:
    if role!="infantry_logistic" or not hero:
        return true
    var mesh: ArrayMesh=_canteen_mesh_v95()
    if mesh==null or Pack._logistic_render_triangles_v94(mesh).size()!=2*CANTEEN_SIDES_V95*CANTEEN_PROFILE_V95.size()*3:
        return false
    var material: StandardMaterial3D=Kit._mat(Color.WHITE,0.08,0.72)
    material.vertex_color_use_as_albedo=true
    material.vertex_color_is_srgb=true
    var parts: Array[MeshInstance3D]=[]
    var mounts: Array[Vector3]=[]
    var budgets: Array[int]=[]
    for side in [-1,1]:
        var part: MeshInstance3D=Kit._node(model,"V4_CantimploraSuministro_%d"%side) as MeshInstance3D
        var module: MeshInstance3D=Kit._node(model,"V4_ModuloSuministro_%d"%side) as MeshInstance3D
        if part==null or module==null or not part.mesh is CylinderMesh or not module.mesh is ArrayMesh or part.get_parent()!=module.get_parent() or not part.transform.basis.is_equal_approx(Basis.IDENTITY):
            return false
        var position: Vector3=module.position+Vector3(0,-0.26,-0.07)
        var relative: Transform3D=module.transform.affine_inverse()*Transform3D(part.transform.basis,position)
        if not _canteen_mount_v95(module,relative,mesh):
            return false
        parts.append(part)
        mounts.append(position)
        budgets.append(int(part.mesh.get_faces().size()/3))
    # Both supports validated before touching the original nodes.
    for i in range(parts.size()):
        parts[i].set_meta("tarvoka_v95_legacy_triangles",budgets[i])
        parts[i].mesh=mesh
        parts[i].position=mounts[i]
        parts[i].material_override=material
        parts[i].set_meta(LOGISTIC_CANTEEN_V95,true)
    model.set_meta(LOGISTIC_CANTEEN_V95,2)
    return true
