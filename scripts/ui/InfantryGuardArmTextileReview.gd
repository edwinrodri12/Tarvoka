extends RefCounted
class_name TarvokaInfantryGuardArmTextileReview

# Experimental fabric, retaining all original closed tapered geometry.
# Do not modify faction markings, armor, physical contact or tactical defaults.
const Face=preload("res://scripts/ui/InfantryGuardFaceFinish.gd")
const Head=preload("res://scripts/ui/InfantryGuardHeadComparison.gd")
const Grip=preload("res://scripts/ui/InfantryGuardGripReview.gd")
const UV=preload("res://scripts/ui/InfantryGuardHelmetPanelReview.gd")
const TangentCheck=preload("res://scripts/ui/InfantryGuardMaskSurfaceReview.gd")
const FLAG:String="tarvoka_guard_arm_textile_review"
const BANK:String=FLAG+"_bank"
const SIZE:Vector2i=Vector2i(128,128)
const PIECES:Array[String]=["V2_MangaCerrada_-1","V2_MangaCerrada_1","V2_AntebrazoCerrado_-1","V2_AntebrazoCerrado_1"]
const FIXED:Array[String]=["V3_IdentidadMangaMapa_-1","V3_IdentidadMangaMapa_1"]

static func _height(uv:Vector2,style:int)->float:
    var p:=Vector2(fposmod(uv.x,1.0),(uv.y-.15)/.80)
    var fade:float=smoothstep(.10,.19,p.x)*(1.0-smoothstep(.81,.90,p.x))*smoothstep(.07,.15,p.y)*(1.0-smoothstep(.85,.94,p.y))
    if fade<=0.0:return 0.0
    # Distinct sleeve seam and articulated lower-arm reinforcement stitching.
    var seam_x:float=.65+.025*sin(TAU*(p.y+.19))
    var seam:float=1.0-smoothstep(.004,.017,absf(p.x-seam_x))
    var stitch:float=(1.0-smoothstep(.004,.012,absf(p.x-seam_x-.026)))*smoothstep(.32,.83,.5+.5*sin(TAU*p.y*25.0))
    var wrinkle:float=0.0
    for i in range(2):
        var y:float=(.25 if style==0 else .47)+float(i)*.18+.075*sin(TAU*(p.x+.12+float(i)*.21))
        var gate:float=smoothstep(.16,.30,p.x)*(1.0-smoothstep(.57+.10*float(i),.83,p.x))
        wrinkle=maxf(wrinkle,(1.0-smoothstep(.004,.034,absf(p.y-y)))*gate)
    var cuff:float=(1.0-smoothstep(.004,.022,absf(p.y-.20-.026*cos(TAU*p.x)))) if style==1 else 0.0
    var weave:float=(.5+.5*sin(TAU*(p.x*21.0+p.y*15.0)))*(.5+.5*sin(TAU*(p.x*16.0-p.y*20.0)))
    return -fade*maxf(.0045*seam,maxf(.0025*stitch,maxf(.005*wrinkle,maxf(.0055*cuff,.0007*weave))))

