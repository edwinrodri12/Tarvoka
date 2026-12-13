extends RefCounted
## Optional neutral satin finish for the two existing moving control shells.
## The exact packed geometry, normals, hinge transforms and tactical model
## stay unchanged. Two immutable atlases; one private material per actor.
const Finish=preload("res://scripts/ui/A08InspectionFinishV110.gd")
const Dorsal=preload("res://scripts/ui/A08DorsalControlFairingsReview.gd")
const FLAG:String="a08_control_surface_satin_review"
const ORIGINAL:String="a08_control_surface_satin_original"
const ACTIVE:String="a08_control_surface_satin_active"
const SIZE:int=128
const MAX_CACHE:int=4
static var _albedo:ImageTexture
static var _roughness:ImageTexture
static var _meshes:Dictionary={}

static func parts(root:Node3D)->Array[MeshInstance3D]:
    var result:Array[MeshInstance3D]=[]
    if not is_instance_valid(root):return result
    for side in [-1,1]:
        var shell:=root.get_node_or_null("Airframe/Wing_%d/Control/ControlShell"%side) as MeshInstance3D
        if shell!=null:result.append(shell)
    return result

static func texture(rough:bool)->ImageTexture:
    var cached:ImageTexture=_roughness if rough else _albedo
    if cached!=null:return cached
    var image:=Image.create(SIZE,SIZE,false,Image.FORMAT_RGBA8)
    for y in range(SIZE):
        for x in range(SIZE):
            var u:float=(float(x)+0.5)/float(SIZE)
            var v:float=(float(y)+0.5)/float(SIZE)
            # Longitudinal satin grain, broad recessed chord joints, a
            # narrow leading-edge wear band and flush attachment points.
            var brush:float=0.5+0.5*cos(TAU*(u*22.0+v*0.5))
            var value:float=lerpf(0.76,0.88,brush) if rough else lerpf(0.71,0.82,brush)
            var seam:float=minf(absf(u-0.33),absf(u-0.67))
            if v<0.10:value=0.97 if rough else 0.52
            elif v<0.135:value=0.70 if rough else 0.91
            elif v>0.88:value=0.94 if rough else 0.60
            elif seam<0.014:value=0.98 if rough else 0.48
            elif seam<0.030:value=0.72 if rough else 0.88
            for center in [0.16,0.50,0.84]:
                var d:=Vector2((u-float(center))*2.8,v-0.24)
                if d.length()<0.045:value=0.98 if rough else 0.44
                if d.length()<0.029:value=0.72 if rough else 0.91
            image.set_pixel(x,y,Color(value,value,value,1.0))
    image.generate_mipmaps()
    cached=ImageTexture.create_from_image(image)
    if rough:_roughness=cached
    else:_albedo=cached
    return cached

