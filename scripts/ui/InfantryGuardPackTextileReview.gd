extends RefCounted
class_name TarvokaInfantryGuardPackTextileReview

# Optional textile finish on the existing closed rucksack. Preserve all
# physical hardware, faction insignia, torso rig and exact original silhouette.
const Armor=preload("res://scripts/ui/InfantryGuardArmorFinish.gd")
const Pack=preload("res://scripts/ui/InfantryGuardPackFinish.gd")
const Head=preload("res://scripts/ui/InfantryGuardHeadComparison.gd")
const TangentCheck=preload("res://scripts/ui/InfantryGuardMaskSurfaceReview.gd")
const FLAG:String="tarvoka_guard_pack_textile_review"
const BANK:String=FLAG+"_bank"
const UV=preload("res://scripts/ui/InfantryGuardHelmetPanelReview.gd")
const BODY:String=Pack.BODY
const ATTACHMENTS:Array[String]=[Pack.PANEL,Pack.LEGACY,Pack.CLASP,"V2_CinchaPortaequipo_-1","V2_CinchaPortaequipo_1","V2_FaccionCincha_-1","V2_FaccionCincha_1"]
const EXPECTED_VISIBILITY:Array[bool]=[true,false,true,true,true,true,true]
const SIZE:Vector2i=Vector2i(128,128)

static func _distance(p:Vector2,c:Vector2,half:Vector2,r:float)->float:
    var q:Vector2=(p-c).abs()-half+Vector2.ONE*r
    return q.max(Vector2.ZERO).length()+minf(maxf(q.x,q.y),0.0)-r

static func _height(uv:Vector2)->float:
    # Seam faces forward, rear is centered at u=.5. The top/bottom and
    # forward-facing atlas margins fade to the original quiet fabric.
    var p:=Vector2(fposmod(uv.x,1.0),(uv.y-.15)/.80)
    var fade:float=smoothstep(.10,.20,p.x)*(1.0-smoothstep(.80,.90,p.x))*smoothstep(.12,.22,p.y)*(1.0-smoothstep(.80,.88,p.y))
    if fade<=0.0:return 0.0
    var edge:float=absf(_distance(p,Vector2(.50,.52),Vector2(.23,.30),.075))
    var seam:float=1.0-smoothstep(.004,.017,edge)
    var flap:float=(1.0-smoothstep(.004,.015,absf(p.y-.35)))*smoothstep(.22,.31,p.x)*(1.0-smoothstep(.69,.78,p.x))
    var stitch:float=(1.0-smoothstep(.005,.014,absf(edge-.026)))*smoothstep(.15,.85,.5+.5*sin(TAU*(p.x+p.y)*34.0))
    var weave:float=(.5+.5*sin(TAU*p.x*23.0))*(.5+.5*sin(TAU*p.y*28.0))
    return -fade*maxf(.007*seam,maxf(.005*flap,maxf(.003*stitch,.0018*weave)))

static func _coat(source:StandardMaterial3D)->StandardMaterial3D:
    if source==null or source.normal_enabled or source.albedo_texture!=null or source.roughness_texture!=null or source.vertex_color_use_as_albedo or source.uv1_triplanar or source.uv1_scale!=Vector3.ONE or source.uv1_offset!=Vector3.ZERO or source.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or source.albedo_color.a<.999 or source.emission_enabled:return null
    var albedo:=Image.create(SIZE.x,SIZE.y,false,Image.FORMAT_RGB8)
    var rough:=Image.create(SIZE.x,SIZE.y,false,Image.FORMAT_R8)
    var normal:=Image.create(SIZE.x,SIZE.y,false,Image.FORMAT_RGB8)
    var step:=Vector2(1.0/float(SIZE.x),1.0/float(SIZE.y))
    var stride:int=SIZE.x+2
    var grid:=PackedFloat64Array()
    grid.resize(stride*(SIZE.y+2))
    for y in range(-1,SIZE.y+1):
        for x in range(-1,SIZE.x+1):
            grid[(y+1)*stride+x+1]=_height(Vector2((float(x)+.5)*step.x,(float(y)+.5)*step.y))
    for y in range(SIZE.y):
        for x in range(SIZE.x):
            var i:int=(y+1)*stride+x+1
            var depth:float=clampf(-grid[i]/.007,0.0,1.0)
            var tone:float=lerpf(1.0,.58,depth)
            var r:float=lerpf(source.roughness,minf(1.0,source.roughness+.10),depth)
            var dx:float=(grid[i+1]-grid[i-1])/(2.0*step.x)
            var dy:float=(grid[i+stride]-grid[i-stride])/(2.0*step.y)
            var n:=Vector3(-dx*.24,-dy*.24,1.0).normalized()
            albedo.set_pixel(x,y,Color(tone,tone,tone,1))
            rough.set_pixel(x,y,Color(r,0,0,1))
            normal.set_pixel(x,y,Color(n.x*.5+.5,n.y*.5+.5,n.z*.5+.5,1))
    if albedo.generate_mipmaps()!=OK or rough.generate_mipmaps()!=OK or normal.generate_mipmaps(true)!=OK:return null
    var mat:StandardMaterial3D=source.duplicate() as StandardMaterial3D
    if mat==null:return null
    mat.albedo_texture=ImageTexture.create_from_image(albedo)
    mat.roughness=1.0
    mat.roughness_texture=ImageTexture.create_from_image(rough)
    mat.roughness_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_RED
    mat.normal_enabled=true
    mat.normal_scale=1.0
    mat.normal_texture=ImageTexture.create_from_image(normal)
    return mat

