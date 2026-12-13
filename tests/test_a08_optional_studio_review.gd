extends SceneTree
const Models=preload("res://scripts/ui/UnitModels3D.gd")
const Art=preload("res://scripts/ui/A08BomberV1.gd")
const Finish=preload("res://scripts/ui/A08InspectionFinishV110.gd")
var failures:int=0
func _initialize() -> void:
    call_deferred("_run")
func check(ok:bool,label:String) -> void:
    if not ok:
        failures+=1
        push_error("A08 review Studio: "+label)
func select_role(studio:Control,role:String) -> void:
    var roles:=studio.get("role_picker") as OptionButton
    var index:int=Models.ROLES.find(role)
    roles.select(index)
    roles.item_selected.emit(index)
    # Archived comparisons deliberately select the historical base. The production
    # default is checked separately using the unmodified catalog selector.
    if role=="bomber" and studio.has_method("_a08_set_production"):
        check(studio.call("_a08_set_review_mode","standard"),"explicit historical base")
func report(studio:Control,active:bool,requested:bool,lod:int,stage:int) -> Dictionary:
    var r:Dictionary=studio.call("_a08_entry_evidence")
    check(r.get("role")=="bomber" and r.get("revision")==Art.REVISION and r.get("same_selector")==true,"same native catalog")
    check(r.get("lod")==lod and r.get("stage")==stage and r.get("transparent")==0,"exact requested state/opacity")
    check(r.has("review")==requested,"default receipt unchanged")
    if requested:
        check(r.get("review")=="structural" and r.get("review_active")==active and r.get("review_extra_triangles")==(476 if active else 0),"explicit candidate receipt")
    check(float(r.get("width_ratio",2.0))<=0.83 and float(r.get("height_ratio",2.0))<=0.79,"adaptive bounds")
    return r
func capture(studio:Control,path:String) -> void:
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var preview:=studio.get("preview") as SubViewport
    var image:Image=preview.get_texture().get_image()
    check(image!=null and not image.is_empty(),"native framebuffer")
    if image!=null and not image.is_empty(): check(image.save_png(path)==OK,"saved image")
func _run() -> void:
    root.size=Vector2i(1280,720)
    var folder:String=ProjectSettings.globalize_path("res://build/qa/a08-review-studio")
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"capture directory")
    var packed:=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    var studio:=packed.instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    check(studio.call("_a08_review_key","revision-estructural")==true and studio.call("_a08_review_key","")==false and studio.call("_a08_review_key","v1103")==false,"explicit exact URL opt-in")
    check(studio.call("_a08_set_review",true)==false,"non-A08 cannot enable")
    select_role(studio,"bomber")
    await process_frame
    studio.call("_a08_look","general")
    var base:Dictionary=report(studio,false,false,13,0)
    check(base.get("triangles")==3656 and base.get("visible_meshes")==83,"published default exact")
    await capture(studio,folder+"/default_desktop.png")
    check(studio.call("_a08_set_review",true)==true,"enable optional review")
    var active:Dictionary=report(studio,true,true,13,0)
    check(active.get("triangles")==4132 and active.get("visible_meshes")==100,"exact structural detail")
    var status:=studio.get("status_label") as Label
    check(status.text.contains("NO FINAL"),"clear experimental label")
    await capture(studio,folder+"/review_desktop.png")
    var factions:=studio.get("faction_picker") as OptionButton
    for faction in range(8):
        factions.select(faction)
        factions.item_selected.emit(faction)
        var model:=studio.get("model_root") as Node3D
        check(model.has_meta(Finish.STRUCTURE_FLAG) and model.get_meta("a08_faction")==faction,"faction keeps candidate")
    factions.select(0)
    factions.item_selected.emit(0)
    for viewport_size in [Vector2i(1280,720),Vector2i(844,390)]:
        root.size=viewport_size
        await process_frame
        await process_frame
        studio.call("_a08_look","general")
        for lod in [6,8,13]:
            studio.call("_studio_run_animation","a08_lod%d"%lod)
            studio.call("_studio_run_animation","damage_0")
            var camera:=studio.get("camera") as Camera3D
            var old_transform:Transform3D=camera.global_transform
            var old_size:float=camera.size
            var before:Dictionary=report(studio,lod==13,true,lod,0)
            for stage in [1,2,3,4]:
                studio.call("_studio_run_animation","damage_%d"%stage)
                studio.call("_studio_run_animation","a08_lod%d"%lod)
                report(studio,lod==13,true,lod,stage)
                studio.call("_studio_run_animation","damage_0")
                var after:Dictionary=report(studio,lod==13,true,lod,0)
                check(before.get("triangles")==after.get("triangles") and before.get("visible_meshes")==after.get("visible_meshes"),"restored geometry")
                check(camera.global_transform.is_equal_approx(old_transform) and is_equal_approx(camera.size,old_size),"restored framing")
    studio.call("_studio_run_animation","a08_lod13")
    await capture(studio,folder+"/review_mobile.png")
    check(studio.call("_a08_set_review",false)==true,"restore default explicitly")
    report(studio,false,false,13,0)
    await capture(studio,folder+"/default_mobile.png")
    check(studio.call("_a08_set_review",true)==true,"enable before role change")
    select_role(studio,"fighter")
    await process_frame
    check(studio.get("_a08_review_requested")==false and not Art.has_model(studio.get("model_root")),"leaving bomber resets candidate")
    select_role(studio,"bomber")
    await process_frame
    report(studio,false,false,13,0)
    studio.queue_free()
    await process_frame
    if failures==0: print("PASS A08 OPTIONAL STUDIO: same selector, 8 factions, 24 restorations, 4 native frames, default preserved")
    quit(0 if failures==0 else 1)
