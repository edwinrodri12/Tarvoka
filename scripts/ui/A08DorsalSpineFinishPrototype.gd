extends RefCounted
## Inspection-only machined spine coating. The original raised plates and
## longitudinal joints remain the geometry, not painted substitutes.
const Integral=preload("res://scripts/ui/A08IntegralAirframeReview.gd")
const BANK:String="a08_spine_finish_bank"
const W:int=64
const H:int=256
const STATIONS:Array[Vector2]=[Vector2(-0.48,0.12),Vector2(-0.17,0.22),Vector2(0.59,0.24),Vector2(1.15,0.10)]
static var _albedo:ImageTexture
static var _roughness:ImageTexture

static func width_at(z:float)->float:
    for i in range(STATIONS.size()-1):
        var a:Vector2=STATIONS[i]
        var b:Vector2=STATIONS[i+1]
        if z>=a.x-0.00001 and z<=b.x+0.00001:return lerpf(a.y,b.y,clampf((z-a.x)/(b.x-a.x),0.0,1.0))
    return -1.0

static func _box_distance(p:Vector2,center:Vector2,half:Vector2)->float:
    var d:Vector2=(p-center).abs()-half
    return d.max(Vector2.ZERO).length()+minf(maxf(d.x,d.y),0.0)

static func texture(rough:bool)->ImageTexture:
    var cached:ImageTexture=_roughness if rough else _albedo
    if cached!=null:return cached
    var image:=Image.create(W,H,false,Image.FORMAT_RGBA8)
    for y in range(H):
        for x in range(W):
            var px:float=lerpf(-0.24,0.24,(float(x)+0.5)/W)
            var z:float=lerpf(-0.48,1.15,(float(y)+0.5)/H)
            var ax:float=absf(px)
            var width:float=width_at(z)
            var grain:float=0.5+0.5*cos(TAU*(px*67.0+z*3.0))
            var value:float=lerpf(0.68,0.78,grain) if rough else lerpf(0.72,0.81,grain)
            # Physically tapered gasket inside the actual spine silhouette.
            var edge:float=width-ax
            if edge>=0.0 and edge<0.010:value=0.91 if rough else 0.38
            elif edge>=0.010 and edge<0.019:value=0.52 if rough else 0.91
            # Three transverse panel joints placed BETWEEN the existing
            # StructuralSpine_0..2 plates, not over their attachment faces.
            for seam in [-0.28,0.08,0.44,0.80]:
                if ax<width-0.032:
                    if absf(z-float(seam))<0.007:value=0.93 if rough else 0.41
                    elif absf(z-float(seam)-0.011)<0.005:value=0.53 if rough else 0.92
            # Two inset longitudinal flank service strips outside V110 joints.
            var strip:float=_box_distance(Vector2(ax,z),Vector2(0.166,0.27),Vector2(0.025,0.29))
            if strip<0.0 and ax<width-0.025:
                value=0.76 if rough else 0.59
                if strip> -0.007:value=0.94 if rough else 0.32
                elif strip> -0.013:value=0.54 if rough else 0.88
                for center in [0.04,0.18,0.32,0.46]:
                    if absf(z-float(center))<0.009 and absf(ax-0.166)<0.010:value=0.92 if rough else 0.36
            # Flush attachment markings, symmetrically placed away from
            # the actual plate and longitudinal joint footprints.
            for at in [-0.19,0.01,0.36,0.70]:
                var d:float=Vector2(ax-0.185,z-float(at)).length()
                if ax<width-0.019:
                    if d<0.011:value=0.89 if rough else 0.34
                    if d<0.006:value=0.51 if rough else 0.91
            var tail:float=_box_distance(Vector2(px,z),Vector2(0,0.96),Vector2(0.063,0.062))
            if tail<0.0:
                value=0.80 if rough else 0.62
                if tail> -0.009:value=0.93 if rough else 0.34
                elif tail> -0.016:value=0.51 if rough else 0.90
            image.set_pixel(x,y,Color(value,value,value,1.0))
    image.generate_mipmaps()
    cached=ImageTexture.create_from_image(image)
    if rough:_roughness=cached
    else:_albedo=cached
    return cached

