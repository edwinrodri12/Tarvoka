extends RefCounted
class_name TarvokaInfantryGuardGripReview

# Isolated tactical Guard art review. Preserve the original closed meshes,
# materials and pivots; solve the existing forearm between elbow and palm.
const Family=preload("res://scripts/ui/InfantryFamilyV1.gd")
const Finish=preload("res://scripts/ui/InfantrySculptFinishV2.gd")
const FLAG: String="tarvoka_guard_grips_review"
const ELBOW:=Vector3(0,-0.49,0.005)
const REST_GUN:=Vector3(0.23,-0.09,-0.48)
const COMPACT_GUN:=Vector3(0.04,0.015,-0.29)
const LOWER_REACH: float=0.38

static func _parts(model: Node3D)->Dictionary:
    if not is_instance_valid(model) or str(model.get_meta("tarvoka_infantry_role",""))!="line" or not bool(model.get_meta("tarvoka_infantry_sculpt_finish_v2",false)) or bool(model.get_meta("tarvoka_infantry_v2_hero",true)) or int(model.get_meta("tarvoka_infantry_lod",0))!=8:
        return {}
    var gun: Node3D=model.find_child("ArmamentoRig",true,false) as Node3D
    var torso: Node3D=model.find_child("TorsoRig",true,false) as Node3D
    if gun==null or torso==null or gun.get_parent()!=torso:
        return {}
    var rows: Array[Dictionary]=[]
    for side in [-1,1]:
        var arm: Node3D=model.find_child("BrazoRig_%d"%side,true,false) as Node3D
        var palm: MeshInstance3D=model.find_child("V2_PalmaGuante_%d"%side,true,false) as MeshInstance3D
        var forearm: MeshInstance3D=model.find_child("V2_AntebrazoCerrado_%d"%side,true,false) as MeshInstance3D
        var grip: MeshInstance3D=gun.get_node_or_null("V2_Empunadura" if side>0 else "V2_GuardamanosFusil") as MeshInstance3D
        if arm==null or palm==null or forearm==null or grip==null or arm.get_parent()!=torso or forearm.get_parent()!=arm or not forearm.mesh is ArrayMesh or not grip.mesh is BoxMesh or palm.mesh==null:
            return {}
        if palm.get_parent()!=(gun if model.has_meta(FLAG) else arm):
            return {}
        var bounds: AABB=forearm.mesh.get_aabb()
        if bounds.size.y<=0.0:
            return {}
        rows.append({"side":side,"arm":arm,"palm":palm,"forearm":forearm,"grip":grip,"bounds":bounds})
    return {"gun":gun,"rows":rows}

static func _target(row: Dictionary)->Vector3:
    var grip: MeshInstance3D=row["grip"] as MeshInstance3D
    return grip.transform*Vector3(0,-0.025,-0.035) if int(row["side"])>0 else grip.transform*Vector3(0,-0.085,-0.035)

static func _solve(parts: Dictionary,gun_position: Vector3,gun_rotation: Vector3)->Array[Dictionary]:
    var gun_basis:=Basis.from_euler(gun_rotation)
    var gun_transform:=Transform3D(gun_basis,gun_position)
    var edits: Array[Dictionary]=[]
    for row in parts["rows"]:
        var arm: Node3D=row["arm"] as Node3D
        var target: Vector3=_target(row)
        var reach: Vector3=gun_transform*target-arm.position
        var distance: float=reach.length()
        var upper: float=ELBOW.length()
        if distance<0.15 or distance>upper+0.48:
            return []
        var axis: Vector3=reach/distance
        var lower: float=maxf(LOWER_REACH,distance-upper+0.025)
        var projection: float=clampf((upper*upper+distance*distance-lower*lower)/(2.0*distance),-upper*0.97,upper*0.97)
        var pole:=Vector3(float(row["side"]),-0.6,0.25)
        pole-=axis*pole.dot(axis)
        if pole.length_squared()<0.0001:
            return []
        var elbow_direction: Vector3=(axis*projection+pole.normalized()*sqrt(maxf(0.0,upper*upper-projection*projection))).normalized()
        var reference:=Quaternion.from_euler(Vector3(deg_to_rad(15.0),0,deg_to_rad(-8.0*float(row["side"]))))
        var rotation: Quaternion=Quaternion((reference*ELBOW).normalized(),elbow_direction)*reference
        var wrist: Vector3=Basis(rotation).inverse()*reach
        var segment: Vector3=ELBOW-wrist
        if segment.length()<0.12 or segment.length()>0.50:
            return []
        var bounds: AABB=row["bounds"]
        var basis:=Basis(Quaternion(Vector3.UP,segment.normalized()))*Basis.from_scale(Vector3(1.0,segment.length()/bounds.size.y,1.0))
        var forearm_transform:=Transform3D(basis,(ELBOW+wrist)*0.5-basis*bounds.get_center())
        edits.append({"row":row,"rotation":rotation,"target":target,"forearm":forearm_transform})
    return edits

