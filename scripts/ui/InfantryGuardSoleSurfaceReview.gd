extends RefCounted
class_name TarvokaInfantryGuardSoleSurfaceReview

# Optional molded rubber sole detail. Exact existing ground contact, geometry,
# neighboring boot resources and tactical defaults remain unchanged.
const Boot=preload("res://scripts/ui/InfantryGuardBootFinish.gd")
const Shoulder=preload("res://scripts/ui/InfantryGuardShoulderReview.gd")
const Head=preload("res://scripts/ui/InfantryGuardHeadComparison.gd")
const BadgeSeat=preload("res://scripts/ui/InfantryGuardKneeBadgeReview.gd")
const Upper=preload("res://scripts/ui/InfantryGuardBootUpperReview.gd")
const Toe=preload("res://scripts/ui/InfantryGuardToeCapReview.gd")
const TangentCheck=preload("res://scripts/ui/InfantryGuardMaskSurfaceReview.gd")
const FLAG:String="tarvoka_guard_sole_surface_review"
const BANK:String=FLAG+"_bank"
const SIZE:Vector2i=Vector2i(128,128)
const PIECES:Array[String]=["V2_Suela_-1","V2_Suela_1"]

static func _distance(p:Vector2,c:Vector2,half:Vector2,r:float)->float:
    var q:Vector2=(p-c).abs()-half+Vector2.ONE*r
    return q.max(Vector2.ZERO).length()+minf(maxf(q.x,q.y),0.0)-r

static func _height(uv:Vector2)->float:
    if uv.x<.085 or uv.x>.735:return 0.0
    # Side wall: a restrained horizontal seam and diagonal molded rib motif.
    if uv.y>=.18 and uv.y<=.44:
        var p:=Vector2((uv.x-.06)/.70,(uv.y-.18)/.26)
        var envelope:float=smoothstep(.06,.13,p.x)*(1.0-smoothstep(.87,.94,p.x))*smoothstep(.09,.20,p.y)*(1.0-smoothstep(.80,.91,p.y))
        var seam:float=1.0-smoothstep(.018,.065,absf(p.y-.70))
        var ribs:float=1.0-smoothstep(.035,.11,absf(fposmod(p.x*5.0+p.y*.45,1.0)-.5))
        return -.007*maxf(seam,ribs*.72)*envelope
    # Underside: decorative non-geometric rubber pattern; never changes contact.
    if uv.y>=.52 and uv.y<=.90:
        var p:=Vector2((uv.x-.06)/.70,(uv.y-.52)/.38)
        var envelope:float=smoothstep(.07,.14,p.x)*(1.0-smoothstep(.86,.93,p.x))*smoothstep(.08,.16,p.y)*(1.0-smoothstep(.84,.92,p.y))
        var center:float=1.0-smoothstep(.026,.06,absf(p.x-.5))
        var cross:float=1.0-smoothstep(.030,.10,absf(fposmod(p.y*5.0+absf(p.x-.5)*1.1,1.0)-.5))
        return -.008*maxf(center,cross)*envelope
    return 0.0

static func _coat(source:StandardMaterial3D,shared:StandardMaterial3D=null)->StandardMaterial3D:
    if source==null or source.normal_enabled or source.albedo_texture!=null or source.roughness_texture!=null or source.vertex_color_use_as_albedo or source.uv1_triplanar or source.uv1_scale!=Vector3.ONE or source.uv1_offset!=Vector3.ZERO or source.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or source.albedo_color.a<.999 or source.emission_enabled:return null
    # Map content depends only on roughness, not on faction tint or source RID.
    # Preserve each distinct material while sharing the immutable texture set.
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
            grid[(y+1)*stride+x+1]=_height(Vector2((float(x)+.5)*step.x,(float(y)+.5)*step.y))
    for y in range(SIZE.y):
        for x in range(SIZE.x):
            var i:int=(y+1)*stride+x+1
            var depth:float=clampf(-grid[i]/.009,0.0,1.0)
            var tone:float=lerpf(1.0,.55,depth)
            var r:float=lerpf(source.roughness,minf(1.0,source.roughness+.14),depth)
            var dx:float=(grid[i+1]-grid[i-1])/(2.0*step.x)
            var dy:float=(grid[i+stride]-grid[i-stride])/(2.0*step.y)
            var n:=Vector3(-dx*.16,-dy*.16,1.0).normalized()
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

