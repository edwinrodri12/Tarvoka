extends RefCounted
class_name TarvokaInfantryGuardLegPanelReview

# Optional fabric pockets and molded knee polymer, on the already beveled
# lower-body comparison. No new nodes or geometry; leave faction emblems intact.
const Lower=preload("res://scripts/ui/InfantryGuardLowerBodyReview.gd")
const UV=preload("res://scripts/ui/InfantryGuardShoulderPanelReview.gd")
const Head=preload("res://scripts/ui/InfantryGuardHeadComparison.gd")
const BadgeSeat=preload("res://scripts/ui/InfantryGuardKneeBadgeReview.gd")
const FLAG:String="tarvoka_guard_leg_panel_review"
const BANK:String=FLAG+"_bank"
const SIZE:Vector2i=Vector2i(128,128)
const PIECES:Array[String]=["Rodillera_-1","Rodillera_1","BolsilloPierna_-1","BolsilloPierna_1"]
const FIXED:Array[String]=["FaccionCinturon","V3_IdentidadRodillaMapa_-1","V3_IdentidadRodillaMapa_1"]

static func _height(uv:Vector2,style:int)->float:
    var p:=Vector2((uv.x-.06)/.70,(uv.y-.10)/.80)
    if p.x<.10 or p.x>.90 or p.y<.10 or p.y>.90:return 0.0
    var fade:float=smoothstep(.10,.18,p.x)*(1.0-smoothstep(.82,.90,p.x))*smoothstep(.10,.18,p.y)*(1.0-smoothstep(.82,.90,p.y))
    if style==0:
        var rim:float=1.0-smoothstep(.008,.028,absf(UV._distance(p,Vector2(.5,.5),Vector2(.31,.29),.11)))
        var inset:float=1.0-smoothstep(-.01,.025,UV._distance(p,Vector2(.5,.5),Vector2(.22,.20),.10))
        var ribs:float=1.0-smoothstep(.025,.07,absf(fposmod(p.y*4.0+absf(p.x-.5)*.55,1.0)-.5))
        return -.008*maxf(rim*.65,ribs*inset)*fade
    var edge:float=absf(UV._distance(p,Vector2(.5,.5),Vector2(.30,.32),.055))
    var seam:float=1.0-smoothstep(.005,.022,edge)
    var flap:float=(1.0-smoothstep(.009,.028,absf(p.y-.32)))*smoothstep(.22,.30,p.x)*(1.0-smoothstep(.70,.78,p.x))
    var stitch:float=(1.0-smoothstep(.007,.020,absf(edge-.032)))*smoothstep(.25,.80,.5+.5*sin(TAU*(p.x+p.y)*24.0))
    var weave:float=(.5+.5*sin(TAU*p.x*17.0))*(.5+.5*sin(TAU*p.y*21.0))
    return -fade*maxf(.007*seam,maxf(.008*flap,maxf(.004*stitch,.0016*weave)))

static func _coat(source:StandardMaterial3D,style:int,shared:StandardMaterial3D=null)->StandardMaterial3D:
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
            grid[(y+1)*stride+x+1]=_height(Vector2((float(x)+.5)*step.x,(float(y)+.5)*step.y),style)
    for y in range(SIZE.y):
        for x in range(SIZE.x):
            var i:int=(y+1)*stride+x+1
            var depth:float=clampf(-grid[i]/.009,0.0,1.0)
            var tone:float=lerpf(1.0,.53 if style==0 else .65,depth)
            var r:float=lerpf(source.roughness,minf(1.0,source.roughness+(.08 if style==0 else .12)),depth)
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

static func _hardware(actor:Node3D,canonical:bool=false)->Array[Dictionary]:
    var result:Array[Dictionary]=[]
    for label in FIXED:
        var part:MeshInstance3D=actor.find_child(label,true,false) as MeshInstance3D
        if not is_instance_valid(part) or not part.visible or not Head._opaque(part,part.get_parent() as Node3D):return []
        if canonical:
            var entry:Dictionary=BadgeSeat.canonical(actor,part)
            if entry.is_empty():return []
            result.append(entry)
        else:result.append({"id":part.get_instance_id(),"mesh":part.mesh,"material":part.material_override,"transform":part.transform,"visible":part.visible})
    return result

