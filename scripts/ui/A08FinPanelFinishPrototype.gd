extends RefCounted
## Optional two-sided inspection-panel material, composed only on the
## certified conformal fin geometry. Preserve packed positions and normals.
const Fin=preload("res://scripts/ui/A08ConformalFinPanelsPrototype.gd")
const BANK:String="a08_fin_panel_finish_bank"
const SIZE:int=128
const MIN_Z:float=0.10
const MAX_Z:float=0.35
const MIN_Y:float=0.27
const MAX_Y:float=0.39
static var _albedo:ImageTexture
static var _roughness:ImageTexture

static func _edge_distance(point:Vector2)->float:
    var nearest:float=INF
    for i in range(Fin.OUTLINE.size()):
        var a:Vector2=Fin.OUTLINE[i]
        var b:Vector2=Fin.OUTLINE[(i+1)%Fin.OUTLINE.size()]
        var edge:Vector2=b-a
        var t:float=clampf((point-a).dot(edge)/edge.length_squared(),0.0,1.0)
        nearest=minf(nearest,point.distance_to(a+t*edge))
    return nearest

static func texture(rough:bool)->ImageTexture:
    var cached:ImageTexture=_roughness if rough else _albedo
    if cached!=null:return cached
    var image:=Image.create(SIZE,SIZE,false,Image.FORMAT_RGBA8)
    for y in range(SIZE):
        for x in range(SIZE):
            var u:float=(float(x)+0.5)/SIZE
            var v:float=(float(y)+0.5)/SIZE
            var p:=Vector2(lerpf(MIN_Z,MAX_Z,u),lerpf(MIN_Y,MAX_Y,v))
            var edge:float=_edge_distance(p)
            var grain:float=0.5+0.5*cos(TAU*(u*35.0+v*1.2))
            var value:float=lerpf(0.74,0.84,grain) if rough else lerpf(0.66,0.77,grain)
            # Dark gasket with a thin machined lip. Use actual polygon edges
            # rather than a rectangular texture border, on both fin faces.
            if edge<0.0028:value=0.95 if rough else 0.29
            elif edge<0.0055:value=0.59 if rough else 0.91
            elif edge<0.0080:value=0.89 if rough else 0.46
            # Flush attachment points and a recessed central service seam.
            for center in [Vector2(0.135,0.295),Vector2(0.270,0.295),Vector2(0.157,0.344),Vector2(0.291,0.340)]:
                var d:float=p.distance_to(center)
                if d<0.0064:value=0.94 if rough else 0.34
                if d<0.0043:value=0.55 if rough else 0.88
                if d<0.0015:value=0.89 if rough else 0.47
            if p.x>0.173 and p.x<0.258 and absf(p.y-0.322)<0.0018:
                value=0.95 if rough else 0.40
            elif p.x>0.173 and p.x<0.258 and absf(p.y-0.325)<0.0013:
                value=0.63 if rough else 0.86
            image.set_pixel(x,y,Color(value,value,value,1.0))
    image.generate_mipmaps()
    cached=ImageTexture.create_from_image(image)
    if rough:_roughness=cached
    else:_albedo=cached
    return cached

static func _mapped(part:MeshInstance3D)->ArrayMesh:
    var source:=part.mesh as ArrayMesh
    if source==null or source.get_surface_count()!=1 or part.transform.basis!=Basis.IDENTITY:return null
    var arrays:Array=source.surface_get_arrays(0)
    var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
    var uv:=PackedVector2Array()
    for vertex in vertices:
        var point:Vector3=part.transform*vertex
        var u:float=(point.z-MIN_Z)/(MAX_Z-MIN_Z)
        var v:float=(point.y-MIN_Y)/(MAX_Y-MIN_Y)
        if u< -0.0001 or u>1.0001 or v< -0.0001 or v>1.0001:return null
        uv.append(Vector2(clampf(u,0.0,1.0),clampf(v,0.0,1.0)))
    var stored:Variant=source.get("_surfaces")
    if not stored is Array or stored.size()!=1 or not stored[0] is Dictionary:return null
    var surface:Dictionary=stored[0].duplicate(true)
    var format:int=surface.get("format",0)
    var count:int=surface.get("vertex_count",0)
    if count!=vertices.size() or (format & Mesh.ARRAY_FORMAT_TEX_UV)!=0 or (format & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)!=0:return null
    var previous:PackedByteArray=surface.get("attribute_data",PackedByteArray())
    if not previous.is_empty():return null
    var updated:int=format | Mesh.ARRAY_FORMAT_TEX_UV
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

