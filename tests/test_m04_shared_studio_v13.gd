extends SceneTree
# Runs only against the actual composed original Studio scene.
var failures:int=0
func _initialize()->void:
    call_deferred("run")
func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        printerr("FAIL M04 shared host: "+label)

func index_for(picker:OptionButton,key:String)->int:
    for i in range(picker.item_count):
        if str(picker.get_item_metadata(i))==key:
            return i
    return -1

func select_role(picker:OptionButton,index:int)->void:
    picker.select(index)
    picker.item_selected.emit(index)

func evidence(info:Dictionary,stage:int,lod:int=13)->void:
    check(info.get("role")=="m04_frigate" and info.get("revision")==("1.3" if lod==13 else "1.2") and info.get("lod")==lod and info.get("stage")==stage,"actual revision and state")
    for key in ["same_selector","same_viewport","controls_in_quick_panel","controls_visible","generic_animation_hidden","generic_faction_hidden","water_visible"]:
        check(info.get(key)==true,"shared host "+key)
    check(info.get("factions")==9 and info.get("lod_states")==3 and info.get("damage_states")==5,"selector inventory")
    check(info.get("visible_actions",0)>=11 and info.get("min_touch_height",0)>=44,"native touch targets")
    check(info.get("unexpected_alpha")==0 and info.get("visible_sprites")== (4 if stage>=3 and lod==13 else 0),"only intentional alpha")
    check(info.get("visible_smoke")== (stage>=3) and info.get("visible_fire")== (stage>=3),"actual damage")
    if lod==13:
        check(info.get("normal_mapped_meshes",0)>=75,"inspection materials")
    var bounds:Dictionary=info.get("envelope",{})
    check(float(bounds.get("left",-1))>=0 and float(bounds.get("top",-1))>=0 and float(bounds.get("right",2))<=1 and float(bounds.get("bottom",2))<=1,"complete animation envelope")
    check(float(bounds.get("min_depth",0))>float(bounds.get("near",1)) and float(bounds.get("max_depth",INF))<float(bounds.get("far",0)),"depth")

func run()->void:
    root.size=Vector2i(1280,720)
    var packed:=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    if packed==null:
        quit(1)
        return
    var studio:=packed.instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    var selector:=studio.get("role_picker") as OptionButton
    var preview:=studio.get("preview") as SubViewport
    var camera:=studio.get("camera") as Camera3D
    var panel:=studio.get("m04_controls") as Control
    check(selector!=null and preview!=null and camera!=null and panel!=null,"actual host UI and viewport")
    if failures>0:
        studio.free()
        quit(1)
        return
    var m04:int=index_for(selector,"m04_frigate")
    var m08:int=index_for(selector,"m08_usv")
    var m07:int=index_for(selector,"m07_landing")
    var m03:int=index_for(selector,"m03_corvette")
    var bastion:int=-1
    for i in range(selector.item_count):
        if selector.get_item_text(i).begins_with("Bastión P06"):
            bastion=i
    check(m04>=0 and m08>=0 and m07>=0 and m03>=0 and bastion>=0 and m04>m08,"all original roles and additive M04")
    if failures>0:
        studio.free()
        quit(1)
        return
    select_role(selector,m04)
    await process_frame
    await process_frame
    evidence(studio.call("_m04_entry_evidence"),0)
    var first:=studio.get("model_root") as Node3D
    var first_id:int=first.get_instance_id()
    panel.call("select_damage",3)
    panel.call("play_action","move")
    panel.call("advance_preview",.25)
    var faction:=panel.get("faction_picker") as OptionButton
    faction.select(8)
    faction.item_selected.emit(8)
    await process_frame
    await process_frame
    var actor:=studio.get("model_root") as Node3D
    check(actor.get_instance_id()!=first_id and actor.get_meta("m04_studio_faction")==7 and actor.get_meta("m04_damage")==3,"faction rebuild retains damage")
    check(actor.get_node("Wake").visible,"faction rebuild retains navigation")
    var lod:=panel.get("lod_picker") as OptionButton
    for i in [0,1,2]:
        lod.select(i)
        lod.item_selected.emit(i)
        await process_frame
        await process_frame
        actor=studio.get("model_root")
        check(int(actor.get_meta("m04_lod"))==[6,8,13][i] and actor.get_meta("m04_damage")==3,"LOD state preserved")
        check(str(actor.get_meta("m04_art_revision"))==("1.3" if i==2 else "1.2"),"exact LOD identity")
        check(studio.get("preview")==preview and studio.get("camera")==camera,"same camera and viewport")
    var committed_id:int=actor.get_instance_id()
    studio.call("_m04_rebuild",-2,13)
    check((studio.get("model_root") as Node3D).get_instance_id()==committed_id,"invalid rebuild keeps current actor")
    panel.call("select_damage",0)
    check(not actor.get_node("Buque/Damage/Smoke").visible and not actor.get_node("Wake").visible,"repair clears effects")
    var folder:String="res://build/qa/m04-shared"
    DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
    for dims in [Vector2i(1280,720),Vector2i(844,390)]:
        root.size=dims
        await process_frame
        await process_frame
        for stage in [0,3]:
            panel.call("select_damage",stage)
            await process_frame
            await RenderingServer.frame_post_draw
            evidence(studio.call("_m04_entry_evidence"),stage)
            var shot:Image=preview.get_texture().get_image()
            check(shot!=null and not shot.is_empty(),"actual shared framebuffer")
            if shot!=null and not shot.is_empty():
                check(shot.save_png(folder+"/m04-%d-D%d.png"%[dims.x,stage])==OK,"shared capture")
    for index in [m08,m07,m03,bastion,m04]:
        select_role(selector,index)
        await process_frame
        await process_frame
        actor=studio.get("model_root")
        check(studio.get("preview")==preview and studio.get("camera")==camera,"role roundtrip retains original viewport")
        check(panel.visible==(index==m04),"M04 controls do not leak")
        if index==m08:
            check(actor.get_meta("m08_art_revision","")=="1.7","M08 V1.7 preserved")
        elif index==m07:
            check(actor.has_meta("m07_art_revision") and actor.get_meta("m07_uv_finish_candidate","")=="1.6","M07 approved inspection preserved")
        elif index==m03:
            check(actor.has_meta("m03_art_revision"),"M03 preserved")
        elif index==m04:
            check(actor.get_meta("m04_art_revision","")=="1.3" and actor.get_meta("m04_damage",-1)==0,"M04 healthy return")
            evidence(studio.call("_m04_entry_evidence"),0)
    studio.free()
    if failures==0:
        print("PASS M04 SHARED NATIVE: original selector, desktop/mobile, M08/M07/M03/Bastion roundtrip and exact LOD identity")
    quit(0 if failures==0 else 1)