# Evaluate the actual sculpted thigh in its common parent coordinates.
# A conservative outer envelope prevents clipping across the pocket bevel;
# barycentric section at its center proves the inner face still embeds.
static func pocket_seat(actor:Node3D,part:MeshInstance3D,original:Transform3D,mesh:Mesh)->Dictionary:
    if not is_instance_valid(part) or mesh==null or not original.basis.is_equal_approx(Basis.IDENTITY):return {}
    var side:float=-1.0 if str(part.name).ends_with("_-1") else 1.0
    var thigh:MeshInstance3D=actor.find_child("V2_MusloTaper_%d"%int(side),true,false) as MeshInstance3D
    if not is_instance_valid(thigh) or not thigh.visible or thigh.get_parent()!=part.get_parent() or not Head._opaque(thigh,part.get_parent() as Node3D):return {}
    var faces:PackedVector3Array=thigh.mesh.get_faces()
    if faces.size()<24 or faces.size()%3!=0:return {}
    var outer:float=-INF
    var section:float=-INF
    var p:=Vector2(original.origin.y,original.origin.z)
    for i in range(0,faces.size(),3):
        var va:Vector3=thigh.transform*faces[i]
        var vb:Vector3=thigh.transform*faces[i+1]
        var vc:Vector3=thigh.transform*faces[i+2]
        if not va.is_finite() or not vb.is_finite() or not vc.is_finite():return {}
        outer=maxf(outer,maxf(va.x*side,maxf(vb.x*side,vc.x*side)))
        var a:=Vector2(va.y,va.z)
        var b:=Vector2(vb.y,vb.z)
        var c:=Vector2(vc.y,vc.z)
        var den:float=(b-a).cross(c-a)
        if absf(den)<1e-10:continue
        var u:float=(p-a).cross(c-a)/den
        var v:float=(b-a).cross(p-a)/den
        if u>=-.00001 and v>=-.00001 and u+v<=1.00001:
            section=maxf(section,side*(va.x+u*(vb.x-va.x)+v*(vc.x-va.x)))
    if not is_finite(outer) or not is_finite(section):return {}
    var box:AABB=mesh.get_aabb()
    if not box.size.is_finite() or not is_equal_approx(box.get_center().x,0.0):return {}
    var half:float=box.size.x*.5
    var shift:float=maxf(0.0,outer+.020-(side*original.origin.x+half))
    var target:Transform3D=original
    target.origin.x+=side*shift
    var gap:float=side*target.origin.x+half-outer
    var overlap:float=section-(side*target.origin.x-half)
    if shift<.005 or shift>.035 or gap<.01999 or overlap<.015:return {}
    return {"target":target,"shift":shift,"clearance":gap,"overlap":overlap,"thigh_id":thigh.get_instance_id(),"thigh_faces":faces,"thigh_transform":thigh.transform}

static func select(actor:Node3D,enabled:bool)->bool:
    if not is_instance_valid(actor) or actor.is_queued_for_deletion() or str(actor.get_meta("tarvoka_infantry_role",""))!="line" or int(actor.get_meta("tarvoka_infantry_lod",0))!=8 or actor.get_meta(Lower.FLAG,false)!=true:return false
    var hardware:Array[Dictionary]=_hardware(actor,true)
    if hardware.size()!=3:return false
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
            var next:ArrayMesh=UV.mesh_with_uv(part.mesh as ArrayMesh)
            var style:int=0 if label.begins_with("Rodillera") else 1
            var atlas_key:String="%d:%s"%[style,str(original.roughness)]
            var material_key:String="%d:%d"%[style,original.get_instance_id()]
            var coat:StandardMaterial3D=coats.get(material_key) as StandardMaterial3D
            if coat==null:
                coat=_coat(original,style,maps_by_roughness.get(atlas_key) as StandardMaterial3D)
                if coat!=null:
                    coats[material_key]=coat
                    maps_by_roughness[atlas_key]=coat
            if next==null or coat==null:return false
            var placement:Dictionary={}
            var target:Transform3D=part.transform
            if style==1:
                placement=pocket_seat(actor,part,part.transform,part.mesh)
                if placement.is_empty():return false
                target=placement["target"]
            rows.append({"placement":placement,"target_transform":target,"id":part.get_instance_id(),"parent":part.get_parent().get_instance_id(),"transform":part.transform,"mesh":part.mesh,"material":original,"next":next,"coat":coat,"source_roughness":original.roughness,"maps":[coat.albedo_texture,coat.roughness_texture,coat.normal_texture]})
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
        var original_transform:Variant=row.get("transform")
        var target_transform:Variant=row.get("target_transform")
        if not original_transform is Transform3D or not target_transform is Transform3D:return false
        if PIECES[i].begins_with("Bolsillo"):
            var placement:Dictionary=pocket_seat(actor,part,original_transform,original)
            if placement.is_empty() or placement!=row.get("placement") or placement["target"]!=target_transform:return false
        elif target_transform!=original_transform or row.get("placement")!={}:return false
        if part.get_instance_id()!=row.get("id") or part.get_parent().get_instance_id()!=row.get("parent") or part.transform!=(target_transform if active else original_transform) or part.mesh!=(next if active else original) or part.material_override!=(coat if active else mat):return false
        pads.append(part)
    if active==enabled:return true
    for i in range(pads.size()):
        pads[i].transform=rows[i]["target_transform"] if enabled else rows[i]["transform"]
        pads[i].mesh=rows[i]["next"] if enabled else rows[i]["mesh"]
        pads[i].material_override=rows[i]["coat"] if enabled else rows[i]["material"]
    if enabled:
        actor.set_meta(BANK,bank)
        actor.set_meta(FLAG,true)
    else:actor.remove_meta(FLAG)
    return true