static func apply(root:Node3D)->bool:
    if not is_instance_valid(root) or root.has_meta(BANK) or root.get_meta("a08_lod",0)!=13 or root.get_meta("a08_damage",-1)!=0 or Fin.evidence(root).is_empty():return false
    var entries:Array[Dictionary]=[]
    var original:StandardMaterial3D
    for side in [-1,1]:
        var part:=root.get_node_or_null("Airframe/Fin_%d/FinStripe"%side) as MeshInstance3D
        if part==null or not part.material_override is StandardMaterial3D:return false
        var mat:=part.material_override as StandardMaterial3D
        if mat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or mat.normal_enabled or mat.emission_enabled or mat.albedo_texture!=null or mat.roughness_texture!=null:return false
        if original==null:original=mat
        elif original!=mat:return false
        var mapped:=_mapped(part)
        if mapped==null:return false
        entries.append({"path":root.get_path_to(part),"mesh":part.mesh,"candidate":mapped,"material":mat})
    var active:=original.duplicate() as StandardMaterial3D
    active.albedo_color=original.albedo_color*Color(0.75,0.78,0.81,1.0)
    active.albedo_texture=texture(false)
    active.roughness_texture=texture(true)
    active.roughness=0.69
    active.metallic=0.41
    active.uv1_triplanar=false
    active.uv1_scale=Vector3.ONE
    active.uv1_offset=Vector3.ZERO
    active.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
    active.texture_repeat=false
    for entry in entries:
        var part:=root.get_node(entry["path"]) as MeshInstance3D
        part.mesh=entry["candidate"]
        part.material_override=active
    root.set_meta(BANK,{"entries":entries,"active":active})
    return true

static func restore(root:Node3D)->bool:
    if not is_instance_valid(root) or not root.has_meta(BANK):return false
    var bank:Dictionary=root.get_meta(BANK)
    var entries:Array=bank.get("entries",[])
    var active:=bank.get("active") as StandardMaterial3D
    if entries.size()!=2 or active==null or active.albedo_texture!=texture(false) or active.roughness_texture!=texture(true):return false
    for entry in entries:
        var part:=root.get_node_or_null(entry["path"]) as MeshInstance3D
        if part==null or part.mesh!=entry["candidate"] or part.material_override!=active or entry["mesh"]==null or entry["material"]==null:return false
    for entry in entries:
        var part:=root.get_node(entry["path"]) as MeshInstance3D
        part.mesh=entry["mesh"]
        part.material_override=entry["material"]
    root.remove_meta(BANK)
    return not Fin.evidence(root).is_empty()

static func evidence(root:Node3D)->Dictionary:
    if not is_instance_valid(root) or not root.has_meta(BANK):return {}
    var bank:Dictionary=root.get_meta(BANK)
    var active:=bank.get("active") as StandardMaterial3D
    if active==null or active.albedo_texture!=texture(false) or active.roughness_texture!=texture(true):return {}
    var rows:Array[Dictionary]=[]
    for entry in bank["entries"]:
        var part:=root.get_node_or_null(entry["path"]) as MeshInstance3D
        if part==null or part.mesh!=entry["candidate"] or part.material_override!=active:return {}
        var arrays:Array=part.mesh.surface_get_arrays(0)
        var uv:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
        if uv.size()!=arrays[Mesh.ARRAY_VERTEX].size():return {}
        rows.append({"path":str(entry["path"]),"triangles":int(uv.size()/3.0),"uv_count":uv.size(),"opaque":active.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED})
    var bytes:int=texture(false).get_image().get_data().size()+texture(true).get_image().get_data().size()
    return {"panels":rows,"triangle_delta":0,"mesh_delta":0,"material_delta":1,"texture_delta":2,"size":[SIZE,SIZE],"decoded_texture_bytes":bytes}