static func _coat(source:StandardMaterial3D,style:int,shared:StandardMaterial3D=null)->StandardMaterial3D:
    if source==null or source.normal_enabled or source.albedo_texture!=null or source.roughness_texture!=null or source.vertex_color_use_as_albedo or source.uv1_triplanar or source.uv1_scale!=Vector3.ONE or source.uv1_offset!=Vector3.ZERO or source.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or source.albedo_color.a<.999 or source.emission_enabled:return null
    if shared!=null:
        if shared.albedo_texture==null or shared.roughness_texture==null or shared.normal_texture==null:return null
        var copy:StandardMaterial3D=source.duplicate() as StandardMaterial3D
        if copy==null:return null
        copy.albedo_texture=shared.albedo_texture
        copy.roughness=1.0
        copy.roughness_texture=shared.roughness_texture
        copy.roughness_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_RED
        copy.normal_enabled=true
        copy.normal_scale=1.0
        copy.normal_texture=shared.normal_texture
        return copy
    var albedo:=Image.create(SIZE.x,SIZE.y,false,Image.FORMAT_RGB8)
    var rough:=Image.create(SIZE.x,SIZE.y,false,Image.FORMAT_R8)
    var normal:=Image.create(SIZE.x,SIZE.y,false,Image.FORMAT_RGB8)
    var step:=Vector2(1.0/float(SIZE.x),1.0/float(SIZE.y))
    var stride:int=SIZE.x+2
    var grid:=PackedFloat64Array()
    grid.resize(stride*(SIZE.y+2))
    for y in range(-1,SIZE.y+1):
        for x in range(-1,SIZE.x+1):
            grid[(y+1)*stride+x+1]=_height(Vector2((float(x)+.5)*step.x,(float(y)+.5)*step.y),style)
    for y in range(SIZE.y):
        for x in range(SIZE.x):
            var i:int=(y+1)*stride+x+1
            var depth:float=clampf(-grid[i]/.007,0.0,1.0)
            var tone:float=lerpf(1.0,.79,depth)
            var r:float=lerpf(source.roughness,minf(1.0,source.roughness+.10),depth)
            var dx:float=(grid[i+1]-grid[i-1])/(2.0*step.x)
            var dy:float=(grid[i+stride]-grid[i-stride])/(2.0*step.y)
            var n:=Vector3(-dx*.17,-dy*.17,1.0).normalized()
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
    if source==null or source.get_surface_count()!=1 or source.get_blend_shape_count()!=0 or source.get_faces().size() not in [162,216] or source.surface_get_primitive_type(0)!=Mesh.PRIMITIVE_TRIANGLES:return null
    if (source.surface_get_format(0)&(Mesh.ARRAY_FORMAT_INDEX|Mesh.ARRAY_FORMAT_TEX_UV|Mesh.ARRAY_FORMAT_TEX_UV2))!=0:return null
    var arrays:Array=source.surface_get_arrays(0)
    var v:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
    var ns:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
    var bounds:AABB=source.get_aabb()
    if v.size() not in [162,216] or ns.size()!=v.size() or not bounds.size.is_finite() or minf(bounds.size.x,minf(bounds.size.y,bounds.size.z))<=.01:return null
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

static func _hardware(actor:Node3D)->Array[Dictionary]:
    var result:Array[Dictionary]=[]
    for label in FIXED:
        var p:MeshInstance3D=actor.find_child(label,true,false) as MeshInstance3D
        if not is_instance_valid(p) or not p.visible or not Head._opaque(p,p.get_parent() as Node3D):return []
        result.append({"id":p.get_instance_id(),"mesh":p.mesh,"material":p.material_override,"transform":p.transform})
    return result

# Shoulder panel's dependency may use the certified original sleeve resource,
# while its public evidence continues reporting the live sleeve.
static func canonical(actor:Node3D,part:MeshInstance3D)->Dictionary:
    if not is_instance_valid(part):return {}
    var actual:Dictionary={"id":part.get_instance_id(),"mesh":part.mesh,"material":part.material_override,"transform":part.transform,"visible":part.visible}
    if str(part.name) not in PIECES or not actor.has_meta(FLAG):return actual
    if actor.get_meta(FLAG)!=true or not select(actor,true):return {}
    var bank:Dictionary=actor.get_meta(BANK)
    var row:Dictionary=bank["rows"][PIECES.find(str(part.name))]
    return {"id":row["id"],"mesh":row["mesh"],"material":row["material"],"transform":part.transform,"visible":true}