# The pack has two flat end caps, unlike the curved helmet crown.
# Give both caps a quiet planar island rather than a degenerate cylindrical UV.
static func _triangle_uv(v:PackedVector3Array,i:int,bounds:AABB)->PackedVector2Array:
    var top:bool=true
    var bottom:bool=true
    for j in range(3):
        top=top and absf(v[i+j].y-bounds.end.y)<1e-5
        bottom=bottom and absf(v[i+j].y-bounds.position.y)<1e-5
    if top or bottom:
        var result:=PackedVector2Array()
        for j in range(3):
            var p:Vector3=(v[i+j]-bounds.position)/bounds.size
            result.append(Vector2(.15+.20*p.x,.025+.075*p.z))
        return result
    return UV._triangle_uv(v,i,bounds)

static func mesh_with_uv(source:ArrayMesh)->ArrayMesh:
    if source==null or source.get_surface_count()!=1 or source.get_blend_shape_count()!=0 or source.get_faces().size()!=300 or source.surface_get_primitive_type(0)!=Mesh.PRIMITIVE_TRIANGLES:return null
    if (source.surface_get_format(0)&(Mesh.ARRAY_FORMAT_INDEX|Mesh.ARRAY_FORMAT_TEX_UV|Mesh.ARRAY_FORMAT_TEX_UV2))!=0:return null
    var arrays:Array=source.surface_get_arrays(0)
    var v:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
    var ns:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
    var bounds:AABB=source.get_aabb()
    if v.size()!=300 or ns.size()!=v.size() or not bounds.size.is_finite() or minf(bounds.size.x,minf(bounds.size.y,bounds.size.z))<=.01:return null
    var uv:=PackedVector2Array()
    var tangents:=PackedFloat32Array()
    uv.resize(v.size())
    tangents.resize(v.size()*4)
    for i in range(0,v.size(),3):
        var coords:PackedVector2Array=_triangle_uv(v,i,bounds)
        if coords.size()!=3:return null
        var a:Vector2=coords[1]-coords[0]
        var b:Vector2=coords[2]-coords[0]
        var det:float=a.cross(b)
        if not is_finite(det) or absf(det)<1e-9:return null
        var e1:Vector3=v[i+1]-v[i]
        var e2:Vector3=v[i+2]-v[i]
        var raw:Vector3=(e1*b.y-e2*a.y)/det
        var bitangent:Vector3=(e2*a.x-e1*b.x)/det
        for j in range(3):
            var k:int=i+j
            var n:Vector3=ns[k]
            var t:Vector3=(raw-n*raw.dot(n)).normalized()
            if t.length_squared()<.9:t=TangentCheck._safe_tangent(n)
            if not t.is_finite() or absf(t.length()-1.0)>.0002 or absf(n.dot(t))>.0002:return null
            uv[k]=coords[j]
            tangents[4*k]=t.x
            tangents[4*k+1]=t.y
            tangents[4*k+2]=t.z
            tangents[4*k+3]=1.0 if n.cross(t).dot(bitangent)>=0.0 else -1.0
    arrays[Mesh.ARRAY_TEX_UV]=uv
    arrays[Mesh.ARRAY_TANGENT]=tangents
    var mesh:=ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    mesh.surface_set_material(0,source.surface_get_material(0))
    mesh.surface_set_name(0,source.surface_get_name(0))
    var out:Array=mesh.surface_get_arrays(0)
    if mesh.get_aabb()!=bounds or mesh.get_faces()!=source.get_faces() or out[Mesh.ARRAY_VERTEX]!=v or not TangentCheck._basis_valid(out):return null
    for channel in range(Mesh.ARRAY_MAX):
        if channel not in [Mesh.ARRAY_NORMAL,Mesh.ARRAY_TANGENT,Mesh.ARRAY_TEX_UV] and out[channel]!=arrays[channel]:return null
    var decoded:PackedVector3Array=out[Mesh.ARRAY_NORMAL]
    for i in range(ns.size()):
        if decoded[i].dot(ns[i])<.99999:return null
    return mesh

