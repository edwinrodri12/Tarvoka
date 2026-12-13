extends RefCounted
class_name TarvokaInfantryGuardIntegralLowerArmorReview

# Optional integral inspection: existing certified rounded cheek plates and
# beveled chin replace the spherical protection. Never mutate the actor rig,
# tactical default, or independent Jaw/Mask mode flags.
const Head=preload("res://scripts/ui/InfantryGuardHeadComparison.gd")
const Face=Head.Face
const Jaw=preload("res://scripts/ui/InfantryGuardJawReview.gd")
const Mask=preload("res://scripts/ui/InfantryGuardLowerMaskReview.gd")
const Rounded=preload("res://scripts/ui/InfantryGuardRoundedMaskReview.gd")
const FLAG:String="tarvoka_guard_integral_lower_armor"
const BANK:String=FLAG+"_bank"
const LABELS:Array[String]=[Jaw.CHEEK%-1,Jaw.CHEEK%1,Jaw.CHIN]
const COUNTS:Array[int]=[160,160,44]
const TRIANGLES:int=364

static func eligible(actor:Node3D)->bool:
    return Head.eligible(actor) and not actor.has_meta(Jaw.FLAG) and not actor.has_meta(Mask.FLAG)

static func _pair(index:int,original:Mesh,candidate:Mesh)->bool:
    return original is SphereMesh and candidate is ArrayMesh and candidate.get_faces().size()==COUNTS[index]*3 and Face._same_bounds(original.get_aabb(),candidate.get_aabb())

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
    var coat:StandardMaterial3D=chin.material_override as StandardMaterial3D
    if coat.normal_enabled:return {}
    var rows:Array=[]
    var live:Array[MeshInstance3D]=[]
    var stored:bool=actor.has_meta(BANK)
    if stored:
        var bank:Variant=actor.get_meta(BANK)
        if not bank is Array or bank.size()!=3:return {}
        rows=bank
    elif active:return {}
    for i in range(3):
        var part:MeshInstance3D=head.get_node_or_null(NodePath(LABELS[i])) as MeshInstance3D
        if not Head._opaque(part,head) or not part.visible:return {}
        live.append(part)
        if not stored:
            if not part.mesh is SphereMesh:return {}
            if not prepare:continue
            var bounds:AABB=part.mesh.get_aabb()
            var candidate:ArrayMesh
            if i==2:
                if not bounds.get_center().is_zero_approx():return {}
                candidate=Jaw.Armor.molded_box(bounds.size,minf(bounds.size.x,minf(bounds.size.y,bounds.size.z))*.29)
            else:
                var side:int=-1 if i==0 else 1
                var plate:ArrayMesh=Mask.plate(bounds,side)
                if plate==null:return {}
                candidate=Rounded.plate(plate,side)
            if not _pair(i,part.mesh,candidate):return {}
            rows.append({"id":part.get_instance_id(),"original":part.mesh,"candidate":candidate,"material":part.material_override,"coat":coat,"transform":part.transform})
        var row:Variant=rows[i]
        if not row is Dictionary or row.get("id")!=part.get_instance_id() or row.get("transform")!=part.transform or row.get("coat")!=coat:return {}
        var original:Mesh=row.get("original") as Mesh
        var candidate:Mesh=row.get("candidate") as Mesh
        if not _pair(i,original,candidate) or not row.get("material") is StandardMaterial3D:return {}
        if i==2 and row.get("material")!=coat:return {}
        if part.mesh!=(candidate if active else original) or part.material_override!=(coat if active else row.get("material")):return {}
    return {"active":active,"rows":rows,"live":live}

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
    return {"parts":result,"original_triangles":original_triangles,"triangles":TRIANGLES}