static func select(actor:Node3D,enabled:bool)->bool:
    if not is_instance_valid(actor) or actor.is_queued_for_deletion() or str(actor.get_meta("tarvoka_infantry_role",""))!="line" or int(actor.get_meta("tarvoka_infantry_lod",0))!=8 or actor.get_meta(Face.FLAG,false)!=true:return false
    var hardware:Array[Dictionary]=_hardware(actor)
    if hardware.size()!=2 or Grip._parts(actor).is_empty() or actor.get_meta(Grip.FLAG,false)!=true:return false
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
        var rows:Array[Dictionary]=[]
        var coats:Dictionary={}
        var maps_by_roughness:Dictionary={}
        for label in PIECES:
            var part:MeshInstance3D=actor.find_child(label,true,false) as MeshInstance3D
            if not is_instance_valid(part) or not part.visible or not Head._opaque(part,part.get_parent() as Node3D) or not part.mesh is ArrayMesh:return false
            var original:StandardMaterial3D=part.material_override as StandardMaterial3D
            if original==null:return false
            var next:ArrayMesh=mesh_with_uv(part.mesh as ArrayMesh)
            var style:int=0 if label.begins_with("V2_Manga") else 1
            var key:String="%d:%s"%[style,str(original.roughness)]
            var material_key:String="%d:%d"%[style,original.get_instance_id()]
            var coat:StandardMaterial3D=coats.get(material_key) as StandardMaterial3D
            if coat==null:
                coat=_coat(original,style,maps_by_roughness.get(key) as StandardMaterial3D)
                if coat!=null:
                    coats[material_key]=coat
                    maps_by_roughness[key]=coat
            if next==null or coat==null:return false
            rows.append({"id":part.get_instance_id(),"parent":part.get_parent().get_instance_id(),"transform":part.transform,"mesh":part.mesh,"material":original,"next":next,"coat":coat,"source_roughness":original.roughness,"maps":[coat.albedo_texture,coat.roughness_texture,coat.normal_texture]})
        bank={"rows":rows,"hardware":hardware}
    var stored_rows:Variant=bank.get("rows",[])
    if not stored_rows is Array:return false
    var rows:Array=stored_rows
    if rows.size()!=PIECES.size() or bank.get("hardware")!=hardware:return false
    var pads:Array[MeshInstance3D]=[]
    for i in range(PIECES.size()):
        var part:MeshInstance3D=actor.find_child(PIECES[i],true,false) as MeshInstance3D
        if not is_instance_valid(part) or not part.visible or not rows[i] is Dictionary:return false
        var row:Dictionary=rows[i]
        var original:ArrayMesh=row.get("mesh") as ArrayMesh
        var next:ArrayMesh=row.get("next") as ArrayMesh
        var mat:StandardMaterial3D=row.get("material") as StandardMaterial3D
        var coat:StandardMaterial3D=row.get("coat") as StandardMaterial3D
        if original==null or next==null or mat==null or coat==null or original==next or mat==coat or original.get_faces()!=next.get_faces() or original.get_aabb()!=next.get_aabb():return false
        if not coat.normal_enabled or coat.normal_texture==null or coat.albedo_texture==null or coat.roughness_texture==null or coat.albedo_color!=mat.albedo_color or coat.metallic!=mat.metallic or coat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED:return false
        if mat.roughness!=row.get("source_roughness") or mat.normal_enabled or mat.albedo_texture!=null or mat.roughness_texture!=null:return false
        if coat.roughness!=1.0 or coat.normal_scale!=1.0 or coat.roughness_texture_channel!=BaseMaterial3D.TEXTURE_CHANNEL_RED:return false
        if row.get("maps")!=[coat.albedo_texture,coat.roughness_texture,coat.normal_texture]:return false
        for tex in [coat.albedo_texture,coat.roughness_texture,coat.normal_texture]:
            if tex.get_width()!=SIZE.x or tex.get_height()!=SIZE.y:return false
        if part.get_instance_id()!=row.get("id") or part.get_parent().get_instance_id()!=row.get("parent") or (str(part.name).begins_with("V2_Manga") and part.transform!=row.get("transform")) or part.mesh!=(next if active else original) or part.material_override!=(coat if active else mat):return false
        pads.append(part)
    if active==enabled:return true
    for i in range(pads.size()):
        pads[i].mesh=rows[i]["next"] if enabled else rows[i]["mesh"]
        pads[i].material_override=rows[i]["coat"] if enabled else rows[i]["material"]
    if enabled:
        actor.set_meta(BANK,bank)
        actor.set_meta(FLAG,true)
    else:actor.remove_meta(FLAG)
    return true
