extends "res://tests/test_guard_ear_panel_review.gd"
const LiveModes=preload("res://scripts/ui/InfantryGuardMaskStudioModes.gd")
const EAR_LIVE_OUT:String="res://build/qa/guard-ear-panel-studio"

func _ear_press(studio:Control,label:String)->void:
    var buttons:Array[Button]=[]
    for node in studio._guard_grip_panel.find_children("*","Button",true,false):
        var b:=node as Button
        if b.text==label:buttons.append(b)
    check(buttons.size()==1,"one actual control "+label)
    if buttons.size()==1:
        check(buttons[0].is_visible_in_tree() and not buttons[0].disabled,"usable "+label)
        buttons[0].pressed.emit()

func _ear_live_frame(view:SubViewport,label:String)->PackedByteArray:
    for i in range(2):
        await process_frame
        await RenderingServer.frame_post_draw
    var im:Image=view.get_texture().get_image()
    if im==null or im.is_empty():
        check(false,"actual frame")
        return PackedByteArray()
    im.convert(Image.FORMAT_RGBA8)
    check(im.save_png(EAR_LIVE_OUT+"/"+label+".png")==OK,"capture "+label)
    return im.get_data()

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(EAR_LIVE_OUT))==OK,"output")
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
        check(studio.call("_guard_grip_compare",true,true,true,true,true,true,2),"actual entry")
        await process_frame
        var actor:Node3D=studio.model_root
        var view:SubViewport=studio.preview
        var camera:Camera3D=studio.camera
        var unc:Dictionary=_state(actor)
        _ear_press(studio,"Orejeras PBR · comparar")
        check(not actor.has_meta(EarPanel.FLAG) and _state(actor)==unc,"parent prerequisite")
        _ear_press(studio,"Casco curvo · comparar")
        _ear_press(studio,"Carcasa y cuello · comparar")
        _ear_press(studio,"Casco PBR · comparar")
        _ear_press(studio,"Biselado inferior · comparar")
        studio.call("_infantry_review_focus",true)
        studio.call("_infantry_review_look",270.0,"side")
        await process_frame
        var base:Dictionary=_state(actor)
        var e:Dictionary=studio.call("_guard_entry_evidence")
        var orig:Dictionary=e.get("ear_panel",{})
        check(orig.get("active")==false and orig.get("parts",[]).size()==2,"original ear evidence")
        var controls:Dictionary=studio.call("_guard_web_controls_snapshot")
        check(controls.get("buttons",{}).get("ear_panel",{}).get("label_fits")==true,"label fits actual sidebar")
        var transform:Transform3D=camera.global_transform
        var zoom:float=camera.size
        var size:Vector2i=view.size
        var region:Rect2i=_head_rect(actor,camera,size)
        var prefix:String="desktop" if faction<4 else "mobile"
        var before:PackedByteArray=[]
        if faction in [0,4]:before=await _ear_live_frame(view,prefix+"_original")
        _ear_press(studio,"Orejeras PBR · comparar")
        var candidate:Dictionary=_state(actor)
        var current:Dictionary=studio.call("_guard_entry_evidence")
        var coat:Dictionary=current.get("ear_panel",{})
        check(coat.get("active")==true and coat.get("parts",[]).size()==2,"actual two ear resources")
        for i in range(2):
            var p:Dictionary=coat["parts"][i]
            var o:Dictionary=orig["parts"][i]
            check(p["name"]==o["name"] and p["triangles"]==o["triangles"] and p["normal_map"] and p["mesh_id"]!=o["mesh_id"] and p["material_id"]!=o["material_id"],"same geometry, new material")
        check(current["visible_triangles"]==e["visible_triangles"] and current["visible_meshes"]==e["visible_meshes"],"exact budget")
        for key in ["helmet_panel","shell_review","mask_studio_mode","lower_body_review"]:check(current[key]==e[key],"independent "+key)
        _ear_press(studio,"Casco curvo · comparar")
        check(_state(actor)==candidate and actor.has_meta(EarPanel.FLAG),"parent comparison cannot replace ear PBR")
        if faction in [0,4]:
            var after:PackedByteArray=await _ear_live_frame(view,prefix+"_candidate")
            check(_pixel_gate(_pixel_proof(before,after,size,region)),"localized actual ear change")
        # The ear resources stay exactly alive during both other PBR cycles.
        _ear_press(studio,"Casco PBR · comparar")
        check(studio.call("_guard_ear_panel_evidence")==coat,"ear survives helmet original")
        _ear_press(studio,"Casco PBR · comparar")
        check(_state(actor)==candidate,"helmet restores exact independent resources")
        for i in range(1,5):
            _ear_press(studio,"Máscara 3D · comparar")
            var x:Dictionary=studio.call("_guard_entry_evidence")
            check(LiveModes.mode(actor)==i%4 and x["ear_panel"]==coat and x["helmet_panel"]==current["helmet_panel"],"all three independent surfaces")
            check(studio.model_root==actor and studio.preview==view and camera.global_transform==transform and camera.size==zoom,"same actor camera viewport")
        check(_state(actor)==candidate,"exact return after mask cycle")
        for label in ["Protección facial · revisión","Mandíbula · prueba","Máscara · prueba"]:
            _ear_press(studio,label)
            check(studio.call("_guard_ear_panel_evidence")==coat and studio.call("_guard_helmet_panel_evidence")==current["helmet_panel"],"both surfaces survive face swap")
        check(_state(actor)==candidate,"face cycle restored")
        _ear_press(studio,"Orejeras PBR · comparar")
        check(_state(actor)==base and studio.call("_guard_entry_evidence")==e,"exact original resources and receipt")
        if faction in [0,4]:
            var restored:PackedByteArray=await _ear_live_frame(view,prefix+"_restored")
            check(restored==before,"exact original raster")
        _ear_press(studio,"Orejeras PBR · comparar")
        check(_state(actor)==candidate and studio.call("_guard_ear_panel_evidence")==coat,"warm exact resources")
        retired.append(weakref(actor))
        studio.call("_display_role","infantry_engineer")
        await process_frame
        var other:Node3D=studio.model_root
        studio.call("_guard_ear_panel_button")
        check(studio.model_root==other and studio.call("_guard_ear_panel_evidence").is_empty() and not other.has_meta(EarPanel.FLAG),"specialist isolated")
        rows.append({"faction":faction,"layout":prefix,"mask_cycles":4,"helmet_toggles":2,"face_swaps":3,"triangle_delta":0,"warm":true,"restored":true})
    await process_frame
    await process_frame
    var retained:int=0
    for w in retired:
        if w.get_ref()!=null:retained+=1
    check(retired.size()==8 and retained==0,"all retired actors released")
    var file:FileAccess=FileAccess.open(EAR_LIVE_OUT+"/receipt.json",FileAccess.WRITE)
    if file==null:check(false,"receipt")
    else:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"retired":retired.size(),"retained":retained,"failures":failures},"  "))
        file.close()
    studio.free()
    if failures==0:print("PASS GUARD EAR PANEL LIVE STUDIO")
    quit(0 if failures==0 else 1)
