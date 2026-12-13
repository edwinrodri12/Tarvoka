extends "res://tests/test_guard_helmet_panel_review.gd"
const MaskModesLive=preload("res://scripts/ui/InfantryGuardMaskStudioModes.gd")
const LIVE_OUT:String="res://build/qa/guard-helmet-panel-studio"

func _panel_press(studio:Control,label:String)->void:
    var buttons:Array[Button]=[]
    for node in studio._guard_grip_panel.find_children("*","Button",true,false):
        var b:=node as Button
        if b.text==label:buttons.append(b)
    check(buttons.size()==1,"unique real control "+label)
    if buttons.size()==1:
        check(buttons[0].is_visible_in_tree() and not buttons[0].disabled,"usable "+label)
        buttons[0].pressed.emit()

func _panel_frame(view:SubViewport,label:String)->PackedByteArray:
    for i in range(2):
        await process_frame
        await RenderingServer.frame_post_draw
    var im:Image=view.get_texture().get_image()
    if im==null or im.is_empty():
        check(false,"missing real viewport")
        return PackedByteArray()
    im.convert(Image.FORMAT_RGBA8)
    check(im.save_png(LIVE_OUT+"/"+label+".png")==OK,"actual frame "+label)
    return im.get_data()

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(LIVE_OUT))==OK,"output")
    var scene:PackedScene=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    if scene==null:
        quit(1)
        return
    root.size=Vector2i(1280,720)
    var studio:Control=scene.instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    studio.call("_studio_jump_category",0)
    studio.call("_studio_select_tab",1)
    var rows:Array[Dictionary]=[]
    var retired:Array[WeakRef]=[]
    for faction in range(8):
        root.size=Vector2i(1280,720) if faction<4 else Vector2i(844,390)
        await process_frame
        await process_frame
        studio.call("_display_role","line")
        studio.faction_picker.select(faction)
        studio.faction_picker.item_selected.emit(faction)
        check(studio.call("_guard_grip_compare",true,true,true,true,true,true,2),"mask entry")
        await process_frame
        var actor:Node3D=studio.model_root
        var view:SubViewport=studio.preview
        var camera:Camera3D=studio.camera
        var uncertified:Dictionary=_state(actor)
        _panel_press(studio,"Casco PBR · comparar")
        check(not actor.has_meta(HelmetDetail.FLAG) and _state(actor)==uncertified,"parent prerequisite")
        _panel_press(studio,"Casco curvo · comparar")
        _panel_press(studio,"Biselado inferior · comparar")
        _panel_press(studio,"Carcasa y cuello · comparar")
        studio.call("_infantry_review_focus",true)
        studio.call("_infantry_review_look",270.0,"side")
        await process_frame
        var base_state:Dictionary=_state(actor)
        var original:Dictionary=studio.call("_guard_entry_evidence")
        var helmet:Dictionary=original.get("helmet_panel",{})
        check(helmet.get("active")==false and helmet.get("triangles")==320,"original actual shell evidence")
        var controls:Dictionary=studio.call("_guard_web_controls_snapshot")
        var control:Dictionary=controls.get("buttons",{}).get("helmet_panel",{})
        check(control.get("label_fits")==true,"helmet label fits actual native sidebar")
        var transform:Transform3D=camera.global_transform
        var zoom:float=camera.size
        var size:Vector2i=view.size
        var region:Rect2i=_head_rect(actor,camera,size)
        var suffix:String="desktop" if faction<4 else "mobile"
        var before:PackedByteArray=[]
        if faction in [0,4]:before=await _panel_frame(view,suffix+"_original")
        _panel_press(studio,"Casco PBR · comparar")
        var coat_state:Dictionary=_state(actor)
        var current:Dictionary=studio.call("_guard_entry_evidence")
        var coat:Dictionary=current.get("helmet_panel",{})
        check(coat.get("active")==true and coat.get("normal_map")==true and coat.get("mesh_id")!=helmet.get("mesh_id") and coat.get("material_id")!=helmet.get("material_id"),"actual candidate resource identity")
        check(current["visible_triangles"]==original["visible_triangles"] and current["visible_meshes"]==original["visible_meshes"],"same mesh and triangle counts")
        for key in ["lower_body_review","head_review","mask_studio_mode"]:check(current[key]==original[key],"independent "+key)
        _panel_press(studio,"Carcasa y cuello · comparar")
        check(_state(actor)==coat_state and actor.has_meta(HelmetDetail.FLAG),"parent cannot replace live PBR shell")
        if faction in [0,4]:
            var after:PackedByteArray=await _panel_frame(view,suffix+"_candidate")
            check(_pixel_gate(_pixel_proof(before,after,size,region)),"localized real helmet raster")
        for i in range(1,5):
            _panel_press(studio,"Máscara 3D · comparar")
            var e:Dictionary=studio.call("_guard_entry_evidence")
            check(MaskModesLive.mode(actor)==i%4 and e["helmet_panel"]==coat and e["shell_review"]==current["shell_review"],"independent actual mask and helmet cycle")
            check(studio.model_root==actor and studio.preview==view and camera.global_transform==transform and camera.size==zoom,"same actor camera viewport")
        check(_state(actor)==coat_state,"mask cycle restores all resources with helmet active")
        for label in ["Protección facial · revisión","Mandíbula · prueba","Máscara · prueba"]:
            _panel_press(studio,label)
            check(studio.call("_guard_helmet_panel_evidence")==coat,"helmet survives actual face variant")
        check(_state(actor)==coat_state,"face cycle exact restore")
        _panel_press(studio,"Casco PBR · comparar")
        check(_state(actor)==base_state and studio.call("_guard_entry_evidence")==original,"exact original resources and entry")
        if faction in [0,4]:
            var restored:PackedByteArray=await _panel_frame(view,suffix+"_restored")
            check(restored==before,"exact raster restoration")
        _panel_press(studio,"Casco PBR · comparar")
        check(_state(actor)==coat_state and studio.call("_guard_helmet_panel_evidence")==coat,"warm exact reuse")
        retired.append(weakref(actor))
        studio.call("_display_role","infantry_engineer")
        await process_frame
        var other:Node3D=studio.model_root
        studio.call("_guard_helmet_panel_button")
        check(studio.model_root==other and studio.call("_guard_helmet_panel_evidence").is_empty() and not other.has_meta(HelmetDetail.FLAG),"specialist isolation")
        rows.append({"faction":faction,"layout":suffix,"triangle_delta":0,"mask_cycles":4,"face_swaps":3,"warm":true,"restored":true})
    await process_frame
    await process_frame
    var retained:int=0
    for w in retired:
        if w.get_ref()!=null:retained+=1
    check(retired.size()==8 and retained==0,"retired actual actors released")
    var file:FileAccess=FileAccess.open(LIVE_OUT+"/receipt.json",FileAccess.WRITE)
    if file==null:check(false,"receipt")
    else:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"retired":retired.size(),"retained":retained,"failures":failures},"  "))
        file.close()
    studio.free()
    if failures==0:print("PASS GUARD HELMET PANEL LIVE STUDIO")
    quit(0 if failures==0 else 1)
