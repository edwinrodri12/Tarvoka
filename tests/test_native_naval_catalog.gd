extends SceneTree
const Models=preload("res://scripts/ui/UnitModels3D.gd")
var failures:int=0
func _initialize()->void:
    call_deferred("_run")
func _check(ok:bool,message:String)->void:
    if not ok:
        failures+=1
        push_error("FAIL "+message)
func _run()->void:
    root.content_scale_size=Vector2i(1280,720)
    root.size=Vector2i(1280,720)
    var host:Control=load("res://scenes/UnitArtStudioWeb.tscn").instantiate()
    root.add_child(host)
    await process_frame
    var picker:OptionButton=host.get("role_picker")
    var viewport:SubViewport=host.get("preview")
    var panels:Dictionary=host.get("_native_naval_panels")
    _check(picker.item_count==Models.ROLES.size()+4,"four new entries, original indices preserved")
    _check(panels.size()==4,"four native control panels")
    DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/qa/native-naval"))
    for role in ["m03_corvette","m04_frigate","m07_landing","m08_usv"]:
        var index:int=-1
        for i in range(Models.ROLES.size(),picker.item_count):
            if picker.get_item_metadata(i)==role:index=i
        _check(index>=0 and panels.has(role),role+" registered")
        if index<0 or not panels.has(role):continue
        picker.select(index)
        picker.item_selected.emit(index)
        await process_frame
        var panel:Control=panels[role]
        _check(host.get("_role")==role and picker.selected==index,role+" selector")
        if host.get("_role")!=role:continue
        _check(panel.is_visible_in_tree(),role+" action panel visible")
        var fp:OptionButton=panel.get("faction_picker")
        var lp:OptionButton=panel.get("lod_picker")
        var dp:OptionButton=panel.get("damage_picker")
        _check(fp.item_count==9 and lp.item_count==3 and dp.item_count==5,role+" factions LOD damage")
        var prefix:String=role.substr(0,3)
        var current:Node3D=host.get("model_root")
        _check(bool(host.call("_native_naval_revision_ok",role,current,13)),role+" hero revision")
        panel.call("select_damage",3)
        lp.select(1)
        lp.item_selected.emit(1)
        for faction in range(9):
            fp.select(faction)
            fp.item_selected.emit(faction)
            current=host.get("model_root")
            _check(current.get_parent()==viewport and current.get_meta("native_naval_faction",-9)==faction-1,role+" faction "+str(faction))
            _check(int(current.get_meta(prefix+"_damage",-1))==3,role+" damage preserved")
            _check(bool(host.call("_native_naval_revision_ok",role,current,8)),role+" tactical revision")
        for lod_index in [0,2]:
            lp.select(lod_index)
            lp.item_selected.emit(lod_index)
            current=host.get("model_root")
            _check(bool(host.call("_native_naval_revision_ok",role,current,[6,8,13][lod_index])),role+" LOD "+str(lod_index))
        panel.call("select_damage",0)
        for action in ["move", "sink"]:
            panel.call("play_action", action)
            for frame in range(4):
                await process_frame
            _check(panel.get("_action") == action and float(panel.get("_phase")) > 0.0, role+" advances "+action)
            if action == "move":
                host.call("_studio_select_tab", 1)
                _check(not panel.visible and panel.get("_action") == action, role+" camera preserves playback")
                host.call("_rotate", 24.0)
                host.call("_studio_select_tab", 0)
            panel.call("stop")
            panel.call("select_damage",0)
        for size in [Vector2i(1280,720),Vector2i(720,1280)]:
            root.content_scale_size=size
            root.size=size
            for frame in range(6):
                await process_frame
            await RenderingServer.frame_post_draw
            var cam:Camera3D=host.get("camera")
            var water:MeshInstance3D=host.get("_native_naval_water")
            var dimensions:Vector2=Vector2(viewport.size)
            var frame: Node = host.get("model_holder").get_parent()
            _check((frame is VBoxContainer) == (size.x < size.y), role+" responsive orientation")
            _check(viewport.size.x > 0 and viewport.size.x <= size.x and viewport.size.y <= size.y,role+" framebuffer fits window")
            var intersections:int=0
            for corner in [Vector2.ZERO,Vector2(dimensions.x,0),dimensions,Vector2(0,dimensions.y)]:
                var origin:Vector3=cam.project_ray_origin(corner)
                var direction:Vector3=cam.project_ray_normal(corner)
                if absf(direction.y)<0.00001:continue
                var distance:float=(water.global_position.y-origin.y)/direction.y
                if distance<0.0:continue
                var hit:Vector3=water.to_local(origin+direction*distance)
                _check(absf(hit.x)<10.0 and absf(hit.z)<10.0 and distance < cam.far,role+" water covers actual ray")
                intersections+=1
            _check(intersections==4,role+" all viewport corners see water")
            print("NATIVE NAVAL FRAME ",role," requested=",size," window=",root.size," framebuffer=",viewport.size)
            var image:Image=viewport.get_texture().get_image()
            _check(not image.is_empty(),role+" framebuffer")
            _check(image.save_png("res://build/qa/native-naval/%s-%d.png"%[role,size.x])==OK,role+" PNG")
        picker.select(Models.ROLES.find("apc"))
        picker.item_selected.emit(picker.selected)
        await process_frame
        _check(host.get("_role")=="apc" and not panel.visible,role+" clean return to Bastion")
        _check(not host.get("_native_naval_water").visible,role+" water cleared")
    host.free()
    await process_frame
    if failures==0:print("PASS native naval catalog: four roles, nine palettes, three LODs, move and sink playback, eight PNGs")
    quit(int(failures>0))