static func _install(parts: Dictionary,edits: Array[Dictionary],gun_position: Vector3,gun_rotation: Vector3)->void:
    var gun: Node3D=parts["gun"] as Node3D
    gun.position=gun_position
    gun.rotation=gun_rotation
    for edit in edits:
        var row: Dictionary=edit["row"]
        var arm: Node3D=row["arm"] as Node3D
        var palm: MeshInstance3D=row["palm"] as MeshInstance3D
        var forearm: MeshInstance3D=row["forearm"] as MeshInstance3D
        arm.quaternion=edit["rotation"]
        if palm.get_parent()!=gun:
            palm.get_parent().remove_child(palm)
            gun.add_child(palm)
        palm.position=edit["target"]
        palm.rotation=Vector3.ZERO
        forearm.transform=edit["forearm"]

static func apply(model: Node3D)->bool:
    var parts: Dictionary=_parts(model)
    if parts.is_empty() or model.has_meta(FLAG):
        return false
    var rotation:=Vector3(deg_to_rad(-6.0),deg_to_rad(96.0),0)
    var edits: Array[Dictionary]=_solve(parts,COMPACT_GUN,rotation)
    if edits.size()!=2:
        return false
    _install(parts,edits,COMPACT_GUN,rotation)
    model.set_meta(FLAG,true)
    return true

# Snapshot only the nodes that the existing family/finish pose code edits.
# A malformed rig must not leave the actor in a half-applied base pose.
static func _pose_snapshot(model: Node3D)->Dictionary:
    var rows: Dictionary={}
    for name in ["Infanteria_3D","TorsoRig","CabezaRig","ArmamentoRig","PiernaRig_-1","PiernaRig_1","BrazoRig_-1","BrazoRig_1","V2_DestelloDisparo3D","V2_CasquilloFisico","V2_CicatrizCasco"]:
        var node: Node3D=model.find_child(name,true,false) as Node3D
        if node!=null:
            rows[node]=[node.transform,node.visible]
    var impacts: Node3D=model.find_child("DaniosFisicos",true,false) as Node3D
    if impacts!=null:
        for node in impacts.get_children():
            if node is Node3D:
                rows[node]=[node.transform,node.visible]
    return {"nodes":rows,"stage":Family.damage_stage(model)}

static func _rollback(model: Node3D,snapshot: Dictionary)->void:
    Family.set_damage(model,int(snapshot["stage"]))
    for node in snapshot["nodes"]:
        var row: Array=snapshot["nodes"][node]
        node.transform=row[0]
        node.visible=row[1]

static func _sync(parts: Dictionary)->bool:
    var gun: Node3D=parts["gun"] as Node3D
    var position: Vector3=gun.position-REST_GUN+COMPACT_GUN
    var rotation: Vector3=gun.rotation
    rotation.y=deg_to_rad(96.0)
    var edits: Array[Dictionary]=_solve(parts,position,rotation)
    if edits.size()!=2:
        return false
    _install(parts,edits,position,rotation)
    return true

# The ordinary UnitModels entrypoint delegates here for explicitly marked
# Guard V2 actors only. No dependency back to the model factory.
static func pose(model: Node3D,kind: String,progress: float,heading: Vector2i=Vector2i(0,-1))->bool:
    if not is_finite(progress) or progress<0.0 or progress>1.0 or kind not in ["idle","move","aim","attack","capture","work","repair","damage","damaged","hit_bullet","hit_explosive"]:
        return false
    var parts: Dictionary=_parts(model)
    if parts.is_empty() or not model.has_meta(FLAG):
        return false
    var soldier:Node3D=model.find_child("Infanteria_3D",true,false) as Node3D
    if not is_instance_valid(soldier):return false
    var before: Dictionary=_pose_snapshot(model)
    # A hit's roll is transient. The base family resets yaw and vertical
    # position but not roll, so an interrupted hit otherwise contaminates
    # a subsequent idle, move or attack. Only this explicit Guard rig
    # changes; other infantry roles keep their existing animation path.
    var was_destroyed:bool=Family.damage_stage(model)>=4
    var fallen_yaw:float=soldier.rotation_degrees.y
    soldier.rotation_degrees.z=0.0
    # At D4, a late movement/attack notification must not animate a corpse
    # or show a shot/casing. Keep the original requested action only while
    # living, including the damage action that first advances the stage.
    var visual_kind:String="idle" if was_destroyed else kind
    var visual_progress:float=0.0 if was_destroyed else progress
    if not Family.pose(model,visual_kind,visual_progress,heading):
        _rollback(model,before)
        return false
    if not was_destroyed and Family.damage_stage(model)>=4:
        # Re-enter the existing family fallen rest in this same frame.
        # It uses the newly reached damage stage and resets torso/legs.
        visual_kind="idle"
        visual_progress=0.0
        if not Family.pose(model,visual_kind,visual_progress,heading):
            _rollback(model,before)
            return false
    if was_destroyed:
        soldier.rotation_degrees.y=fallen_yaw
    if Finish.pose(model,visual_kind,visual_progress) and _sync(parts):
        return true
    _rollback(model,before)
    return false

static func restore(model: Node3D)->bool:
    var parts: Dictionary=_parts(model)
    if parts.is_empty() or not model.has_meta(FLAG):
        return false
    var before: Dictionary=_pose_snapshot(model)
    Family.restore(model)
    Finish.restore(model)
    if _sync(parts):
        return true
    _rollback(model,before)
    return false