static func mesh_with_uv(source:ArrayMesh)->ArrayMesh:
    if source==null or source.get_surface_count()!=1 or source.get_blend_shape_count()!=0 or source.get_faces().size()!=192 or source.surface_get_primitive_type(0)!=Mesh.PRIMITIVE_TRIANGLES:return null
    if (source.surface_get_format(0)&(Mesh.ARRAY_FORMAT_INDEX|Mesh.ARRAY_FORMAT_TEX_UV|Mesh.ARRAY_FORMAT_TEX_UV2))!=0:return null
    var arrays:Array=source.surface_get_arrays(0)
    var v:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
    var ns:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
    var bounds:AABB=source.get_aabb()
    if v.size()!=192 or ns.size()!=v.size() or not bounds.size.is_finite() or minf(bounds.size.x,minf(bounds.size.y,bounds.size.z))<=.01:return null
    var uv:=PackedVector2Array()
    var tangents:=PackedFloat32Array()
    uv.resize(v.size())
    tangents.resize(v.size()*4)
    # Preserve the original 64 triangles. Eight middle-ring quads receive
    # side-wall UVs; eight underside fan triangles use one continuous island.
    # Caps and bevel transitions remain quiet to avoid a normal-map seam.
    var limits:Dictionary={}
    var groups:Array[int]=[]
    var directions:Dictionary={}
    var bottom_count:int=0
    for i in range(0,v.size(),3):
        var n:Vector3=(v[i+2]-v[i]).cross(v[i+1]-v[i]).normalized()
        if not n.is_finite() or n.length_squared()<.99:return null
        var key:int=-1
        if n.y<-.99999:
            var on_bottom:bool=true
            for k in range(3):on_bottom=on_bottom and absf(v[i+k].y-bounds.position.y)<1e-5
            if on_bottom:
                key=-2
                bottom_count+=1
        elif absf(n.y)<.00001:
            key=int(round(atan2(n.z,n.x)*1000.0))+4000
            var direction:=Vector3(-n.z,0,n.x).normalized()
            if not directions.has(key):directions[key]=direction
            direction=directions[key]
            var row:Dictionary=limits.get(key,{"lo":Vector2(INF,INF),"hi":Vector2(-INF,-INF),"count":0})
            for k in range(3):
                var p:=Vector2(v[i+k].dot(direction),v[i+k].y)
                row["lo"]=(row["lo"] as Vector2).min(p)
                row["hi"]=(row["hi"] as Vector2).max(p)
            row["count"]=int(row["count"])+1
            limits[key]=row
        groups.append(key)
    if bottom_count!=8 or limits.size()!=8:return null
    for key in limits:
        if limits[key]["count"]!=2:return null
        var extent:Vector2=limits[key]["hi"]-limits[key]["lo"]
        if not extent.is_finite() or minf(extent.x,extent.y)<.005:return null
    for i in range(0,v.size(),3):
        var e1:Vector3=v[i+1]-v[i]
        var e2:Vector3=v[i+2]-v[i]
        var key:int=groups[int(i/3.0)]
        var coords:=PackedVector2Array([Vector2(.86,.30),Vector2(.96,.30),Vector2(.86,.70)])
        if key==-2:
            for k in range(3):
                var p:=Vector2((v[i+k].x-bounds.position.x)/bounds.size.x,(v[i+k].z-bounds.position.z)/bounds.size.z)
                coords[k]=Vector2(.06+.70*p.x,.52+.38*p.y)
        elif key>=0:
            var direction:Vector3=directions[key]
            var lo:Vector2=limits[key]["lo"]
            var extent:Vector2=limits[key]["hi"]-lo
            for k in range(3):
                var q:Vector2=(Vector2(v[i+k].dot(direction),v[i+k].y)-lo)/extent
                coords[k]=Vector2(.06+.70*q.x,.18+.26*(1.0-q.y))
        var a:Vector2=coords[1]-coords[0]
        var b:Vector2=coords[2]-coords[0]
        var det:float=a.cross(b)
        if not is_finite(det) or absf(det)<1e-9:return null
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

