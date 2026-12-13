extends "res://tests/test_guard_body_preset.gd"

# A single live Guard receives all existing inspection finishes. This is
# a composition test, not a new tactical asset or a new visual default.
const CombinedHead=preload("res://scripts/ui/InfantryGuardHeadComparison.gd")
const CombinedShell=preload("res://scripts/ui/InfantryGuardShellComparison.gd")
const CombinedHelmet=preload("res://scripts/ui/InfantryGuardHelmetPanelReview.gd")
const CombinedEar=preload("res://scripts/ui/InfantryGuardEarPanelReview.gd")
const CombinedVisor=preload("res://scripts/ui/InfantryGuardVisorLaminateReview.gd")
const CombinedMask=preload("res://scripts/ui/InfantryGuardMaskStudioModes.gd")
const COMBINED_OUT:String="res://build/qa/guard-head-body-combined"
const HEAD_KEYS:Array[String]=["head_review","shell_review","helmet_panel","ear_panel","visor_laminate","mask_studio_mode"]
const HEAD_CONTROLS:Array[String]=["Casco curvo · comparar","Carcasa y cuello · comparar","Casco PBR · comparar","Orejeras PBR · comparar","Cristal óptico","Máscara 3D · comparar"]

func _combined_press(studio:Control,label:String)->bool:
    var matches:Array[Button]=[]
    for node in studio._guard_grip_panel.find_children("*","Button",true,false):
        var b:Button=node as Button
        if b.text==label:matches.append(b)
    if matches.size()!=1 or not matches[0].is_visible_in_tree() or matches[0].disabled:
        check(false,"unique enabled control "+label)
        return false
    matches[0].pressed.emit()
    return true

func _head_active(actor:Node3D)->bool:
    return CombinedHead.active(actor) and CombinedShell.active(actor) and actor.get_meta(CombinedHelmet.FLAG,false)==true and actor.get_meta(CombinedEar.FLAG,false)==true and actor.get_meta(CombinedVisor.FLAG,false)==true and CombinedMask.mode(actor)==3

func _head_original(actor:Node3D)->bool:
    return not CombinedHead.active(actor) and not CombinedShell.active(actor) and not actor.has_meta(CombinedHelmet.FLAG) and not actor.has_meta(CombinedEar.FLAG) and not actor.has_meta(CombinedVisor.FLAG) and CombinedMask.mode(actor)==0

func _head_receipt(studio:Control)->Dictionary:
    var all:Dictionary=studio.call("_guard_entry_evidence")
    var result:Dictionary={}
    for key in HEAD_KEYS:
        result[key]=all.get(key,{})
    return result

func _head_enable(studio:Control)->bool:
    for label in HEAD_CONTROLS:
        if not _combined_press(studio,label):return false
    # Mask control is a four-mode cycle; one press above selected rounded.
    for i in range(2):
        if not _combined_press(studio,HEAD_CONTROLS[5]):return false
    return _head_active(studio.model_root)

func _head_disable(studio:Control)->bool:
    # One press returns PBR to original, then remove dependent PBR layers
    # before their shell/head parents.
    for i in range(HEAD_CONTROLS.size()-1,-1,-1):
        if not _combined_press(studio,HEAD_CONTROLS[i]):return false
    return _head_original(studio.model_root)

