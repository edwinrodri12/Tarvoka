extends SceneTree

const Models=preload("res://scripts/ui/UnitModels3D.gd")
const Art=preload("res://scripts/ui/A08BomberV1.gd")
const Production=preload("res://scripts/ui/A08ProductionArt.gd")
var failures: int=0

func check(ok: bool,label: String) -> void:
    if not ok:
        failures+=1
        push_error("A08 Studio: "+label)

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    root.size=Vector2i(1280,720)
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/qa/a08-v1"))==OK,"evidence directory")
    var packed := load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    var studio := packed.instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    var roles := studio.get("role_picker") as OptionButton
    var factions := studio.get("faction_picker") as OptionButton
    var damage := studio.get("damage_picker") as OptionButton
    var index: int=Models.ROLES.find("bomber")
    check(index>=0 and index<roles.item_count,"shared picker")
    if index<0 or index>=roles.item_count:
        quit(1)
        return
    var expected_label:String="A08 · Bombardero táctico · V%s"%Production.RELEASE
    var count:int=0
    for i in range(roles.item_count):
        if roles.get_item_text(i).begins_with("A08 ·"):
            count+=1
    check(count==1 and roles.get_item_text(index)==expected_label,"unique visible A08 label in real catalog")
    check(not roles.is_item_disabled(index),"A08 enabled in catalog")
    check(roles.get_popup().item_count==roles.item_count and roles.get_popup().get_item_text(index)==expected_label,"actual popup contains A08")
    var m07_index:int=-1
    for i in range(roles.item_count):
        if roles.get_item_text(i).begins_with("M07 ·"):
            m07_index=i
    if m07_index>=0:
        check(m07_index!=index and roles.get_popup().get_item_text(m07_index).begins_with("M07 ·"),"M07 remains separate")
    roles.select(index)
    roles.item_selected.emit(index)
    await process_frame
    var model := studio.get("model_root") as Node3D
    check(Art.has_model(model) and factions.visible and damage.visible,"native model and controls")
    check(Production.valid(model) and model.has_meta(Production.FLAG),"official hero selected by default")
    check(studio.call("_studio_role_from_link_key","a08")=="bomber","deep link")
    var evidence: Dictionary=studio.call("_a08_entry_evidence")
    check(evidence.get("role")=="bomber" and evidence.get("revision")==Art.REVISION and bool(evidence.get("same_selector")) and int(evidence.get("factions",0))==8,"native evidence from actual selector")
    factions.select(6)
    factions.item_selected.emit(6)
    check(int(model.get_meta("a08_faction"))==6,"real faction selector")
    damage.select(3)
    damage.item_selected.emit(3)
    check(Art.stage(model)==3,"real damage selector")
    studio.call("_studio_run_animation","a08_lod6")
    model=studio.get("model_root") as Node3D
    check(int(model.get_meta("a08_lod"))==6 and Art.stage(model)==3 and int(model.get_meta("a08_faction"))==6,"LOD preserves stage and color")
    damage.select(0)
    damage.item_selected.emit(0)
    studio.call("_studio_run_animation","a08_attack")
    await create_timer(0.40).timeout
    var door := model.get_node("Airframe/Bay/Door_1") as Node3D
    check(door.rotation.z>0.3,"actual animated bay")
    studio.call("_studio_run_animation","stop")
    check(absf(door.rotation.z)<0.001 and studio.get("_a08_tween")==null,"stop restores")
    studio.call("_studio_run_animation","a08_lod13")
    model=studio.get("model_root") as Node3D
    check(int(model.get_meta("a08_lod"))==13,"high detail")
    var preview := studio.get("preview") as SubViewport
    var camera := studio.get("camera") as Camera3D
    studio.call("_studio_select_tab",1)
    for focus in ["front","rear","left","right","top","bottom","general"]:
        studio.call("_a08_look",focus)
        var bounds: Rect2=studio.call("_fighter_projected_bounds")
        var aspect: float=float(preview.size.x)/maxf(1.0,float(preview.size.y))
        var h: float=camera.size/aspect if camera.keep_aspect==Camera3D.KEEP_WIDTH else camera.size
        check(bounds.has_area() and bounds.get_center().length()<0.02 and bounds.size.x/(h*aspect)<=0.83 and bounds.size.y/h<=0.79,"actual adaptive framing "+focus)
    # Regression from real mobile WebGL: D4 -> LOD8 -> D0 previously
    # retained the wreck's smaller camera framing and clipped intact wings.
    # Check both real Studio layouts, all three LODs, and the selected angle.
    for viewport_size in [Vector2i(1280,720),Vector2i(844,390)]:
        root.size=viewport_size
        await process_frame
        await process_frame
        studio.call("_a08_look","general")
        for lod in [6,8,13]:
            studio.call("_studio_run_animation","a08_lod%d"%lod)
            studio.call("_studio_run_animation","damage_0")
            var original_transform:Transform3D=camera.global_transform
            var original_size:float=camera.size
            for stage in [1,2,3,4]:
                studio.call("_studio_run_animation","damage_%d"%stage)
                studio.call("_studio_run_animation","a08_lod%d"%lod)
                model=studio.get("model_root") as Node3D
                check(Art.stage(model)==stage and int(model.get_meta("a08_lod"))==lod,"rebuild preserves damage at LOD%d"%lod)
                studio.call("_studio_run_animation","damage_0")
                check(Art.stage(model)==0,"restored intact stage")
                check(camera.global_transform.is_equal_approx(original_transform) and is_equal_approx(camera.size,original_size),"D%d to D0 restores original camera LOD%d viewport %s"%[stage,lod,viewport_size])
                var restored_bounds:Rect2=studio.call("_fighter_projected_bounds")
                var restored_aspect:float=float(preview.size.x)/maxf(1.0,float(preview.size.y))
                var restored_height:float=camera.size/restored_aspect if camera.keep_aspect==Camera3D.KEEP_WIDTH else camera.size
                check(restored_bounds.has_area() and restored_bounds.get_center().length()<0.02 and restored_bounds.size.x/(restored_height*restored_aspect)<=0.83 and restored_bounds.size.y/restored_height<=0.79,"D0 remains framed after rebuild")
    root.size=Vector2i(1280,720)
    await process_frame
    await process_frame
    studio.call("_a08_look","general")
    studio.call("_a08_spin_start")
    check(studio.get("_a08_spin")!=null,"real turntable")
    studio.call("_rotate",10.0)
    check(studio.get("_a08_spin")==null,"manual rotation cancels spin")
    await process_frame
    await RenderingServer.frame_post_draw
    var img: Image=preview.get_texture().get_image()
    check(img!=null and not img.is_empty(),"actual shared viewport")
    if img!=null and not img.is_empty():
        check(img.save_png("res://build/qa/a08-v1/a08-shared-studio.png")==OK,"save shared image")
    studio.call("_studio_run_animation","a08_move")
    var other: int=Models.ROLES.find("fighter")
    roles.select(other)
    roles.item_selected.emit(other)
    await process_frame
    check(studio.get("_a08_tween")==null and not Art.has_model(studio.get("model_root")) and not bool(studio.get("_a08_camera_owned")),"switch cancels animation and releases camera")
    studio.queue_free()
    await process_frame
    if failures==0:
        print("PASS A08 shared Studio")
    quit(0 if failures==0 else 1)
