extends SceneTree
# Only run on the actual assembled shared Studio. No alternate scene or stubs.
const Mixer=preload("res://scripts/audio/SfxMixerV1.gd")
var failures:int=0
func _initialize()->void:
    call_deferred("run")
func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        printerr("FAIL M08 shared host: "+label)

func index_for(picker:OptionButton,key:String)->int:
    for i in range(picker.item_count):
        if str(picker.get_item_metadata(i))==key:
            return i
    return -1

func select_role(picker:OptionButton,index:int)->void:
    picker.select(index)
    picker.item_selected.emit(index)

# RGB-only difference on the actual SubViewport, excluding every UI control.
func changed_pixels(a:Image,b:Image)->int:
    if a==null or b==null or a.is_empty() or b.is_empty() or a.get_size()!=b.get_size():
        return -1
    a.convert(Image.FORMAT_RGBA8)
    b.convert(Image.FORMAT_RGBA8)
    var aa:PackedByteArray=a.get_data()
    var bb:PackedByteArray=b.get_data()
    var count:int=0
    for i in range(0,aa.size(),4):
        if maxi(absi(int(aa[i])-int(bb[i])),maxi(absi(int(aa[i+1])-int(bb[i+1])),absi(int(aa[i+2])-int(bb[i+2]))))>=8:
            count+=1
    return count

func draw_frame(view:SubViewport)->Image:
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    return view.get_texture().get_image()

# Track the actual voice slot and generation, not a parallel sound counter.
func motor_handles(panel:Control)->Array[Dictionary]:
    var result:Array[Dictionary]=[]
    if not is_instance_valid(panel):
        return result
    var audio:Variant=panel.get("_sfx")
    if not is_instance_valid(audio):
        return result
    for voice in audio._voices:
        if is_instance_valid(voice) and voice.playing and voice.get_meta("cue","")=="boat_light":
            result.append({"id":voice.get_instance_id(),"generation":int(voice.get_meta("generation",-1))})
    return result

