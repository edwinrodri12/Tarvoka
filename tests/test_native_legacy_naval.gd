extends SceneTree
const Models=preload("res://scripts/ui/UnitModels3D.gd")
var failures:int=0
func _initialize()->void:
    call_deferred("_run")
func check(ok:bool,message:String)->void:
    if not ok:
        failures+=1
        push_error("FAIL "+message)
func _run()->void:
    root.size=Vector2i(1280,720)
    var host:Control=load("res://scenes/UnitArtStudioWeb.tscn").instantiate()
    root.add_child(host)
    await process_frame
    var picker:OptionButton=host.get("role_picker")
    var viewport:SubViewport=host.get("preview")
    var fp:OptionButton=host.get("faction_picker")
    var dp:OptionButton=host.get("damage_picker")
    for role in ["patrol","destroyer"]:
        var i:int=Models.ROLES.find(role)
        picker.select(i)
        picker.item_selected.emit(i)
        await process_frame
        check(host.get("_role")==role and fp.visible and dp.visible,role+" selector")
        check(picker.get_item_text(i).begins_with("M01" if role=="patrol" else "M05"),role+" canonical code")
        var actor:Node3D=host.get("model_root")
        check(actor!=null and actor.get_parent()==viewport,role+" same viewport")
        check(host.get("_native_naval_water").visible,role+" water")
        var buttons:Array=host.get("studio_animation_inventory").find_children("*","Button",true,false)
        check(buttons.size()==14,role+" complete actions")
        for stage in [0,1,2,3,4]:
            dp.select(stage)
            dp.item_selected.emit(stage)
            check(host.call("_legacy_naval_stage")==stage,role+" D"+str(stage))
        var phase:float=host.get("_legacy_naval_phase")
        host.call("_studio_run_animation","native_ship_lod8")
        check(host.get("_legacy_naval_lod")==8 and host.call("_legacy_naval_stage")==4 and host.get("_legacy_naval_phase")==phase,role+" preserves sunk state on LOD")
        for faction in range(8):
            fp.select(faction)
            fp.item_selected.emit(faction)
            check(host.get("_faction")==faction and host.call("_legacy_naval_stage")==4 and host.get("_legacy_naval_phase")==phase,role+" faction and damage")
        host.call("_studio_run_animation","native_ship_d0")
        host.call("_studio_run_animation","native_ship_move")
        await process_frame
        check(is_instance_valid(host.get("_legacy_naval_tween")),role+" live move")
        host.call("_studio_run_animation","native_ship_stop")
        check(host.get("_legacy_naval_tween")==null,role+" stopped")
        host.call("_studio_run_animation","native_ship_attack")
        check(is_instance_valid(host.get("_legacy_naval_tween")),role+" live attack")
        host.call("_studio_run_animation","native_ship_sink")
        await process_frame
        check(host.call("_legacy_naval_stage")==4,role+" sink")
        host.call("_studio_run_animation","native_ship_stop")
        check(host.get("_legacy_naval_tween")==null and host.call("_legacy_naval_stage")==4,role+" stop preserves sink")
        picker.select(Models.ROLES.find("apc"))
        picker.item_selected.emit(picker.selected)
        await process_frame
        check(host.get("_legacy_naval_tween")==null and not host.get("_native_naval_water").visible,role+" release when leaving")
    host.free()
    await process_frame
    if failures==0:print("PASS native M01 M05: controls, faction, LOD, damage, sink and lifecycle")
    quit(int(failures>0))
