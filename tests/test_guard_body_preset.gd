extends "res://tests/test_guard_footwear_integrated.gd"
const Preset=preload("res://scripts/ui/InfantryGuardBodyPreset.gd")
const PRESET_OUT:String="res://build/qa/guard-body-preset"

func _meta(actor:Node3D)->Dictionary:
    var d:Dictionary={}
    for key in Preset.FLAGS+Preset.BANKS+[Preset.FLAG]:
        if actor.has_meta(key):d[key]=actor.get_meta(key)
    return d

func _preset_frame(view:SubViewport,label:String)->PackedByteArray:
    for i in range(2):
        await process_frame
        await RenderingServer.frame_post_draw
    var im:Image=view.get_texture().get_image()
    if im==null or im.is_empty():return PackedByteArray()
    im.convert(Image.FORMAT_RGBA8)
    check(im.save_png(PRESET_OUT+"/"+label+".png")==OK,"preset capture")
    return im.get_data()

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(PRESET_OUT))==OK,"output")
    var rows:Array[Dictionary]=[]
    for faction in range(8):
        var actor:Node3D=Models.build("line",faction,true,8)
        root.add_child(actor)
        check(not Preset.toggle(actor),"tactical default excluded")
        if not Grip.apply(actor) or not Shoulder.apply(actor) or not Equipment.apply(actor) or not Face.apply(actor):
            check(false,"certified base");actor.free();continue
        var row_start:int=failures
        var base:Dictionary=_state(actor)
        var tris:int=_visible_triangles(actor)
        actor.set_meta(Toe.BANK,{"rows":[]})
        var cold_bad:Dictionary=_meta(actor)
        check(not Preset.toggle(actor) and _state(actor)==base and _meta(actor)==cold_bad and Preset.mask(actor)==0,"cold failure removes all new banks")
        actor.remove_meta(Toe.BANK)
        check(Preset.mask(actor)==0 and Preset.toggle(actor) and Preset.mask(actor)==Preset.FULL,"cold full body")
        var full:Dictionary=_state(actor)
        check(_visible_triangles(actor)==tris+212-256+Exterior.EXTRA_TRIANGLES+32*Lower.PIECES.size(),"full budget including lower bevel")
        check(Preset.toggle(actor) and Preset.mask(actor)==0 and _state(actor)==base,"cold exact restore")
        check(Preset.toggle(actor) and _state(actor)==full and Preset.toggle(actor) and _state(actor)==base,"warm exact restore")
        check(Lower.select(actor,true) and LegsPBR.select(actor,true) and ClothPBR.select(actor,true) and Knee.select(actor,true),"mixed state")
        var mixed:Dictionary=_state(actor)
        var mixed_mask:int=Preset.mask(actor)
        check(Preset.toggle(actor) and _state(actor)==full and Preset.toggle(actor) and _state(actor)==mixed and Preset.mask(actor)==mixed_mask,"exact prior mix")
        check(Preset.toggle(actor) and Toe.select(actor,false) and Preset.toggle(actor) and _state(actor)==mixed,"manual edit while preset active restores saved mix")
        check(Knee.select(actor,false) and ClothPBR.select(actor,false) and LegsPBR.select(actor,false) and Lower.select(actor,false) and _state(actor)==base,"base again")
        check(Preset.Arm.select(actor,true),"arm textile alone")
        var arm_only:Dictionary=_state(actor)
        check(Preset.toggle(actor) and _state(actor)==full and Preset.toggle(actor) and _state(actor)==arm_only,"arm-first preset compatibility")
        check(Preset.Arm.select(actor,false) and _state(actor)==base,"restore arm-only")
        check(ClothPBR.select(actor,true),"uniform without lower bevel")
        var cloth_only:Dictionary=_state(actor)
        check(Preset.toggle(actor) and _state(actor)==full and Preset.toggle(actor) and _state(actor)==cloth_only,"uniform-first preset compatibility")
        check(ClothPBR.select(actor,false) and _state(actor)==base,"restore uniform-only")
        # Every warm bank must reject corruption and roll back all prior edits.
        var rollback_count:int=0
        for key in Preset.BANKS:
            var bank:Variant=actor.get_meta(key)
            actor.set_meta(key,{"rows":[]})
            var bad:Dictionary=_meta(actor)
            var rolled_back:bool=not Preset.toggle(actor) and _meta(actor)==bad and _state(actor)==base and Preset.mask(actor)==0
            check(rolled_back,"atomic failed activation "+key)
            if rolled_back:rollback_count+=1
            actor.set_meta(key,bank)
        actor.set_meta(Preset.FLAGS[0],1)
        var invalid_flag:Dictionary=_meta(actor)
        check(Preset.mask(actor)==-1 and not Preset.toggle(actor) and _meta(actor)==invalid_flag and _state(actor)==base,"nonboolean layer flag rejected")
        actor.remove_meta(Preset.FLAGS[0])
        check(Preset.toggle(actor) and _state(actor)==full,"recover")
        # A failure late in reverse order must restore all already removed layers.
        var lower_bank:Variant=actor.get_meta(Lower.BANK)
        actor.set_meta(Lower.BANK,{"rows":[]})
        var reverse_bad:Dictionary=_meta(actor)
        var reverse_ok:bool=not Preset.toggle(actor) and _meta(actor)==reverse_bad and _state(actor)==full and Preset.mask(actor)==Preset.FULL
        check(reverse_ok,"atomic failed restoration")
        actor.set_meta(Lower.BANK,lower_bank)
        var saved:Variant=actor.get_meta(Preset.FLAG)
        actor.set_meta(Preset.FLAG,{"actor":actor.get_instance_id(),"mask":-1})
        var invalid:Dictionary=_meta(actor)
        check(not Preset.toggle(actor) and _state(actor)==full and _meta(actor)==invalid,"malformed restore rejected")
        actor.set_meta(Preset.FLAG,saved)
        check(Preset.toggle(actor) and _state(actor)==base,"recovery restore")
        rows.append({"faction":faction,"mixed_mask":mixed_mask,"atomic_rollback":rollback_count==Preset.BANKS.size() and reverse_ok,"warm_exact":failures==row_start,"manual_edit_restored":failures==row_start,"rollback_banks":rollback_count,"reverse_rollback":reverse_ok})
        actor.free()
    root.size=Vector2i(1280,720)
    var scene:PackedScene=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    if scene==null:quit(1);return
    var studio:Control=scene.instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    studio.call("_studio_jump_category",0)
    studio.call("_studio_select_tab",1)
    studio.call("_display_role","line")
    check(studio.call("_guard_grip_compare",true,true,true,true,true,true,2),"native studio")
    await process_frame
    await process_frame
    studio.set_process(false)
    var actor:Node3D=studio.model_root
    var view:SubViewport=studio.preview
    var camera:Camera3D=studio.camera
    var original:Dictionary=_state(actor)
    var pose:Transform3D=camera.global_transform
    var zoom:float=camera.size
    var before:PackedByteArray=await _preset_frame(view,"body_original")
    check(_press_equipment(studio,"Cuerpo completo · acabado") and Preset.mask(actor)==Preset.FULL,"native full preset")
    var activation:Dictionary=studio.call("_guard_web_controls_snapshot").get("last_body_preset_selection",{})
    check(activation.get("accepted")==true and activation.get("requested")==true and activation.get("active")==true and activation.get("before_mask")==0 and activation.get("after_mask")==Preset.FULL and activation.get("same_actor")==true and activation.get("same_camera")==true and activation.get("same_viewport")==true,"actual preset activation receipt")
    var after:PackedByteArray=await _preset_frame(view,"body_candidate")
    check(before!=after and not after.is_empty(),"real changed frame")
    check(_press_equipment(studio,"Cuerpo completo · acabado") and _state(actor)==original,"native exact restore")
    var restoration:Dictionary=studio.call("_guard_web_controls_snapshot").get("last_body_preset_selection",{})
    check(restoration.get("serial",-1)==int(activation.get("serial",-2))+1 and restoration.get("accepted")==true and restoration.get("requested")==false and restoration.get("active")==false and restoration.get("before_mask")==Preset.FULL and restoration.get("after_mask")==0 and restoration.get("same_actor")==true and restoration.get("same_camera")==true and restoration.get("same_viewport")==true,"actual preset restoration receipt")
    var restored:PackedByteArray=await _preset_frame(view,"body_restored")
    check(before==restored and camera.global_transform==pose and camera.size==zoom and studio.model_root==actor and studio.preview==view,"exact raster and camera")
    studio.set_process(true)
    root.size=Vector2i(844,390)
    await process_frame
    await process_frame
    check(studio.call("_guard_web_controls_snapshot").get("buttons",{}).get("body_preset",{}).get("label_fits")==true,"mobile label")
    check(_press_equipment(studio,"Cuerpo completo · acabado") and Preset.mask(actor)==Preset.FULL,"mobile full preset")
    check(_press_equipment(studio,"Cuerpo completo · acabado") and Preset.mask(actor)==0,"mobile restore")
    studio.free()
    var file:FileAccess=FileAccess.open(PRESET_OUT+"/receipt.json",FileAccess.WRITE)
    if file==null:check(false,"receipt")
    else:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"failures":failures,"native_button":true},"  "))
        file.close()
    if failures==0:print("PASS GUARD BODY PRESET")
    quit(0 if failures==0 else 1)
