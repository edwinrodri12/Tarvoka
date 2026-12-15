extends SceneTree
const Models=preload("res://scripts/ui/UnitModels3D.gd")
const Integral=preload("res://scripts/ui/InfantryGuardIntegralReview.gd")
var failures:int=0
func _initialize()->void:
    call_deferred("_run")
func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        push_error("FAIL unified visual: "+label)
func select_role(host:Control,role:String)->bool:
    var picker:OptionButton=host.get("role_picker")
    var index:int=Models.ROLES.find(role)
    if index<0:
        for i in range(picker.item_count):
            if picker.get_item_metadata(i)==role:
                index=i
                break
    if index<0:return false
    picker.select(index)
    picker.item_selected.emit(index)
    return host.get("_role")==role
func _run()->void:
    root.size=Vector2i(1280,720)
    var host:Control=load("res://scenes/UnitArtStudioWeb.tscn").instantiate()
    root.add_child(host)
    await process_frame
    host.call("_studio_jump_category",0)
    host.call("_studio_select_tab",0)
    var view:SubViewport=host.get("preview")
    var camera:Camera3D=host.get("camera")
    var retired:Array[WeakRef]=[]
    var roles:Array[String]=["line","m03_corvette","destroyer","m04_frigate","patrol","m07_landing","m08_usv","apc"]
    for cycle in range(2):
        for role in roles:
            var previous:Node3D=host.get("model_root")
            check(select_role(host,role),"selector "+role)
            if is_instance_valid(previous):retired.append(weakref(previous))
            await process_frame
            var actor:Node3D=host.get("model_root")
            check(is_instance_valid(actor) and actor.get_parent()==view and host.get("preview")==view and host.get("camera")==camera,"one original viewport and camera "+role)
            if not is_instance_valid(actor):continue
            var panels:Dictionary=host.get("_native_naval_panels")
            var visible:int=0
            for key in panels:
                if panels[key].is_visible_in_tree():visible+=1
            check(visible==int(panels.has(role)),"only matching naval controls "+role)
            check(not host.get("_guard_integral_view_owned"),"previous guard camera released "+role)
            check(host.get("_native_naval_camera_owned")==panels.has(role),"native naval camera ownership "+role)
            check(host.get("_native_naval_water").visible==(panels.has(role) or role in ["patrol","destroyer"]),"water ownership "+role)
            if role=="line":
                host.call("_studio_select_tab",1)
                check(host.call("_guard_grip_compare",true,true,true,true,true,true),"guard physical base")
                var b:Button=host.get("_guard_integral_recovery_button")
                b.pressed.emit()
                actor=host.get("model_root")
                check(actor.has_meta(Integral.FLAG),"integral active")
                host.call("_infantry_review_focus",true)
                check(host.get("_guard_integral_view_owned") and host.get("model_root")==actor,"head camera same actor")
                host.call("_studio_select_tab",0)
            elif panels.has(role):
                panels[role].call("select_damage",3)
                panels[role].call("play_action","sink")
            elif role in ["patrol","destroyer"]:
                host.call("_studio_run_animation","native_ship_sink")
                check(host.call("_legacy_naval_stage")==4,"sink selected "+role)
            elif role=="apc":
                check(not host.get("_native_naval_camera_owned") and not host.get("_guard_integral_view_owned") and host.get("_legacy_naval_tween")==null,"Bastion receives no foreign owners")
    await process_frame
    await process_frame
    var retained:int=0
    for w in retired:
        if w.get_ref()!=null:retained+=1
    check(retained==0,"all prior actors retired")
    host.free()
    await process_frame
    if failures==0:print("PASS unified visual: 16 selections, same camera/viewport, independent animation and ownership")
    quit(int(failures>0))