static func _hardware(actor:Node3D,canonical:bool=false)->Array[Dictionary]:
    var result:Array[Dictionary]=[]
    for side in [-1,1]:
        var pad:MeshInstance3D=actor.find_child("V2_Suela_%d"%side,true,false) as MeshInstance3D
        if not is_instance_valid(pad) or not pad.visible:return []
        var parent:Node3D=pad.get_parent() as Node3D
        if not is_instance_valid(parent) or parent.is_queued_for_deletion() or not Head._opaque(pad,parent):return []
        for label in ["V2_BotaMoldeada_%d"%side,"V2_PunteraProtegida_%d"%side,"Bota_%d"%side,"V3_IdentidadRodillaMapa_%d"%side]:
            var part:MeshInstance3D=actor.find_child(label,true,false) as MeshInstance3D
            if not Head._opaque(part,parent) or part.visible==label.begins_with("Bota_"):return []
            if canonical:
                var entry:Dictionary=Upper.canonical(actor,part) if label.begins_with("V2_BotaMoldeada_") else (Toe.canonical(actor,part) if label.begins_with("V2_PunteraProtegida_") else BadgeSeat.canonical(actor,part))
                if entry.is_empty():return []
                result.append(entry)
            else:result.append({"id":part.get_instance_id(),"mesh":part.mesh,"material":part.material_override,"transform":part.transform,"visible":part.visible})
    return result

static func select(actor:Node3D,enabled:bool)->bool:
    if not is_instance_valid(actor) or actor.is_queued_for_deletion() or str(actor.get_meta("tarvoka_infantry_role",""))!="line" or int(actor.get_meta("tarvoka_infantry_lod",0))!=8 or actor.get_meta(Boot.FLAG,false)!=true or actor.get_meta(Shoulder.FLAG,false)!=true:return false
    var hardware:Array[Dictionary]=_hardware(actor,true)
    if hardware.size()!=8:return false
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
            if not part.mesh is ArrayMesh:return false
            var original:StandardMaterial3D=part.material_override as StandardMaterial3D
            if original==null:return false
            var next:ArrayMesh=mesh_with_uv(part.mesh as ArrayMesh)
            var coat:StandardMaterial3D=coats.get(original.get_instance_id()) as StandardMaterial3D
            if coat==null:
                coat=_coat(original,maps_by_roughness.get(original.roughness) as StandardMaterial3D)
                if coat!=null:
                    coats[original.get_instance_id()]=coat
                    maps_by_roughness[original.roughness]=coat
            if next==null or coat==null:return false
            rows.append({"id":part.get_instance_id(),"parent":part.get_parent().get_instance_id(),"transform":part.transform,"mesh":part.mesh,"material":original,"next":next,"coat":coat,"source_roughness":original.roughness,"maps":[coat.albedo_texture,coat.roughness_texture,coat.normal_texture]})
        bank={"rows":rows,"hardware":hardware}
    var stored_rows:Variant=bank.get("rows",[])
    if not stored_rows is Array:return false
    var rows:Array=stored_rows
    if rows.size()!=2 or bank.get("hardware")!=hardware:return false
    var pads:Array[MeshInstance3D]=[]
    for i in range(PIECES.size()):
        var part:MeshInstance3D=actor.find_child(PIECES[i],true,false) as MeshInstance3D
        if not rows[i] is Dictionary:return false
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
        if part.get_instance_id()!=row.get("id") or part.get_parent().get_instance_id()!=row.get("parent") or part.transform!=row.get("transform") or part.mesh!=(next if active else original) or part.material_override!=(coat if active else mat):return false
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
