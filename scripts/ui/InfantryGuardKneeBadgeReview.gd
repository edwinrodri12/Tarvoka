extends RefCounted
class_name TarvokaInfantryGuardKneeBadgeReview

# Cosmetic seating of the existing faction plates. Retain exact material,
# width, height, triangle count and node identity. No tactical-default edits.
const Armor=preload("res://scripts/ui/InfantryGuardArmorFinish.gd")
const Head=preload("res://scripts/ui/InfantryGuardHeadComparison.gd")
const FLAG:String="tarvoka_guard_knee_badge_review"
const BANK:String=FLAG+"_bank"
const PIECES:Array[String]=["V3_IdentidadRodillaMapa_-1","V3_IdentidadRodillaMapa_1"]

static func _eligible(actor:Node3D)->bool:
    return is_instance_valid(actor) and not actor.is_queued_for_deletion() and str(actor.get_meta("tarvoka_infantry_role",""))=="line" and int(actor.get_meta("tarvoka_infantry_lod",0))==8 and actor.get_meta(Armor.FLAG,false)==true

# Intersect the existing knee surface at the badge center in common parent
# coordinates. UV-only variants and the earlier bevel retain that plane.
static func _front(actor:Node3D,part:MeshInstance3D,origin:Vector3)->Dictionary:
    var side:int=-1 if str(part.name).ends_with("_-1") else 1
    var knee:MeshInstance3D=actor.find_child("Rodillera_%d"%side,true,false) as MeshInstance3D
    if not is_instance_valid(knee) or not knee.visible or knee.get_parent()!=part.get_parent() or not Head._opaque(knee,part.get_parent() as Node3D):return {}
    if not knee.transform.basis.is_equal_approx(Basis.IDENTITY):return {}
    var faces:PackedVector3Array=knee.mesh.get_faces()
    if faces.size()<36 or faces.size()%3!=0:return {}
    var p:=Vector2(origin.x,origin.y)
    var front:float=INF
    for i in range(0,faces.size(),3):
        var va:Vector3=knee.transform*faces[i]
        var vb:Vector3=knee.transform*faces[i+1]
        var vc:Vector3=knee.transform*faces[i+2]
        if not va.is_finite() or not vb.is_finite() or not vc.is_finite():return {}
        var a:=Vector2(va.x,va.y)
        var b:=Vector2(vb.x,vb.y)
        var c:=Vector2(vc.x,vc.y)
        var den:float=(b-a).cross(c-a)
        if absf(den)<1e-10:continue
        var u:float=(p-a).cross(c-a)/den
        var v:float=(b-a).cross(p-a)/den
        if u>=-.00001 and v>=-.00001 and u+v<=1.00001:
            front=minf(front,va.z+u*(vb.z-va.z)+v*(vc.z-va.z))
    if not is_finite(front):return {}
    return {"id":knee.get_instance_id(),"front":front,"transform":knee.transform}

static func _placement(actor:Node3D,part:MeshInstance3D,old:ArrayMesh,original:Transform3D)->Dictionary:
    if not original.basis.is_equal_approx(Basis.IDENTITY) or old==null or old.get_faces().size()!=132:return {}
    var box:AABB=old.get_aabb()
    if not box.size.is_finite() or not box.get_center().is_equal_approx(Vector3.ZERO):return {}
    var support:Dictionary=_front(actor,part,original.origin)
    if support.is_empty():return {}
    var front:float=support["front"]
    var gap:float=front-(original.origin.z+box.end.z)
    if gap<.001 or gap>.025:return {}
    var depth:float=box.size.z*.55
    var overlap:float=.006
    var target:Transform3D=original
    target.origin.z=front+overlap-depth*.5
    var shift:float=target.origin.z-original.origin.z
    var protrusion:float=depth-overlap
    if depth<.012 or shift<.005 or shift>.04 or protrusion<.008:return {}
    return {"target":target,"size":Vector3(box.size.x,box.size.y,depth),"old_gap":gap,"overlap":overlap,"protrusion":protrusion,"shift":shift,"support":support}