static func _mapped(source:ArrayMesh)->ArrayMesh:
    if source==null or source.get_surface_count()!=1:return null
    var arrays:Array=source.surface_get_arrays(0)
    var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
    if vertices.size()!=384:return null
    var uv:=PackedVector2Array()
    for p in vertices:
        var width:float=width_at(p.z)
        if width<=0 or absf(p.x)>width+0.00001:return null
        var u:float=(p.x+0.24)/0.48
        var v:float=(p.z+0.48)/1.63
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

static func _spine(root:Node3D)->MeshInstance3D:
    return root.get_node_or_null("Airframe/DorsalSpine") as MeshInstance3D if is_instance_valid(root) else null

static func apply(root:Node3D)->bool:
    if not is_instance_valid(root) or root.has_meta(BANK) or root.get_meta("a08_lod",0)!=13 or root.get_meta("a08_damage",-1)!=0 or Integral.evidence(root).is_empty():return false
    var part:=_spine(root)
    if part==null or part.transform!=Transform3D.IDENTITY or not part.mesh is ArrayMesh or not part.material_override is StandardMaterial3D:return false
    var original:=part.material_override as StandardMaterial3D
    if original.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or not original.uv1_triplanar or original.albedo_texture==null or original.roughness_texture==null or original.normal_enabled or original.emission_enabled:return false
    var shared:int=0
    for node in root.find_children("*","MeshInstance3D",true,false):
        var other:=node as MeshInstance3D
        if other!=part and other.material_override==original:shared+=1
    if shared==0:return false
    # All three raised service plates and both original longitudinal joints
    # must remain present. Their support is bit-identical after UV mapping.
    for label in ["StructuralSpine_0","StructuralSpine_1","StructuralSpine_2","V110_SpineJoint_-1","V110_SpineJoint_1"]:
        var support:=root.get_node_or_null("Airframe/"+label) as MeshInstance3D
        if support==null or support.mesh==null:return false
    var mapped:=_mapped(part.mesh as ArrayMesh)
    if mapped==null:return false
    var active:=original.duplicate() as StandardMaterial3D
    active.albedo_texture=texture(false)
    active.roughness_texture=texture(true)
    active.roughness=0.74
    active.metallic=0.42
    active.uv1_triplanar=false
    active.uv1_scale=Vector3.ONE
    active.uv1_offset=Vector3.ZERO
    active.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
    active.texture_repeat=false
    root.set_meta(BANK,{"mesh":part.mesh,"material":original,"candidate":mapped,"active":active,"shared":shared})
    part.mesh=mapped
    part.material_override=active
    return true

static func restore(root:Node3D,owned:bool=false)->bool:
    if not is_instance_valid(root) or not root.has_meta(BANK) or root.has_meta("a08_integral_dorsal_bank")!=owned or root.has_meta("a08_wing_latch_geometry_bank"):return false
    var bank:Dictionary=root.get_meta(BANK)
    var part:=_spine(root)
    if part==null or part.mesh!=bank.get("candidate") or part.material_override!=bank.get("active") or bank.get("mesh")==null or bank.get("material")==null:return false
    part.mesh=bank["mesh"]
    part.material_override=bank["material"]
    root.remove_meta(BANK)
    return true

static func evidence(root:Node3D)->Dictionary:
    if not is_instance_valid(root) or not root.has_meta(BANK):return {}
    var bank:Dictionary=root.get_meta(BANK)
    var part:=_spine(root)
    var mat:=bank.get("active") as StandardMaterial3D
    if part==null or mat==null or part.mesh!=bank.get("candidate") or part.material_override!=mat or mat.albedo_texture!=texture(false) or mat.roughness_texture!=texture(true) or mat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED:return {}
    var arrays:Array=part.mesh.surface_get_arrays(0)
    var uv:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
    if uv.size()!=384:return {}
    return {"path":"Airframe/DorsalSpine","triangles":128,"uv_count":uv.size(),"mesh_delta":0,"triangle_delta":0,"material_delta":1,"texture_delta":2,"opaque":true,"size":[W,H],"shared_original":bank["shared"],"decoded_texture_bytes":texture(false).get_image().get_data().size()+texture(true).get_image().get_data().size()}
