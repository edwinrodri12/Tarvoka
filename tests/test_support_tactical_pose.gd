extends SceneTree
const Preview=preload("res://scripts/ui/SupportTacticalPreview.gd")
const Pose=preload("res://scripts/ui/SupportTacticalPose.gd")
const Arsenal=preload("res://scripts/core/ModernArsenal.gd")
const OUT="res://build/qa/support-tactical-pose"
var failures: int=0
var rows: Array[Dictionary]=[]

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool,label: String) -> void:
    if not ok:
        failures+=1
        push_error("Support tactical pose: "+label)

func snapshot(node: Node,root_node: Node,result: Dictionary) -> void:
    if node is Node3D:
        var spatial:=node as Node3D
        result[str(root_node.get_path_to(node))]=[spatial.transform,spatial.visible]
    for child: Node in node.get_children():
        snapshot(child,root_node,result)

func rig(model: Node3D) -> Dictionary:
    var result: Dictionary={}
    snapshot(model,model,result)
    return result

func verify_identity(model: Node3D,role: String,hp: int,position: Vector3,scale: Vector3) -> void:
    check(Pose.visual_stage(model)==Preview.damage_stage(role,hp),"confirmed actual stage "+role+" HP "+str(hp))
    check(model.get_meta("support_preview_hp")==hp,"confirmed HP receipt")
    check(model.get_meta("support_preview_damage")==Preview.damage_stage(role,hp),"confirmed damage receipt")
    check(model.position==position and model.scale.is_equal_approx(scale),"pose preserves board position and scale")

func verify_denials(model: Node3D,max_hp: int) -> void:
    var before: Dictionary=rig(model)
    var hp: int=int(model.get_meta("support_preview_hp"))
    var stage: int=Pose.visual_stage(model)
    check(not Pose.set_confirmed_hp(model,0) and not Pose.set_confirmed_hp(model,max_hp+1),"nonliving or invalid HP rejected")
    check(not Pose.pose(model,"invalid",0.5,Vector2i(0,-1)),"unknown pose rejected")
    check(not Pose.pose(model,"move",NAN,Vector2i(0,-1)) and not Pose.pose(model,"move",1.1,Vector2i(0,-1)),"invalid progress rejected")
    check(not Pose.pose(model,"move",0.5,Vector2i.ZERO),"invalid heading rejected")
    check(rig(model)==before and model.get_meta("support_preview_hp")==hp and Pose.visual_stage(model)==stage,"denials leave rig unchanged")

func inspect(role: String,faction: int) -> void:
    var max_hp: int=int(Arsenal.profile(role)["hp"])
    var model: Node3D=Preview.build(role,faction,max_hp,2.4)
    check(model!=null,"real tactical rig")
    if model==null:
        return
    root.add_child(model)
    model.position=Vector3(3.6,0.1,2.4)
    var position: Vector3=model.position
    var scale: Vector3=model.scale
    var actions: Array=Pose.ACTIONS[role]
    var poses: int=0
    var restores: int=0
    var transitions: int=0
    # Walk downward through every living HP, then repair in reverse. No
    # model rebuild: this tests the same damaged rig and stable transform.
    var sequence: Array[int]=[]
    for hp: int in range(max_hp,0,-1):
        sequence.append(hp)
    for hp: int in range(2,max_hp+1):
        sequence.append(hp)
    for hp: int in sequence:
        check(Pose.set_confirmed_hp(model,hp),"confirmed HP update")
        transitions+=1
        check(Pose.restore(model),"restore after HP update")
        restores+=1
        verify_identity(model,role,hp,position,scale)
        for direction: Vector2i in [Vector2i(0,-1),Vector2i(1,0),Vector2i(0,1),Vector2i(-1,0)]:
            for kind: String in actions:
                for phase: float in [0.0,0.43,1.0]:
                    check(Pose.pose(model,kind,phase,direction),"authored pose "+role+" "+kind)
                    poses+=1
                    verify_identity(model,role,hp,position,scale)
        check(Pose.restore(model),"continuous restore")
        restores+=1
        verify_identity(model,role,hp,position,scale)
        verify_denials(model,max_hp)
    rows.append({"role":role,"faction":faction,"max_hp":max_hp,"hp_updates":transitions,"poses":poses,"restores":restores,"final_hp":model.get_meta("support_preview_hp"),"final_stage":Pose.visual_stage(model)})
    model.free()

func _run() -> void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))==OK,"output")
    var other:=Node3D.new()
    check(not Pose.pose(other,"move",0.5,Vector2i(0,-1)) and not Pose.restore(other) and not Pose.set_confirmed_hp(other,1),"unrelated model rejected")
    other.free()
    for role: String in ["ew","logistics"]:
        for faction: int in range(8):
            inspect(role,faction)
            await process_frame
    check(rows.size()==16,"all living rigs")
    var file:=FileAccess.open(OUT.path_join("pose.json"),FileAccess.WRITE)
    if file==null:
        quit(1)
        return
    file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"failures":failures,"records":rows,"preview_only":true,"production_enabled":false,"limits":["Visual adapter only; no confirmed gameplay order controller connected.","Living HP updates use caller-supplied values, no death/wreck handling.","No mobile performance or visual raster equivalence certification."]},"  ")+"\n")
    file.close()
    if failures>0:
        quit(1)
        return
    print("PASS SUPPORT TACTICAL POSE: confirmed living HP and all authored actions on 16 rigs")
    quit(0)
