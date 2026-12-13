extends RefCounted
class_name TarvokaInfantryGuardEquipmentShellReview

# Fictional exterior art only. Never alters the grips, barrel, lens,
# attachments, muzzle effects, combat properties, or default tactical model.
const Grip=preload("res://scripts/ui/InfantryGuardGripReview.gd")
const Armor=preload("res://scripts/ui/InfantryGuardArmorFinish.gd")
const Panels=preload("res://scripts/ui/InfantryGuardShoulderPanelReview.gd")
const Head=preload("res://scripts/ui/InfantryGuardHeadComparison.gd")
const FLAG:String="tarvoka_guard_equipment_shell_review"
const BANK:String=FLAG+"_bank"
const SIZE:Vector2i=Vector2i(128,128)
const PIECES:Array[String]=["ReceptorFusil","CulataFusil","OpticaFusil"]
const FIXED:Array[String]=["CanonFusil","CargadorFusil","LenteOptica","FaccionMarcadorFusil","V2_GuardamanosFusil","V2_Empunadura","V2_RielSuperior","V2_FaccionCargador"]
const EXTRA_TRIANGLES:int=96

static func _distance(p:Vector2,c:Vector2,half:Vector2,r:float)->float:
    var q:Vector2=(p-c).abs()-half+Vector2.ONE*r
    return q.max(Vector2.ZERO).length()+minf(maxf(q.x,q.y),0.0)-r

static func _height(uv:Vector2)->float:
    # Abstract inset art panels; not a mechanical representation.
    var p:=Vector2((uv.x-.06)/.70,(uv.y-.10)/.80)
    if p.x<.08 or p.x>.92 or p.y<.08 or p.y>.92:return 0.0
    var border:float=1.0-smoothstep(.005,.022,absf(_distance(p,Vector2(.5,.5),Vector2(.34,.34),.095)))
    var inset:float=1.0-smoothstep(-.004,.020,_distance(p,Vector2(.5,.5),Vector2(.23,.21),.075))
    var motif:float=0.0
    for x in [.36,.5,.64]:
        var d:float=absf(p.x-x+.22*(p.y-.5))
        motif=maxf(motif,(1.0-smoothstep(.012,.036,d))*inset)
    return -maxf(.006*border,.007*motif)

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
            var tone:float=lerpf(1.0,.66,depth)
            var r:float=lerpf(source.roughness,minf(1.0,source.roughness+.14),depth)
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

static func _fixed(gun:Node3D)->Array[Dictionary]:
    var result:Array[Dictionary]=[]
    for label in FIXED:
        var p:MeshInstance3D=gun.get_node_or_null(NodePath(label)) as MeshInstance3D
        if not Head._opaque(p,gun) or not p.visible:return []
        result.append({"id":p.get_instance_id(),"mesh":p.mesh,"material":p.material_override,"transform":p.transform})
    return result

static func select(actor:Node3D,enabled:bool)->bool:
    if not is_instance_valid(actor) or actor.is_queued_for_deletion() or actor.get_meta(Grip.FLAG,false)!=true or actor.get_meta(Armor.FLAG,false)!=true:return false
    var rig:Dictionary=Grip._parts(actor)
    if rig.is_empty():return false
    var gun:Node3D=rig["gun"] as Node3D
    if not is_instance_valid(gun) or gun.is_queued_for_deletion():return false
    var fixed:Array[Dictionary]=_fixed(gun)
    if fixed.size()!=FIXED.size():return false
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
        var maps:Dictionary={}
        for label in PIECES:
            var p:MeshInstance3D=gun.get_node_or_null(NodePath(label)) as MeshInstance3D
            if not Head._opaque(p,gun) or not p.visible or not p.mesh is BoxMesh:return false
            var original:BoxMesh=p.mesh as BoxMesh
            var mat:StandardMaterial3D=p.material_override as StandardMaterial3D
            var d:Vector3=original.size
            if not d.is_finite() or minf(d.x,minf(d.y,d.z))<=.02:return false
            # Modest cosmetic bevel, same original outer bounds.
            var rounded:ArrayMesh=Armor.molded_box(d,minf(d.x,minf(d.y,d.z))*.095)
            var next:ArrayMesh=Panels.mesh_with_uv(rounded)
            var coat:StandardMaterial3D=_coat(mat,maps.get(mat.roughness) as StandardMaterial3D)
            if next==null or coat==null or next.get_faces().size()!=132 or original.get_faces().size()!=36:return false
            if not next.get_aabb().position.is_equal_approx(original.get_aabb().position) or not next.get_aabb().size.is_equal_approx(original.get_aabb().size):return false
            maps[mat.roughness]=coat
            rows.append({"id":p.get_instance_id(),"transform":p.transform,"mesh":original,"material":mat,"next":next,"coat":coat})
        bank={"rows":rows,"fixed":fixed,"gun":gun.get_instance_id()}
    var rows:Array=bank.get("rows",[])
    if rows.size()!=PIECES.size() or bank.get("fixed")!=fixed or bank.get("gun")!=gun.get_instance_id():return false
    var parts:Array[MeshInstance3D]=[]
    for i in range(PIECES.size()):
        var p:MeshInstance3D=gun.get_node_or_null(NodePath(PIECES[i])) as MeshInstance3D
        if not Head._opaque(p,gun) or not p.visible or not rows[i] is Dictionary:return false
        var row:Dictionary=rows[i]
        var original:BoxMesh=row.get("mesh") as BoxMesh
        var next:ArrayMesh=row.get("next") as ArrayMesh
        var mat:StandardMaterial3D=row.get("material") as StandardMaterial3D
        var coat:StandardMaterial3D=row.get("coat") as StandardMaterial3D
        if original==null or next==null or mat==null or coat==null or mat==coat or original.get_faces().size()!=36 or next.get_faces().size()!=132:return false
        if not next.get_aabb().position.is_equal_approx(original.get_aabb().position) or not next.get_aabb().size.is_equal_approx(original.get_aabb().size):return false
        if not coat.normal_enabled or coat.normal_texture==null or coat.albedo_texture==null or coat.roughness_texture==null or coat.albedo_color!=mat.albedo_color or coat.metallic!=mat.metallic or coat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED:return false
        if p.get_instance_id()!=row.get("id") or p.transform!=row.get("transform") or p.mesh!=(next if active else original) or p.material_override!=(coat if active else mat):return false
        parts.append(p)
    if enabled==active:return true
    for i in range(parts.size()):
        parts[i].mesh=rows[i]["next"] if enabled else rows[i]["mesh"]
        parts[i].material_override=rows[i]["coat"] if enabled else rows[i]["material"]
    if enabled:
        actor.set_meta(BANK,bank)
        actor.set_meta(FLAG,true)
    else:actor.remove_meta(FLAG)
    return true
