extends RefCounted
class_name TarvokaInfantryGuardIntegralLowerArmorReview

# Optional integral inspection: existing certified rounded cheek plates and
# continuous PBR chin replace the spherical protection. Never mutate the actor rig,
# tactical default, or independent Jaw/Mask mode flags.
const Head=preload("res://scripts/ui/InfantryGuardHeadComparison.gd")
const Face=Head.Face
const Jaw=preload("res://scripts/ui/InfantryGuardJawReview.gd")
const Mask=preload("res://scripts/ui/InfantryGuardLowerMaskReview.gd")
const Rounded=preload("res://scripts/ui/InfantryGuardRoundedMaskReview.gd")
const Continuous=preload("res://scripts/ui/InfantryGuardContinuousMaskReview.gd")
const Relief=preload("res://scripts/ui/InfantryGuardMaskReliefReview.gd")
const Cheek=preload("res://scripts/ui/InfantryGuardIntegralCheekReview.gd")
const FLAG:String="tarvoka_guard_integral_lower_armor"
const BANK:String=FLAG+"_bank"
const LABELS:Array[String]=[Jaw.CHEEK%-1,Jaw.CHEEK%1,Jaw.CHIN]
const COUNTS:Array[int]=[192,192,192]
const TRIANGLES:int=576

static func eligible(actor:Node3D)->bool:
    return Head.eligible(actor) and not actor.has_meta(Jaw.FLAG) and not actor.has_meta(Mask.FLAG)

static func _pair(index:int,original:Mesh,candidate:Mesh)->bool:
    if not original is SphereMesh or not candidate is ArrayMesh or candidate.get_faces().size()!=COUNTS[index]*3:return false
    var expected:AABB=Continuous.envelope(original.get_aabb()) if index==2 else original.get_aabb()
    return Face._same_bounds(expected,candidate.get_aabb())

static func _contact(chin:MeshInstance3D,visor:MeshInstance3D,original:Mesh,candidate:Mesh)->float:
    var a:AABB=chin.transform*original.get_aabb()
    var b:AABB=chin.transform*candidate.get_aabb()
    var v:AABB=visor.transform*visor.mesh.get_aabb()
    var overlap:float=b.end.y-v.position.y
    if overlap<.002 or overlap>.009 or b.position.z<v.position.z or not is_equal_approx(b.position.x,a.position.x) or not is_equal_approx(b.size.x,a.size.x) or not is_equal_approx(b.position.z,a.position.z) or not is_equal_approx(b.size.z,a.size.z) or not is_equal_approx(b.position.y,a.position.y):return -1.0
    return overlap

static func _pbr_valid(mat:StandardMaterial3D)->bool:
    if mat==null or not mat.normal_enabled or mat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or mat.albedo_color.a<.999:return false
    var maps:Array=[mat.albedo_texture,mat.roughness_texture,mat.normal_texture]
    var ids:Dictionary={}
    for tex in maps:
        if not is_instance_valid(tex) or tex.get_width()!=Relief.TEX_SIZE.x or tex.get_height()!=Relief.TEX_SIZE.y:return false
        ids[tex.get_instance_id()]=true
    return ids.size()==3