func _combined_frames(studio:Control,prefix:String)->Array:
    var result:Array=[]
    for angle in [0,120,240]:
        studio.call("_infantry_review_look",float(angle),"qa")
        for i in range(2):
            await process_frame
            await RenderingServer.frame_post_draw
        var im:Image=studio.preview.get_texture().get_image()
        if im==null or im.is_empty():
            check(false,"combined framebuffer "+prefix)
            return []
        im.convert(Image.FORMAT_RGBA8)
        check(im.save_png(COMBINED_OUT+"/"+prefix+"_"+str(angle)+".png")==OK,"combined capture "+prefix)
        result.append(im.get_data())
    # Every capture sequence finishes with the same orientation.
    return result

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(COMBINED_OUT))==OK,"combined output")
    var scene:PackedScene=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    if scene==null:quit(1);return
    var studio:Control=scene.instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    studio.call("_studio_jump_category",0)
    studio.call("_studio_select_tab",1)
    var rows:Array[Dictionary]=[]
    var retired:Array[WeakRef]=[]
    for faction in range(8):
        studio.set_process(true)
        root.size=Vector2i(1280,720) if faction<4 else Vector2i(844,390)
        await process_frame
        await process_frame
        studio.call("_display_role","line")
        studio.faction_picker.select(faction)
        studio.faction_picker.item_selected.emit(faction)
        if not studio.call("_guard_grip_compare",true,true,true,true,true,true,2):
            check(false,"combined protection entry "+str(faction));continue
        await process_frame
        await process_frame
        studio.set_process(false)
        var actor:Node3D=studio.model_root
        var view:SubViewport=studio.preview
        var camera:Camera3D=studio.camera
        # Establish the same final capture orientation before storing state.
        studio.call("_infantry_review_look",240.0,"qa")
        var pose:Transform3D=camera.global_transform
        var zoom:float=camera.size
        var before:Dictionary=_state(actor)
        var original_body:Dictionary=Preset.part_evidence(actor)
        var original_head:Dictionary=_head_receipt(studio)
        var initial_tris:int=_visible_triangles(actor)
        var baseline:Array=[]
        var head_frames:Array=[]
        var full_frames:Array=[]
        var prefix:String="f"+str(faction)
        if faction in [0,4]:baseline=await _combined_frames(studio,prefix+"_original")
        check(Preset.mask(actor)==0 and _head_original(actor),"combined original")
        if not _head_enable(studio):
            check(false,"combined head activation "+str(faction));continue
        var head_state:Dictionary=_state(actor)
        var head_receipt:Dictionary=_head_receipt(studio)
        var head_tris:int=_visible_triangles(actor)
        check(head_state!=before and Preset.part_evidence(actor)==original_body,"head preserves all 29 body parts")
        if faction in [0,4]:head_frames=await _combined_frames(studio,prefix+"_head")
        if not _combined_press(studio,"Cuerpo completo · acabado") or Preset.mask(actor)!=Preset.FULL:
            check(false,"combined body activation "+str(faction));continue
        var full:Dictionary=_state(actor)
        var full_body:Dictionary=Preset.part_evidence(actor)
        var full_tris:int=_visible_triangles(actor)
        var exact_head:bool=_head_receipt(studio)==head_receipt and _head_active(actor)
        check(exact_head and full_body.get("unique_textures")==39 and full_tris==head_tris+212,"full body leaves head unchanged")
        if faction in [0,4]:full_frames=await _combined_frames(studio,prefix+"_full")
        check(_combined_press(studio,"Cuerpo completo · acabado") and _state(actor)==head_state and Preset.part_evidence(actor)==original_body,"body first restore preserves head")
        check(_combined_press(studio,"Cuerpo completo · acabado") and _state(actor)==full and Preset.part_evidence(actor)==full_body,"warm full composition")
        # Try blocked parents while dependent finishes are still enabled.
        check(_combined_press(studio,HEAD_CONTROLS[0]) and _state(actor)==full,"reject active head parent replacement")
        check(_combined_press(studio,HEAD_CONTROLS[1]) and _state(actor)==full,"reject active shell parent replacement")
        check(_head_disable(studio) and Preset.part_evidence(actor)==full_body and Preset.mask(actor)==Preset.FULL,"head first restore preserves body")
        check(_head_enable(studio) and _state(actor)==full and _head_receipt(studio)==head_receipt,"warm head after body")
        check(_head_disable(studio) and _combined_press(studio,"Cuerpo completo · acabado"),"reverse restore")
        var restored:bool=_state(actor)==before and Preset.part_evidence(actor)==original_body and _head_receipt(studio)==original_head and Preset.mask(actor)==0 and _head_original(actor)
        check(restored,"all original geometry/materials/visibility restored")
        var raster_ok:bool=true
        if faction in [0,4]:
            var returned:Array=await _combined_frames(studio,prefix+"_restored")
            raster_ok=baseline.size()==3 and returned==baseline and head_frames.size()==3 and full_frames.size()==3
            if raster_ok:
                for i in range(3):
                    raster_ok=raster_ok and baseline[i]!=head_frames[i] and head_frames[i]!=full_frames[i]
            check(raster_ok,"real three-angle changes and exact raster return")
        check(studio.model_root==actor and studio.preview==view and camera.global_transform==pose and camera.size==zoom,"one actor, camera and viewport")
        rows.append({"faction":faction,"base_triangles":initial_tris,"head_triangles":head_tris,"full_triangles":full_tris,"body_texture_count":full_body.get("unique_textures"),"head_preserved":exact_head,"restored":restored,"raster_ok":raster_ok})
        retired.append(weakref(actor))
        studio.call("_display_role","infantry_engineer")
        await process_frame
        await process_frame
        check(studio.model_root!=actor and not Preset.toggle(studio.model_root),"specialist unaffected")
    await process_frame
    await process_frame
    var retained:int=0
    for ref in retired:
        if ref.get_ref()!=null:retained+=1
    check(rows.size()==8 and retained==0,"eight retired actors released")
    var file:FileAccess=FileAccess.open(COMBINED_OUT+"/receipt.json",FileAccess.WRITE)
    if file==null:check(false,"combined receipt")
    else:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"retained":retained,"failures":failures,"scope":"native combined inspection, not production default"}, "  "))
        file.close()
    studio.free()
    if failures==0:print("PASS GUARD COMBINED HEAD BODY")
    quit(0 if failures==0 else 1)
