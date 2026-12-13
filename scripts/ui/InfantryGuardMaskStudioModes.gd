extends RefCounted
class_name TarvokaInfantryGuardMaskStudioModes

# A single live actor owns the three independently certified layers.
# This is an inspection-only cycle, not a change to combat/default assets.
const Head=preload("res://scripts/ui/InfantryGuardHeadComparison.gd")
const Jaw=preload("res://scripts/ui/InfantryGuardJawReview.gd")
const Mask=preload("res://scripts/ui/InfantryGuardLowerMaskReview.gd")
const Surface=preload("res://scripts/ui/InfantryGuardMaskSurfaceReview.gd")
const Rounded=preload("res://scripts/ui/InfantryGuardRoundedMaskReview.gd")
const Continuous=preload("res://scripts/ui/InfantryGuardContinuousMaskReview.gd")
const Relief=preload("res://scripts/ui/InfantryGuardMaskReliefReview.gd")
const FLAGS:Array[String]=[Rounded.FLAG,Continuous.FLAG,Relief.FLAG]
const BANKS:Array[String]=[Rounded.BANK,Continuous.BANK,Relief.BANK]
const NAMES:Array[String]=["original","rounded","continuous","pbr"]
const LABELS:Array[String]=[Jaw.CHEEK%-1,Jaw.CHEEK%1,Jaw.CHIN]

static func mode(actor:Node3D)->int:
    if not is_instance_valid(actor):return -1
    var r:bool=actor.has_meta(Rounded.FLAG)
    var c:bool=actor.has_meta(Continuous.FLAG)
    var p:bool=actor.has_meta(Relief.FLAG)
    if (c and not r) or (p and not c):return -1
    return 3 if p else (2 if c else (1 if r else 0))

static func eligible(actor:Node3D)->bool:
    return Head.eligible(actor) and Head.active(actor) and actor.has_meta(Mask.FLAG) and actor.has_meta(Jaw.FLAG) and not actor.has_meta(Surface.FLAG)

static func _snapshot(actor:Node3D)->Dictionary:
    var head:Node3D=actor.find_child("CabezaRig",true,false) as Node3D
    if not is_instance_valid(head):return {}
    var parts:Array[Dictionary]=[]
    for label in LABELS:
        var part:MeshInstance3D=head.get_node_or_null(NodePath(label)) as MeshInstance3D
        if not Head._opaque(part,head) or not part.visible:return {}
        parts.append({"part":part,"mesh":part.mesh,"material":part.material_override})
    var meta:Dictionary={}
    for key in FLAGS+BANKS:
        if actor.has_meta(key):meta[key]=actor.get_meta(key)
    return {"parts":parts,"meta":meta}

static func _rollback(actor:Node3D,saved:Dictionary)->void:
    for row in saved["parts"]:
        var part:MeshInstance3D=row["part"]
        part.mesh=row["mesh"]
        part.material_override=row["material"]
    for key in FLAGS+BANKS:
        if saved["meta"].has(key):actor.set_meta(key,saved["meta"][key])
        elif actor.has_meta(key):actor.remove_meta(key)

static func cycle(actor:Node3D)->bool:
    if not eligible(actor):return false
    var old:int=mode(actor)
    if old<0:return false
    var saved:Dictionary=_snapshot(actor)
    if saved.is_empty():return false
    var ok:bool=false
    match old:
        0:ok=Rounded.select(actor,true)
        1:ok=Continuous.select(actor,true)
        2:ok=Relief.select(actor,true)
        3:ok=Relief.select(actor,false) and Continuous.select(actor,false) and Rounded.select(actor,false)
    if not ok or mode(actor)!=(old+1)%4:
        _rollback(actor,saved)
        return false
    return true

static func clear_inactive_banks(actor:Node3D)->void:
    if mode(actor)!=0:return
    for key in BANKS:
        if actor.has_meta(key):actor.remove_meta(key)

static func evidence(actor:Node3D)->Dictionary:
    if not eligible(actor):return {}
    var value:int=mode(actor)
    if value<0:return {}
    var snap:Dictionary=_snapshot(actor)
    if snap.is_empty():return {}
    var rows:Array[Dictionary]=[]
    for i in range(3):
        var p:MeshInstance3D=snap["parts"][i]["part"]
        var mat:StandardMaterial3D=p.material_override as StandardMaterial3D
        var count:int=int(p.mesh.get_faces().size()/3)
        var expected:int=(44 if value<2 else 192) if i==2 else (80 if value==0 else 160)
        if count!=expected or mat.normal_enabled!=(value==3 and i==2):return {}
        rows.append({"name":LABELS[i],"mesh_id":str(p.mesh.get_instance_id()),"material_id":str(mat.get_instance_id()),"triangles":count,"normal_map":mat.normal_enabled and mat.normal_texture!=null})
    return {"mode":NAMES[value],"parts":rows,"actor":str(actor.get_instance_id())}
