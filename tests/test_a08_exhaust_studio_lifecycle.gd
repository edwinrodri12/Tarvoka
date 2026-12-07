extends "res://tests/test_a08_exhaust_studio.gd"
# Exercise actual shared Studio replacement paths without modifying its adapter.
var replaced:int=0
var repaints:int=0

func active_root(studio:Control) -> Node3D:
    return studio.get("model_root") as Node3D

func check_only_active(studio:Control) -> void:
    var preview:=studio.get("preview") as SubViewport
    var current:=active_root(studio)
    var count:int=0
    for child in preview.get_children():
        if child is Node3D and Art.has_model(child):
            count+=1
            check(child==current,"no stale A08 root in viewport")
    check(count==1 and is_instance_valid(current) and current.get_parent()==preview,"one attached native A08")

func replace_and_check(studio:Control,mode:String,lod:int,stage:int,by_mode:bool) -> void:
    var old:=active_root(studio)
    var parts:=old.find_children("*","MeshInstance3D",true,false)
    check(not parts.is_empty(),"old model has mesh children")
    var root_ref:WeakRef=weakref(old)
    var mesh_ref:WeakRef=weakref(parts[0]) if not parts.is_empty() else null
    var faction:int=int(old.get_meta("a08_faction",-1))
    if by_mode:
        check(studio.call("_a08_set_review_mode",mode)==true,"explicit mode selection")
    else:
        studio.call("_studio_run_animation","a08_lod%d"%lod)
    var current:=active_root(studio)
    check(current!=old and old.get_parent()==null and old.is_queued_for_deletion(),"old model detached and queued")
    check(studio.get("_a08_tween")==null and studio.get("_a08_spin")==null,"rebuild cancels both tweens")
    check(int(current.get_meta("a08_faction",-2))==faction,"replacement preserves faction")
    mode_receipt(studio,mode,lod,stage)
    check_only_active(studio)
    await process_frame
    await process_frame
    check(root_ref.get_ref()==null,"retired root released")
    if mesh_ref!=null:
        check(mesh_ref.get_ref()==null,"retired mesh node released")
    check_only_active(studio)
    replaced+=1

func _run() -> void:
    root.size=Vector2i(1280,720)
    var packed:=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    var studio:=packed.instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    select_role(studio,"bomber")
    await process_frame
    studio.call("_a08_look","general")
    var picker:=studio.get("faction_picker") as OptionButton
    for layout in [Vector2i(1280,720),Vector2i(844,390)]:
        root.size=layout
        await process_frame
        await process_frame
        for faction in range(8):
            var same:=active_root(studio)
            picker.select(faction)
            picker.item_selected.emit(faction)
            check(active_root(studio)==same and int(same.get_meta("a08_faction",-1))==faction,"repaint does not rebuild")
            repaints+=1
            var stage:int=faction%4
            studio.call("_set_damage",stage)
            studio.call("_a08_play","attack")
            studio.call("_a08_spin_start")
            check(studio.get("_a08_tween")!=null and studio.get("_a08_spin")!=null,"animation and turntable started")
            await replace_and_check(studio,"structural",13,stage,true)
            await replace_and_check(studio,"cockpit",13,stage,true)
            await replace_and_check(studio,"exhaust",13,stage,true)
            studio.call("_a08_play","move")
            studio.call("_a08_spin_start")
            await replace_and_check(studio,"exhaust",6,stage,false)
            await replace_and_check(studio,"exhaust",8,stage,false)
            await replace_and_check(studio,"exhaust",13,stage,false)
            studio.call("_set_damage",4)
            studio.call("_a08_play","destroy")
            studio.call("_a08_spin_start")
            await replace_and_check(studio,"standard",13,4,true)
            studio.call("_set_damage",0)
            mode_receipt(studio,"standard",13,0)
    check(replaced==112 and repaints==16,"complete replacement and repaint inventory")
    check(studio.call("_a08_set_review_mode","exhaust")==true,"enable before leaving")
    studio.call("_a08_look","bottom")
    var fill:=studio.get("_a08_fill") as DirectionalLight3D
    check(is_instance_valid(fill) and fill.visible,"ventral light active")
    studio.call("_a08_play","attack")
    studio.call("_a08_spin_start")
    var prior:WeakRef=weakref(active_root(studio))
    select_role(studio,"fighter")
    await process_frame
    await process_frame
    check(prior.get_ref()==null,"bomber root released after leaving")
    check(not studio.get("_a08_review_requested") and not studio.get("_a08_cockpit_requested") and not studio.get("_a08_exhaust_requested"),"optional modes cleared")
    check(studio.get("_a08_tween")==null and studio.get("_a08_spin")==null,"no lingering bomber tweens")
    check(not is_instance_valid(fill) or not fill.visible,"ventral light no longer visible")
    select_role(studio,"bomber")
    await process_frame
    mode_receipt(studio,"standard",13,0)
    check_only_active(studio)
    var last_root:WeakRef=weakref(active_root(studio))
    var last_studio:WeakRef=weakref(studio)
    studio.queue_free()
    await process_frame
    await process_frame
    check(last_root.get_ref()==null and last_studio.get_ref()==null,"Studio and final root released")
    if failures==0:
        print("PASS A08 EXHAUST LIFECYCLE: %d replacements, %d repaints, two layouts, released roots and children"%[replaced,repaints])
    quit(0 if failures==0 else 1)
