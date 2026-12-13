extends "res://tests/test_guard_mask_relief_review.gd"
const Modes=preload("res://scripts/ui/InfantryGuardMaskStudioModes.gd")
const MODE_OUT:String="res://build/qa/guard-mask-studio-modes"

func _press(studio:Control,label:String)->void:
    var buttons:Array[Button]=[]
    for n in studio.find_children("*","Button",true,false):
        var b:=n as Button
        if b.text==label:buttons.append(b)
    check(buttons.size()==1,"unique control "+label)
    if buttons.size()==1:
        check(buttons[0].is_visible_in_tree() and not buttons[0].disabled,"usable "+label)
        buttons[0].pressed.emit()

func _frame(view:SubViewport,label:String)->PackedByteArray:
    for i in range(2):
        await process_frame
        await RenderingServer.frame_post_draw
    var im:Image=view.get_texture().get_image()
    if im==null or im.is_empty():
        check(false,"missing native frame")
        return PackedByteArray()
    im.convert(Image.FORMAT_RGBA8)
    check(im.save_png(MODE_OUT+"/"+label+".png")==OK,"frame "+label)
    return im.get_data()

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(MODE_OUT))==OK,"output")
    root.size=Vector2i(1280,720)
    var scene:PackedScene=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    if scene==null:
        quit(1)
        return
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
        var camera:Camera3D=studio.camera
        var view:SubViewport=studio.preview
        _press(studio,"Máscara 3D · comparar")
        check(Modes.mode(actor)==0,"curved prerequisite")
        _press(studio,"Casco curvo · comparar")
        _press(studio,"Biselado inferior · comparar")
        _press(studio,"Carcasa y cuello · comparar")
        _press(studio,"Acabado de máscara · comparar")
        var shaded:Dictionary=_state(actor)
        _press(studio,"Máscara 3D · comparar")
        check(Modes.mode(actor)==0 and _state(actor)==shaded,"incompatible shading preserved")
        _press(studio,"Acabado de máscara · comparar")
        studio.call("_infantry_review_focus",true)
        studio.call("_infantry_review_look",180.0,"front")
        await process_frame
        var baseline:Dictionary=_state(actor)
        var e:Dictionary=studio.call("_guard_entry_evidence")
        var original:int=e["visible_triangles"]
        var transform:Transform3D=camera.global_transform
        var size:float=camera.size
        var evidence:Array[Dictionary]=[]
        var before:PackedByteArray=[]
        var suffix:String="desktop" if faction<4 else "mobile"
        if faction in [0,4]:before=await _frame(view,suffix+"_original")
        var region:Rect2i=_head_rect(actor,camera,view.size)
        for i in range(1,4):
            _press(studio,"Máscara 3D · comparar")
            check(Modes.mode(actor)==i,"actual mode "+str(i))
            var current:Dictionary=studio.call("_guard_entry_evidence")
            var receipt:Dictionary=current.get("mask_studio_mode",{})
            check(receipt.get("mode")==Modes.NAMES[i] and receipt.get("parts",[]).size()==3,"real mesh evidence")
            check(current["visible_triangles"]==original+[0,160,308,308][i],"exact budget")
            for key in ["lower_body_review","head_review","shell_review"]:check(current[key]==e[key],"independent "+key)
            check(studio.model_root==actor and studio.camera==camera and studio.preview==view and camera.global_transform==transform and camera.size==size,"same actor camera viewport")
            var snapshot:Dictionary=_state(actor)
            _press(studio,"Casco curvo · comparar")
            _press(studio,"Acabado de máscara · comparar")
            _press(studio,"Mandíbula · prueba")
            check(_state(actor)==snapshot and Modes.mode(actor)==i,"incompatible controls reject without mutation")
            evidence.append(receipt)
            if faction in [0,4]:
                var after:PackedByteArray=await _frame(view,suffix+"_"+Modes.NAMES[i])
                check(_pixel_gate(_pixel_proof(before,after,view.size,region)),"localized candidate")
        # Force the last restoration to fail AFTER PBR and continuous
        # have already been removed; the transaction must undo both.
        var healthy:Array=actor.get_meta(Rounded.BANK)
        var broken:Array=healthy.duplicate(true)
        broken[1]["candidate"]=null
        actor.set_meta(Rounded.BANK,broken)
        var prior:Dictionary=_state(actor)
        var prior_evidence:Dictionary=Modes.evidence(actor)
        var continuous_bank:Dictionary=actor.get_meta(Continuous.BANK)
        var relief_bank:Dictionary=actor.get_meta(Relief.BANK)
        _press(studio,"Máscara 3D · comparar")
        var rollback:bool=Modes.mode(actor)==3 and _state(actor)==prior and Modes.evidence(actor)==prior_evidence and actor.get_meta(Rounded.BANK)==broken and actor.get_meta(Continuous.BANK)==continuous_bank and actor.get_meta(Relief.BANK)==relief_bank
        check(rollback,"late restore failure rolls back both earlier changes and bank identity")
        actor.set_meta(Rounded.BANK,healthy)
        _press(studio,"Máscara 3D · comparar")
        check(Modes.mode(actor)==0 and _state(actor)==baseline and studio.call("_guard_entry_evidence")==e,"all exact resources restored")
        if faction in [0,4]:
            var restored:PackedByteArray=await _frame(view,suffix+"_restored")
            check(restored==before,"exact raster restore")
        for i in range(3):
            _press(studio,"Máscara 3D · comparar")
            check(Modes.evidence(actor)==evidence[i],"warm exact mesh and material reuse")
        retired.append(weakref(actor))
        studio.call("_display_role","infantry_engineer")
        await process_frame
        var engineer:Node3D=studio.model_root
        studio.call("_guard_mask_studio_mode_button")
        check(studio.model_root==engineer and studio.call("_guard_mask_studio_evidence").is_empty(),"no stale specialist changes")
        rows.append({"faction":faction,"layout":suffix,"modes":evidence,"base_triangles":original,"restored":true,"late_rollback":rollback})
    # Rebuild the real actor through faction and LOD paths while PBR
    # is active. The old resources and receipts must not leak.
    studio.call("_display_role","line")
    check(studio.call("_guard_grip_compare",true,true,true,true,true,true,2),"final rebuild entry")
    _press(studio,"Casco curvo · comparar")
    for i in range(3):_press(studio,"Máscara 3D · comparar")
    var old_actor:Node3D=studio.model_root
    check(Modes.mode(old_actor)==3,"PBR before faction replacement")
    var serial:int=111
    studio.set("_guard_mask_mode_click_serial",serial)
    studio.set("_guard_mask_mode_click_receipt",{"serial":serial,"accepted":true})
    var old_ref:WeakRef=weakref(old_actor)
    studio.faction_picker.select(0)
    studio.faction_picker.item_selected.emit(0)
    var faction_clear:bool=studio.model_root!=old_actor and Modes.mode(studio.model_root)==0 and studio.get("_guard_mask_mode_click_receipt")=={} and studio.get("_guard_mask_mode_click_serial")==serial
    check(faction_clear,"actual faction replacement clears mode evidence without resetting serial")
    var next:Node3D=studio.model_root
    check(studio.call("_guard_grip_compare",true,true,true,true,true,true,2),"next mask entry")
    _press(studio,"Casco curvo · comparar")
    for i in range(3):_press(studio,"Máscara 3D · comparar")
    check(Modes.mode(studio.model_root)==3,"PBR before LOD replacement")
    studio.set("_guard_mask_mode_click_receipt",{"serial":serial,"accepted":true})
    var lod_ref:WeakRef=weakref(studio.model_root)
    studio.call("_infantry_review_lod",13)
    var lod_clear:bool=Modes.mode(studio.model_root)==0 and studio.get("infantry_review_lod")==13 and studio.get("_guard_mask_mode_click_receipt")=={} and studio.get("_guard_mask_mode_click_serial")==serial
    check(lod_clear,"actual LOD replacement clears mode evidence")
    await process_frame
    await process_frame
    check(old_ref.get_ref()==null and lod_ref.get_ref()==null,"both replaced PBR actors released")
    var retained:int=0
    for w in retired:
        if w.get_ref()!=null:retained+=1
    check(retired.size()==8 and retained==0,"no retained actors")
    var f:FileAccess=FileAccess.open(MODE_OUT+"/receipt.json",FileAccess.WRITE)
    if f==null:check(false,"receipt")
    else:
        f.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"retired":retired.size(),"retained":retained,"faction_rebuild_clear":faction_clear,"lod_rebuild_clear":lod_clear,"replaced_pbr_retained":int(old_ref.get_ref()!=null)+int(lod_ref.get_ref()!=null),"failures":failures},"  "))
        f.close()
    studio.free()
    if failures==0:print("PASS GUARD MASK STUDIO MODES")
    quit(0 if failures==0 else 1)