static func _valid_row(actor:Node3D,part:MeshInstance3D,row:Dictionary,active:bool)->bool:
    if not is_instance_valid(part) or not part.visible or not Head._opaque(part,part.get_parent() as Node3D):return false
    var old:ArrayMesh=row.get("mesh") as ArrayMesh
    var next:ArrayMesh=row.get("next") as ArrayMesh
    var original:Variant=row.get("transform")
    var target:Variant=row.get("target")
    if old==null or next==null or old==next or not original is Transform3D or not target is Transform3D:return false
    if part.get_instance_id()!=row.get("id") or part.get_parent().get_instance_id()!=row.get("parent") or part.material_override!=row.get("material"):return false
    if part.mesh!=(next if active else old) or part.transform!=(target if active else original):return false
    var placement:Dictionary=_placement(actor,part,old,original)
    var stored:Variant=row.get("placement")
    if placement.is_empty() or not stored is Dictionary:return false
    if placement["target"]!=target or not (next.get_aabb().size as Vector3).is_equal_approx(placement["size"]) or next.get_faces().size()!=132:return false
    if placement["support"]["id"]!=stored["support"]["id"] or placement["support"]["transform"]!=stored["support"]["transform"] or absf(placement["support"]["front"]-stored["support"]["front"])>1e-6:return false
    return true

# Other reversible layers may request the original hardware identity only
# after checking the actual active badge bank. Their public evidence still
# reports the live mesh and transform, not this canonical dependency record.
static func canonical(actor:Node3D,part:MeshInstance3D)->Dictionary:
    if not is_instance_valid(part):return {}
    var actual:Dictionary={"id":part.get_instance_id(),"mesh":part.mesh,"material":part.material_override,"transform":part.transform,"visible":part.visible}
    if str(part.name) not in PIECES or not actor.has_meta(FLAG):return actual
    if not _eligible(actor) or actor.get_meta(FLAG)!=true:return {}
    var bank:Variant=actor.get_meta(BANK,{})
    if not bank is Dictionary or not bank.get("rows") is Array or bank["rows"].size()!=2:return {}
    var i:int=PIECES.find(str(part.name))
    if not bank["rows"][i] is Dictionary:return {}
    var row:Dictionary=bank["rows"][i]
    if not _valid_row(actor,part,row,true):return {}
    return {"id":row["id"],"mesh":row["mesh"],"material":row["material"],"transform":row["transform"],"visible":true}

static func select(actor:Node3D,enabled:bool)->bool:
    if not _eligible(actor):return false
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
        var fresh:Array[Dictionary]=[]
        for label in PIECES:
            var part:MeshInstance3D=actor.find_child(label,true,false) as MeshInstance3D
            if not is_instance_valid(part) or not part.visible or not Head._opaque(part,part.get_parent() as Node3D) or not part.mesh is ArrayMesh:return false
            var old:ArrayMesh=part.mesh as ArrayMesh
            var p:Dictionary=_placement(actor,part,old,part.transform)
            if p.is_empty():return false
            var size:Vector3=p["size"]
            var next:ArrayMesh=Armor.molded_box(size,minf(.004,size.z*.22))
            if next==null or next.get_faces().size()!=132 or not next.get_aabb().size.is_equal_approx(size):return false
            fresh.append({"id":part.get_instance_id(),"parent":part.get_parent().get_instance_id(),"mesh":old,"next":next,"material":part.material_override,"transform":part.transform,"target":p["target"],"placement":p})
        bank={"rows":fresh}
    var stored_rows:Variant=bank.get("rows")
    if not stored_rows is Array or stored_rows.size()!=2:return false
    var live:Array[MeshInstance3D]=[]
    for i in range(PIECES.size()):
        var part:MeshInstance3D=actor.find_child(PIECES[i],true,false) as MeshInstance3D
        if not stored_rows[i] is Dictionary or not _valid_row(actor,part,stored_rows[i],active):return false
        live.append(part)
    if active==enabled:return true
    for i in range(live.size()):
        live[i].mesh=stored_rows[i]["next"] if enabled else stored_rows[i]["mesh"]
        live[i].transform=stored_rows[i]["target"] if enabled else stored_rows[i]["transform"]
    if enabled:
        actor.set_meta(BANK,bank)
        actor.set_meta(FLAG,true)
    else:actor.remove_meta(FLAG)
    return true
