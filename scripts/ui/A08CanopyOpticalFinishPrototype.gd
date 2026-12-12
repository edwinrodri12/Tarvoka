extends RefCounted
## Opaque optical coating for the actual LOD13 canopy. No new geometry,
## no fake transparency, and no changes to the independently seated frames.
const Stack=preload("res://scripts/ui/A08VentralDetailStack.gd")
const Inspection=preload("res://scripts/ui/A08InspectionFinishV110.gd")
const BANK:String="a08_canopy_optical_finish_bank"
const SIZE:int=128
const STATIONS:Array[Vector2]=[Vector2(-1.43,0.095),Vector2(-1.28,0.173),Vector2(-1.10,0.22),Vector2(-0.92,0.23),Vector2(-0.72,0.22),Vector2(-0.59,0.16),Vector2(-0.47,0.095)]
static var _albedo:ImageTexture
static var _roughness:ImageTexture

static func _width(z:float)->float:
    for i in range(STATIONS.size()-1):
        var a:Vector2=STATIONS[i]
        var b:Vector2=STATIONS[i+1]
        if z>=a.x-0.00001 and z<=b.x+0.00001:
            return lerpf(a.y,b.y,clampf((z-a.x)/(b.x-a.x),0.0,1.0))
    return -1.0

static func texture(rough:bool)->ImageTexture:
    var cached:ImageTexture=_roughness if rough else _albedo
    if cached!=null:return cached
    var image:=Image.create(SIZE,SIZE,false,Image.FORMAT_RGBA8)
    for y in range(SIZE):
        for x in range(SIZE):
            var u:float=(float(x)+0.5)/SIZE
            var v:float=(float(y)+0.5)/SIZE
            var rim:float=minf(minf(u,1.0-u),minf(v,1.0-v))
            var center:float=1.0-absf(2.0*u-1.0)
            var fore:float=1.0-smoothstep(0.16,0.84,v)
            # Subtle blue-grey optical coating, slightly darker at the edges.
            # No baked directional highlights: real lighting does the work.
            var value:Color=Color(0.55+0.17*center+0.05*fore,0.65+0.17*center+0.04*fore,0.71+0.16*center+0.03*fore,1.0)
            var r:float=lerpf(0.47,0.34,center)
            if rim<0.025:
                value=Color(0.23,0.29,0.34,1.0)
                r=0.87
            elif rim<0.045:
                value=Color(0.56,0.65,0.70,1.0)
                r=0.55
            # Two compliant seals directly beneath the existing conformal
            # frames (z=-1.13 and -0.77). The real frame meshes remain intact.
            var joint:float=minf(absf(v-0.3125),absf(v-0.6875))
            if joint<0.018:
                value=value*Color(0.72,0.76,0.79,1.0)
                r=0.65
            image.set_pixel(x,y,Color(r,r,r,1.0) if rough else value)
    image.generate_mipmaps()
    cached=ImageTexture.create_from_image(image)
    if rough:_roughness=cached
    else:_albedo=cached
    return cached

static func _mapped(source:ArrayMesh)->ArrayMesh:
    if source==null or source.get_surface_count()!=1:return null
    var arrays:Array=source.surface_get_arrays(0)
    var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
    if vertices.size()!=672:return null
    var uv:=PackedVector2Array()
    for p in vertices:
        var width:float=_width(p.z)
        if width<=0.0:return null
        var u:float=0.5+0.5*p.x/width
        var v:float=(p.z+1.43)/0.96
        if u< -0.0001 or u>1.0001 or v< -0.0001 or v>1.0001:return null
        uv.append(Vector2(clampf(u,0.0,1.0),clampf(v,0.0,1.0)))
    var stored:Variant=source.get("_surfaces")
    if not stored is Array or stored.size()!=1 or not stored[0] is Dictionary:return null
    var surface:Dictionary=stored[0].duplicate(true)
    var format:int=surface.get("format",0)
    var count:int=surface.get("vertex_count",0)
    if count!=vertices.size() or (format&Mesh.ARRAY_FORMAT_TEX_UV)!=0 or (format&Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)!=0:return null
    var previous:PackedByteArray=surface.get("attribute_data",PackedByteArray())
    if not previous.is_empty():return null
    var updated:int=format|Mesh.ARRAY_FORMAT_TEX_UV
    if RenderingServer.mesh_surface_get_format_attribute_stride(updated,count)!=8 or RenderingServer.mesh_surface_get_format_offset(updated,count,Mesh.ARRAY_TEX_UV)!=0:return null
    surface["format"]=updated
    surface["attribute_data"]=uv.to_byte_array()
    var mapped:=ArrayMesh.new()
    mapped.set("_surfaces",[surface])
    if mapped.get_surface_count()!=1 or mapped.get_aabb()!=source.get_aabb() or mapped.get_faces()!=source.get_faces():return null
    var revised:Array=mapped.surface_get_arrays(0)
    for slot in range(Mesh.ARRAY_MAX):
        if slot!=Mesh.ARRAY_TEX_UV and revised[slot]!=arrays[slot]:return null
    if revised[Mesh.ARRAY_TEX_UV]!=uv:return null
    return mapped