static func _mapped(source:Mesh)->ArrayMesh:
    if source==null or not source is ArrayMesh or source.get_surface_count()!=1:return null
    var cached:=_meshes.get(source) as ArrayMesh
    if cached!=null:return cached
    var arrays:Array=source.surface_get_arrays(0)
    var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
    var bounds:AABB=source.get_aabb()
    if vertices.size()<3 or not is_equal_approx(bounds.size.x,0.77):return null
    var uv:=PackedVector2Array()
    for p in vertices:
        # Mirror about the hinge root; compensate for the tapered chord.
        # The top and bottom use the same neutral manufactured finish.
        var u:float=absf(p.x)/0.77
        var chord:float=0.265-0.15*u
        var v:float=(p.z+0.015)/chord
        if u>1.0001 or v< -0.0001 or v>1.0001:return null
        uv.append(Vector2(clampf(u,0.0,1.0),clampf(v,0.0,1.0)))
    # Preserve exact packed geometry/normal bytes as in the certified wing
    # mapper. Only the previously absent UV attribute buffer is populated.
    var stored:Variant=source.get("_surfaces")
    if not stored is Array or stored.size()!=1 or not stored[0] is Dictionary:return null
    var surface:Dictionary=stored[0].duplicate(true)
    var format:int=int(surface.get("format",0))
    var count:int=int(surface.get("vertex_count",0))
    if count!=vertices.size() or (format & Mesh.ARRAY_FORMAT_TEX_UV)!=0 or (format & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)!=0:return null
    var previous:PackedByteArray=surface.get("attribute_data",PackedByteArray())
    if not previous.is_empty():return null
    var updated:int=format | Mesh.ARRAY_FORMAT_TEX_UV
    if RenderingServer.mesh_surface_get_format_attribute_stride(updated,count)!=8 or RenderingServer.mesh_surface_get_format_offset(updated,count,Mesh.ARRAY_TEX_UV)!=0:return null
    surface["format"]=updated
    surface["attribute_data"]=uv.to_byte_array()
    var mesh:=ArrayMesh.new()
    mesh.set("_surfaces",[surface])
    if mesh.get_surface_count()!=1 or mesh.get_faces()!=source.get_faces() or mesh.get_aabb()!=bounds:return null
    var revised:Array=mesh.surface_get_arrays(0)
    for slot in range(Mesh.ARRAY_MAX):
        if slot!=Mesh.ARRAY_TEX_UV and revised[slot]!=arrays[slot]:return null
    if revised[Mesh.ARRAY_TEX_UV]!=uv:return null
    if _meshes.size()<MAX_CACHE:_meshes[source]=mesh
    return mesh

static func apply(root:Node3D)->bool:
    if not is_instance_valid(root) or root.get_meta("a08_lod",0)!=13 or not root.has_meta(Dorsal.FLAG) or Dorsal.parts(root).size()!=4 or root.has_meta(FLAG) or root.has_meta(ORIGINAL) or root.has_meta(ACTIVE):return false
    var shells:=parts(root)
    if shells.size()!=2:return false
    var original:=shells[0].material_override as StandardMaterial3D
    if original==null or original.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or not original.uv1_triplanar or original.albedo_texture!=Finish._hardware_grain(false) or original.roughness_texture!=Finish._hardware_grain(true) or original.normal_enabled or original.emission_enabled:return false
    var saved:Array[Dictionary]=[]
    var meshes:Array[ArrayMesh]=[]
    for part in shells:
        if part.material_override!=original or part.mesh==null:return false
        var mapped:=_mapped(part.mesh)
        if mapped==null:return false
        saved.append({"mesh":part.mesh,"material":original})
        meshes.append(mapped)
    var mat:=original.duplicate() as StandardMaterial3D
    mat.albedo_color=original.albedo_color*Color(0.76,0.79,0.81,1.0)
    mat.albedo_texture=texture(false)
    mat.roughness_texture=texture(true)
    mat.roughness=0.68
    mat.metallic=0.37
    mat.uv1_triplanar=false
    mat.uv1_scale=Vector3.ONE
    mat.uv1_offset=Vector3.ZERO
    mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
    for i in range(2):
        shells[i].mesh=meshes[i]
        shells[i].material_override=mat
    root.set_meta(ORIGINAL,saved)
    root.set_meta(ACTIVE,mat)
    root.set_meta(FLAG,true)
    return true

static func remove(root:Node3D)->bool:
    if not is_instance_valid(root) or not root.has_meta(FLAG) or not root.has_meta(ORIGINAL) or not root.has_meta(ACTIVE):return false
    var shells:=parts(root)
    var saved:Array=root.get_meta(ORIGINAL)
    var active:=root.get_meta(ACTIVE) as StandardMaterial3D
    if shells.size()!=2 or saved.size()!=2 or active==null or active.albedo_texture!=texture(false) or active.roughness_texture!=texture(true):return false
    for i in range(2):
        if shells[i].material_override!=active or shells[i].mesh!=_mapped(saved[i]["mesh"]) or saved[i]["material"]==null:return false
    for i in range(2):
        shells[i].mesh=saved[i]["mesh"]
        shells[i].material_override=saved[i]["material"]
    root.remove_meta(ORIGINAL)
    root.remove_meta(ACTIVE)
    root.remove_meta(FLAG)
    return true