static func _attachments(torso:Node3D)->Array[Dictionary]:
    var result:Array[Dictionary]=[]
    for i in range(ATTACHMENTS.size()):
        var badge:MeshInstance3D=torso.get_node_or_null(NodePath(ATTACHMENTS[i])) as MeshInstance3D
        if not Head._opaque(badge,torso) or badge.visible!=EXPECTED_VISIBILITY[i]:return []
        result.append({"id":badge.get_instance_id(),"mesh":badge.mesh,"material":badge.material_override,"transform":badge.transform,"visible":badge.visible})
    return result

static func select(actor:Node3D,enabled:bool)->bool:
    if not is_instance_valid(actor) or actor.is_queued_for_deletion() or str(actor.get_meta("tarvoka_infantry_role",""))!="line" or int(actor.get_meta("tarvoka_infantry_lod",0))!=8 or not bool(actor.get_meta(Armor.FLAG,false)) or not bool(actor.get_meta(Pack.FLAG,false)):return false
    var torso:Node3D=actor.find_child("TorsoRig",true,false) as Node3D
    if not is_instance_valid(torso) or torso.is_queued_for_deletion():return false
    var part:MeshInstance3D=torso.get_node_or_null(NodePath(BODY)) as MeshInstance3D
    var attachments:Array[Dictionary]=_attachments(torso)
    if not Head._opaque(part,torso) or not part.visible or not part.mesh is ArrayMesh or attachments.size()!=ATTACHMENTS.size():return false
    var active:bool=actor.has_meta(FLAG)
    if active and actor.get_meta(FLAG)!=true:return false
    var bank:Dictionary={}
    if actor.has_meta(BANK):
        var stored:Variant=actor.get_meta(BANK)
        if not stored is Dictionary:return false
        bank=stored
    elif active:return false
    else:
        if not enabled:return true
        var mat:StandardMaterial3D=part.material_override as StandardMaterial3D
        var next:ArrayMesh=mesh_with_uv(part.mesh as ArrayMesh)
        var coat:StandardMaterial3D=_coat(mat)
        if next==null or coat==null:return false
        bank={"id":part.get_instance_id(),"mesh":part.mesh,"material":mat,"next":next,"coat":coat,"source_roughness":mat.roughness,"maps":[coat.albedo_texture,coat.roughness_texture,coat.normal_texture],"transform":part.transform,"attachments":attachments}
    var old:ArrayMesh=bank.get("mesh") as ArrayMesh
    var next:ArrayMesh=bank.get("next") as ArrayMesh
    var mat:StandardMaterial3D=bank.get("material") as StandardMaterial3D
    var coat:StandardMaterial3D=bank.get("coat") as StandardMaterial3D
    if old==null or next==null or mat==null or coat==null or old==next or mat==coat or old.get_faces()!=next.get_faces() or old.get_aabb()!=next.get_aabb():return false
    if not coat.normal_enabled or coat.normal_texture==null or coat.albedo_texture==null or coat.roughness_texture==null or coat.albedo_color!=mat.albedo_color or coat.metallic!=mat.metallic or coat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED:return false
    if mat.roughness!=bank.get("source_roughness") or mat.normal_enabled or mat.albedo_texture!=null or mat.roughness_texture!=null:return false
    if coat.roughness!=1.0 or coat.normal_scale!=1.0 or coat.roughness_texture_channel!=BaseMaterial3D.TEXTURE_CHANNEL_RED:return false
    if bank.get("maps")!=[coat.albedo_texture,coat.roughness_texture,coat.normal_texture]:return false
    for tex in [coat.albedo_texture,coat.roughness_texture,coat.normal_texture]:
        if tex.get_width()!=SIZE.x or tex.get_height()!=SIZE.y:return false
    if part.get_instance_id()!=bank.get("id") or part.transform!=bank.get("transform") or part.mesh!=(next if active else old) or part.material_override!=(coat if active else mat) or attachments!=bank.get("attachments"):return false
    if active==enabled:return true
    part.mesh=next if enabled else old
    part.material_override=coat if enabled else mat
    if enabled:
        actor.set_meta(BANK,bank)
        actor.set_meta(FLAG,true)
    else:actor.remove_meta(FLAG)
    return true