# All three rows are checked before writing any live resource. Warm banks
# store resource references and numeric node identities, never actor nodes.
static func _inspect(actor:Node3D,prepare:bool)->Dictionary:
    if not eligible(actor):return {}
    var active:bool=actor.has_meta(FLAG)
    if active and (typeof(actor.get_meta(FLAG))!=TYPE_BOOL or actor.get_meta(FLAG)!=true):return {}
    var head:Node3D=actor.find_child("CabezaRig",true,false) as Node3D
    if not is_instance_valid(head):return {}
    var chin:MeshInstance3D=head.get_node_or_null(NodePath(Jaw.CHIN)) as MeshInstance3D
    if not Head._opaque(chin,head) or not chin.visible:return {}
    var visor:MeshInstance3D=head.get_node_or_null(NodePath(Face.VISOR)) as MeshInstance3D
    if not Head._opaque(visor,head) or not visor.visible:return {}
    var coat:StandardMaterial3D=chin.material_override as StandardMaterial3D
    var rows:Array=[]
    var live:Array[MeshInstance3D]=[]
    var stored:bool=actor.has_meta(BANK)
    if stored:
        var bank:Variant=actor.get_meta(BANK)
        if not bank is Array or bank.size()!=3:return {}
        rows=bank
        if not rows[2] is Dictionary:return {}
        coat=rows[2].get("material") as StandardMaterial3D
    elif active:return {}
    if coat==null or coat.normal_enabled:return {}
    var cheek_coat:StandardMaterial3D=null
    if stored:
        if not rows[0] is Dictionary:return {}
        cheek_coat=rows[0].get("coat") as StandardMaterial3D
    elif prepare:
        cheek_coat=Cheek.coat(coat)
    if (stored or prepare) and (not _pbr_valid(cheek_coat) or cheek_coat==coat):return {}
    var contact:float=0.0
    for i in range(3):
        var part:MeshInstance3D=head.get_node_or_null(NodePath(LABELS[i])) as MeshInstance3D
        if not Head._opaque(part,head) or not part.visible:return {}
        live.append(part)
        if not stored:
            if not part.mesh is SphereMesh:return {}
            if not prepare:continue
            var bounds:AABB=part.mesh.get_aabb()
            var candidate:ArrayMesh
            var next_coat:StandardMaterial3D=coat
            if i==2:
                if not bounds.get_center().is_zero_approx():return {}
                var bevel:ArrayMesh=Jaw.Armor.molded_box(bounds.size,minf(bounds.size.x,minf(bounds.size.y,bounds.size.z))*.29)
                var continuous:ArrayMesh=Continuous.plate(bevel)
                if continuous==null:return {}
                candidate=Relief.mesh_with_uv(continuous)
                next_coat=Relief._coat(coat)
                if not _pbr_valid(next_coat):return {}
            else:
                var side:int=-1 if i==0 else 1
                candidate=Cheek.plate(bounds,side)
                next_coat=cheek_coat
            if not _pair(i,part.mesh,candidate):return {}
            rows.append({"id":part.get_instance_id(),"original":part.mesh,"candidate":candidate,"material":part.material_override,"coat":next_coat,"transform":part.transform})
        var row:Variant=rows[i]
        if not row is Dictionary or row.get("id")!=part.get_instance_id() or row.get("transform")!=part.transform:return {}
        var original:Mesh=row.get("original") as Mesh
        var candidate:Mesh=row.get("candidate") as Mesh
        if not _pair(i,original,candidate) or not row.get("material") is StandardMaterial3D:return {}
        var next_coat:StandardMaterial3D=row.get("coat") as StandardMaterial3D
        if i==2:
            if row.get("material")!=coat or next_coat==coat or next_coat==cheek_coat or not _pbr_valid(next_coat):return {}
            contact=_contact(part,visor,original,candidate)
            if contact<0.0:return {}
        elif next_coat!=cheek_coat:return {}
        if part.mesh!=(candidate if active else original) or part.material_override!=(next_coat if active else row.get("material")):return {}
    return {"active":active,"rows":rows,"live":live,"contact":contact}

static func select(actor:Node3D,enabled:bool)->bool:
    var state:Dictionary=_inspect(actor,enabled)
    if state.is_empty():return false
    if state["active"]==enabled:return true
    for i in range(3):
        var part:MeshInstance3D=state["live"][i]
        var row:Dictionary=state["rows"][i]
        part.mesh=row["candidate"] if enabled else row["original"]
        part.material_override=row["coat"] if enabled else row["material"]
    if enabled:
        actor.set_meta(BANK,state["rows"])
        actor.set_meta(FLAG,true)
    else:
        actor.remove_meta(FLAG)
    return true

static func evidence(actor:Node3D)->Dictionary:
    var state:Dictionary=_inspect(actor,false)
    if state.is_empty() or not state["active"]:return {}
    var result:Array[Dictionary]=[]
    var original_triangles:int=0
    for i in range(3):
        var part:MeshInstance3D=state["live"][i]
        var row:Dictionary=state["rows"][i]
        var original:Mesh=row["original"]
        original_triangles+=int(original.get_faces().size()/3)
        result.append({"name":LABELS[i],"triangles":COUNTS[i],"visible":true,"mesh":str(part.mesh.get_instance_id()),"material":str(part.material_override.get_instance_id())})
    var textures:Array[String]=[]
    for index in [0,2]:
        var mat:StandardMaterial3D=state["rows"][index]["coat"] as StandardMaterial3D
        for tex in [mat.albedo_texture,mat.roughness_texture,mat.normal_texture]:
            var id:String=str(tex.get_instance_id())
            if id in textures:return {}
            textures.append(id)
    return {"parts":result,"original_triangles":original_triangles,"triangles":TRIANGLES,"contact":state["contact"],"textures":textures}
