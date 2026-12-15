extends SceneTree
const Models=preload("res://scripts/ui/UnitModels3D.gd")
# The shared scene owns the real selector and the action panel. A role may
# have no rig, but it must never inherit a previous model or its buttons.
var failures:int=0
func _initialize()->void:
    call_deferred("_run")
func _check(condition:bool, reason:String)->void:
    if not condition:
        failures+=1
        push_error(reason)
func _run()->void:
    root.size=Vector2i(1280,720)
    var host:Control=load("res://scenes/UnitArtStudioWeb.tscn").instantiate()
    root.add_child(host)
    await process_frame
    var picker:OptionButton=host.get("role_picker")
    var preview:SubViewport=host.get("preview")
    var old_id:int=0
    var g13_actions:Array=[]
    var g13_meshes:int=-1
    for index in range(Models.ROLES.size()):
        var role:String=Models.ROLES[index]
        picker.select(index)
        picker.item_selected.emit(index)
        await process_frame
        var current:Node3D=host.get("model_root")
        _check(current!=null and current.get_parent()==preview and current.get_instance_id()!=old_id,role+" switched model")
        if current==null:
            continue
        old_id=current.get_instance_id()
        _check(host.get("_role")==role and picker.selected==index,role+" matched selector")
        var visible:int=0
        for item in current.find_children("*","MeshInstance3D",true,false):
            if item.is_visible_in_tree() and item.mesh!=null:
                visible+=1
                _check(item.global_transform.is_finite() and item.get_aabb().is_finite(),role+" finite geometry")
        var actions:Array=host.call("_studio_animation_specs",role)
        var buttons:int=0
        var unique:Dictionary={}
        for spec in actions:
            if spec.has("action"):
                _check(not unique.has(spec.action),role+" unique "+spec.action)
                unique[spec.action]=true
        for button in host.get("studio_animation_inventory").find_children("*","Button",true,false):
            if button.is_visible_in_tree():
                buttons+=1
        print("MODEL ",role," ",picker.get_item_text(index)," meshes=",visible," buttons=",buttons," actions=",unique.size())
        _check(visible>0,role+" visible geometry")
        _check(buttons==unique.size(),role+" available actions")
        if role=="attack_heli":
            _check(picker.get_item_text(index).begins_with("A05 ·"),"official A05 code survives actual role selection")
            _check("Helicóptero A05" in str(host.get("detail_label").text),"official A05 details after actual rebuild")
        if role in ["aa_mobile","mobile_aa"]:
            _check(current.get_meta("tarvoka_g13_v69_open_muzzle_brake_and_mount_seats",false)==true,role+" V69 finish identity")
            _check(unique.size()>0,role+" dedicated controls")
            if role=="aa_mobile":
                g13_actions=unique.keys()
                g13_meshes=visible
            else:
                _check(unique.keys()==g13_actions,role+" identical action inventory")
                _check(visible==g13_meshes,role+" same detailed geometry")
                host.call("_studio_run_animation","g13_scan")
                await process_frame
                _check(host.get("_role")==role,role+" animation preserves selection")
                _check(is_instance_valid(host.get("_g13_v4_tween")),role+" native radar tween")
                host.call("_studio_run_animation","stop")
    host.free()
    await process_frame
    if failures == 0:
        print("PASS Studio inventory: %d roles, mesh bounds and unique action controls" % Models.ROLES.size())
    quit(int(failures>0))