func run()->void:
    if DisplayServer.get_name()=="headless":
        printerr("FAIL M08 shared host: actual display required")
        quit(1)
        return
    Mixer.ensure()
    check(Mixer.set_level("effects",100),"isolated shared audio profile")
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
    var panel:=studio.get("m08_controls") as Control
    check(selector!=null and preview!=null and camera!=null and panel!=null,"actual host has existing UI and viewport")
    if failures>0:
        studio.free()
        quit(1)
        return
    var m08:int=index_for(selector,"m08_usv")
    var m07:int=index_for(selector,"m07_landing")
    var m03:int=index_for(selector,"m03_corvette")
    var bastion:int=-1
    for i in range(selector.item_count):
        if selector.get_item_text(i).begins_with("Bastión P06"):
            bastion=i
    check(mini(mini(m08,m07),mini(m03,bastion))>=0 and m08!=m07 and m08!=m03,"preserved catalogue and additive M08")
    if failures>0:
        studio.free()
        quit(1)
        return
    select_role(selector,m08)
    await process_frame
    await process_frame
    var info:Dictionary=studio.call("_m08_entry_evidence")
    check(info.get("role")=="m08_usv" and info.get("revision")=="1.7" and info.get("lod")==13 and info.get("stage")==0,"actual V1.7 D0 entry")
    check(info.get("same_selector")==true and info.get("same_viewport")==true and info.get("controls_in_quick_panel")==true,"same native host")
    check(info.get("normal_mapped_meshes",0)>=21 and info.get("unexpected_alpha")==0 and info.get("water_cutout_meshes")==0 and info.get("wake_visible")==false,"authored opaque physical parts; idle foam hidden")
    check(info.get("visible_actions",0)>=9 and info.get("min_touch_height",0)>=44,"native touch targets")
    check(info.get("generic_animation_hidden")==true and info.get("generic_faction_hidden")==true,"no duplicate controls")
    var first:=studio.get("model_root") as Node3D
    var first_id:int=first.get_instance_id()
    panel.call("select_damage",3)
    panel.call("play_action","move")
    panel.call("advance_preview",.25)
    var motor:Array[Dictionary]=motor_handles(panel)
    check(motor.size()==1,"actual navigation starts exactly one motor")
    var faction:=panel.get("faction_picker") as OptionButton
    faction.select(8)
    faction.item_selected.emit(8)
    await process_frame
    await process_frame
    var actor:=studio.get("model_root") as Node3D
    check(actor.get_instance_id()!=first_id and actor.get_meta("m08_studio_faction")==7 and actor.get_meta("m08_damage")==3,"faction rebuild retains damage")
    check(actor.get_node("Estela").visible,"faction rebuild retains navigation")
    check(motor.size()==1 and motor_handles(panel)==motor,"faction rebuild preserves exact audible voice generation")
    var lod:=panel.get("lod_picker") as OptionButton
    for i in [0,1,2]:
        lod.select(i)
        lod.item_selected.emit(i)
        await process_frame
        await process_frame
        actor=studio.get("model_root")
        check(int(actor.get_meta("m08_lod"))==[6,8,13][i] and actor.get_meta("m08_damage")==3,"LOD state preserved")
        check(str(actor.get_meta("m08_art_revision"))==("1.7" if i==2 else "1.3"),"exact LOD identity")
        check(studio.get("preview")==preview and studio.get("camera")==camera,"same camera and viewport")
        check(motor.size()==1 and motor_handles(panel)==motor,"LOD rebuild preserves exact audible voice generation")
    panel.call("select_damage",0)
    check(motor_handles(panel).is_empty(),"repair retires motor")
    check(not actor.get_node("Buque/Dano/Humo").visible and not actor.get_node("Estela").visible,"repair clears effects")
    # Exercise actual native tab navigation, not an artificial panel.
    panel.call("play_action","move")
    check(motor_handles(panel).size()==1,"motor before camera tab")
    studio.call("_studio_select_tab",1)
    check(not panel.is_visible_in_tree() and motor_handles(panel).is_empty(),"camera tab immediately retires inspector motor")
    studio.call("_studio_select_tab",0)
    await process_frame
    check(panel.is_visible_in_tree() and motor_handles(panel).is_empty(),"return to animations never resurrects retired motor")
    panel.call("stop")
    var folder:String="res://build/qa/m08-shared"
    DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
    for dims in [Vector2i(1280,720),Vector2i(844,390)]:
        root.size=dims
        await process_frame
        await process_frame
        panel.call("select_damage",0)
        var sea:=studio.get("_destroyer_water") as MeshInstance3D
        check(is_instance_valid(sea) and sea.visible,"actual shared sea")
        var wake:Node3D=actor.get_node("Estela")
        for item in wake.get_children():
            var foam:=item as MeshInstance3D
            check(foam!=null and foam.mesh!=null and foam.to_global(foam.get_aabb().position).y>sea.global_position.y+.010,"foam clears actual sea")
        var idle:Image=await draw_frame(preview)
        var idle_repeat:Image=await draw_frame(preview)
        var drift:int=changed_pixels(idle,idle_repeat)
        check(drift>=0 and drift<=100,"stable idle framebuffer")
        panel.call("play_action","move")
        panel.call("advance_preview",.31)
        var moving_info:Dictionary=studio.call("_m08_entry_evidence")
        check(moving_info.get("water_cutout_meshes")==2 and moving_info.get("unexpected_alpha")==0 and moving_info.get("wake_visible")==true,"only two intentional water cutouts")
        var hull:=actor.get_node("Buque/Casco") as MeshInstance3D
        var saved_material:Material=hull.material_override
        var invalid_material:=saved_material.duplicate() as StandardMaterial3D
        invalid_material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
        invalid_material.alpha_scissor_threshold=.32
        hull.material_override=invalid_material
        hull.set_meta("m08_water_fx_cutout",true)
        var invalid_info:Dictionary=studio.call("_m08_entry_evidence")
        check(invalid_info.get("unexpected_alpha")==1 and invalid_info.get("water_cutout_meshes")==2,"reject cutout spoof on physical hull")
        hull.material_override=saved_material
        hull.remove_meta("m08_water_fx_cutout")
        var moving:Image=await draw_frame(preview)
        var delta:int=changed_pixels(idle,moving)
        check(wake.visible and delta>=maxi(80,drift*4+40),"actual navigation raster, not sidebar")
        check(motor_handles(panel).size()==1,"actual framebuffer navigation has one motor")
        panel.call("stop")
        var stopped_info:Dictionary=studio.call("_m08_entry_evidence")
        check(stopped_info.get("unexpected_alpha")==0 and stopped_info.get("water_cutout_meshes")==0 and stopped_info.get("wake_visible")==false,"stop hides both water cutouts")
        var stopped:Image=await draw_frame(preview)
        var restored:int=changed_pixels(idle,stopped)
        check(not wake.visible and restored>=0 and restored<=maxi(30,drift+20),"actual stop restores idle raster")
        check(motor_handles(panel).is_empty(),"actual stop retires motor at both resolutions")
        for shot in [["idle",idle],["move",moving],["stop",stopped]]:
            var motion_image:Image=shot[1]
            check(motion_image!=null and not motion_image.is_empty() and motion_image.save_png(folder+"/m08-%d-%s.png"%[dims.x,shot[0]])==OK,"motion raster archive")
        print("M08_SHARED_MOTION ",JSON.stringify({"width":dims.x,"idle_drift":drift,"move_changed":delta,"stop_changed":restored}))
        for stage in [0,3]:
            panel.call("select_damage",stage)
            await process_frame
            await RenderingServer.frame_post_draw
            var data:Dictionary=studio.call("_m08_entry_evidence")
            var bounds:Dictionary=data.get("envelope",{})
            check(data.get("stage")==stage and data.get("visible_smoke")== (stage==3) and data.get("visible_fire")== (stage==3),"native state evidence")
            check(float(bounds.get("left",-1))>=0 and float(bounds.get("top",-1))>=0 and float(bounds.get("right",2))<=1 and float(bounds.get("bottom",2))<=1,"complete envelope fits")
            check(float(bounds.get("min_depth",0))>float(bounds.get("near",1)) and float(bounds.get("max_depth",INF))<float(bounds.get("far",0)),"depth envelope fits")
            var shot:Image=preview.get_texture().get_image()
            check(shot!=null and not shot.is_empty(),"actual shared framebuffer")
            if shot!=null and not shot.is_empty():
                check(shot.save_png(folder+"/m08-%d-D%d.png"%[dims.x,stage])==OK,"shared capture")
    panel.call("select_damage",0)
    panel.call("play_action","move")
    check(motor_handles(panel).size()==1,"motor before role navigation")
    for index in [m07,m03,bastion,m08]:
        select_role(selector,index)
        await process_frame
        await process_frame
        actor=studio.get("model_root")
        check(studio.get("preview")==preview and studio.get("camera")==camera,"role roundtrip retains native viewport")
        check(panel.visible==(index==m08),"M08 controls do not leak")
        check(motor_handles(panel).is_empty(),"role navigation never retains or restarts M08 motor")
        if index==m07:
            check(actor.has_meta("m07_art_revision") and actor.get_meta("m07_uv_finish_candidate","")=="1.6","M07 approved inspection survives")
        elif index==m03:
            check(actor.has_meta("m03_art_revision"),"M03 survives")
        elif index==m08:
            check(actor.get_meta("m08_art_revision","")=="1.7" and actor.get_meta("m08_damage",-1)==0,"M08 healthy return")
    panel.call("play_action","move")
    check(motor_handles(panel).size()==1,"fresh motor before destroying shared host")
    var audio_ref:WeakRef=weakref(panel.get("_sfx"))
    studio.free()
    check(audio_ref.get_ref()==null,"shared host frees owned player")
    await process_frame
    await process_frame
    await create_timer(.35,true,false,true).timeout
    check(Mixer.managed_voice_count()==0,"shared host retirement releases all gain reservations")
    if failures==0:
        print("PASS M08 SHARED AUDIO: exact motor continuity, native tabs and role retirement, desktop/mobile, owner cleanup")
        print("PASS M08 SHARED NATIVE: original host, desktop/mobile framing, role roundtrip, exact LOD and damage preservation")
    quit(0 if failures==0 else 1)