static func _canopy(root:Node3D)->MeshInstance3D:
    return root.get_node_or_null("Airframe/OpaqueCanopy") as MeshInstance3D if is_instance_valid(root) else null

static func apply(root:Node3D)->bool:
    if not is_instance_valid(root) or root.has_meta(BANK) or root.get_meta("a08_lod",0)!=13 or root.get_meta("a08_damage",-1)!=0 or Stack.level(root)!=6 or not root.has_meta(Inspection.COCKPIT_FLAG):return false
    var part:=_canopy(root)
    if part==null or part.transform!=Transform3D.IDENTITY or not part.mesh is ArrayMesh or not part.material_override is StandardMaterial3D:return false
    var original:=part.material_override as StandardMaterial3D
    if original.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or original.albedo_texture!=null or original.roughness_texture!=null or original.normal_enabled or original.emission_enabled:return false
    # Prove that this is the unique canopy material, not a shared faction coat.
    for node in root.find_children("*","MeshInstance3D",true,false):
        var other:=node as MeshInstance3D
        if other!=part and other.material_override==original:return false
    var mapped:=_mapped(part.mesh as ArrayMesh)
    if mapped==null:return false
    var active:=original.duplicate() as StandardMaterial3D
    active.albedo_color=original.albedo_color*Color(0.94,0.97,1.0,1.0)
    active.albedo_texture=texture(false)
    active.roughness_texture=texture(true)
    active.roughness=0.84
    active.metallic=0.18
    active.uv1_triplanar=false
    active.uv1_scale=Vector3.ONE
    active.uv1_offset=Vector3.ZERO
    active.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
    active.texture_repeat=false
    root.set_meta(BANK,{"mesh":part.mesh,"material":original,"candidate":mapped,"active":active})
    part.mesh=mapped
    part.material_override=active
    return true

static func restore(root:Node3D)->bool:
    if not is_instance_valid(root) or not root.has_meta(BANK):return false
    var bank:Dictionary=root.get_meta(BANK)
    var part:=_canopy(root)
    if part==null or part.mesh!=bank.get("candidate") or part.material_override!=bank.get("active") or bank.get("mesh")==null or bank.get("material")==null:return false
    part.mesh=bank["mesh"]
    part.material_override=bank["material"]
    root.remove_meta(BANK)
    return true

static func evidence(root:Node3D)->Dictionary:
    if not is_instance_valid(root) or not root.has_meta(BANK):return {}
    var bank:Dictionary=root.get_meta(BANK)
    var part:=_canopy(root)
    var mat:=bank.get("active") as StandardMaterial3D
    if part==null or mat==null or part.mesh!=bank.get("candidate") or part.material_override!=mat or mat.albedo_texture!=texture(false) or mat.roughness_texture!=texture(true) or mat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED:return {}
    var arrays:Array=part.mesh.surface_get_arrays(0)
    var uv:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
    if uv.size()!=672:return {}
    return {"path":"Airframe/OpaqueCanopy","triangles":224,"uv_count":uv.size(),"mesh_delta":0,"triangle_delta":0,"material_delta":0,"texture_delta":2,"opaque":true,"size":[SIZE,SIZE],"decoded_texture_bytes":texture(false).get_image().get_data().size()+texture(true).get_image().get_data().size()}
