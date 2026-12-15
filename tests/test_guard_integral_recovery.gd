extends SceneTree
# Actual original Studio, optional candidate, real GL framebuffer.
const Integral=preload("res://scripts/ui/InfantryGuardIntegralReview.gd")
const Body=Integral.Body
const OUT="res://build/qa/guard-integral-recovery"
var failures:int=0

func _initialize()->void:
    call_deferred("_run")

func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        push_error("GUARD RECOVERY: "+label)

func inventory(actor:Node3D)->Dictionary:
    var rows:Dictionary={}
    for n in actor.find_children("*","MeshInstance3D",true,false):
        var p:=n as MeshInstance3D
        rows[str(actor.get_path_to(p))]=[p.get_instance_id(),p.mesh.get_instance_id() if p.mesh!=null else 0,p.material_override.get_instance_id() if p.material_override!=null else 0,p.transform,p.visible]
    return rows

func frame(view:SubViewport,label:String)->PackedByteArray:
    for i in range(3):
        await process_frame
        await RenderingServer.frame_post_draw
    var image:=view.get_texture().get_image()
    if image==null or image.is_empty():
        check(false,"empty real framebuffer "+label)
        return PackedByteArray()
    image.convert(Image.FORMAT_RGB8)
    check(image.save_png(OUT+"/"+label+".png")==OK,"archive "+label)
    return image.get_data()

func _run()->void:
    if DisplayServer.get_name()=="headless":
        quit(1)
        return
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))==OK,"output directory")
    root.size=Vector2i(1280,720)
    var scene:=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    if scene==null:
        quit(1)
        return
    var host:=scene.instantiate() as Control
    root.add_child(host)
    await process_frame
    await process_frame
    host.call("_studio_jump_category",0)
    host.call("_studio_select_tab",1)
    var view:SubViewport=host.get("preview")
    var camera:Camera3D=host.get("camera")
    var button:Button=host.get("_guard_integral_recovery_button")
    if not is_instance_valid(view) or not is_instance_valid(camera) or not is_instance_valid(button):
        host.free()
        quit(1)
        return
    var receipts:Array[Dictionary]=[]
    var retired:Array[WeakRef]=[]
    for faction in range(8):
        root.size=Vector2i(1280,720) if faction<4 else Vector2i(844,390)
        host.call("_display_role","line")
        host.call("_on_faction",faction)
        check(host.call("_guard_grip_compare",true,true,true,true,true,true),"physical guard base "+str(faction))
        await process_frame
        var actor:Node3D=host.get("model_root")
        if not is_instance_valid(actor) or not Integral.eligible(actor):
            check(false,"eligible guard "+str(faction))
            continue
        var before:Dictionary=inventory(actor)
        var prior_mask:int=Body.mask(actor)
        var pose:Transform3D=camera.global_transform
        var zoom:float=camera.size
        var ordinary:PackedByteArray=await frame(view,"f%d-base"%faction)
        check(button.is_visible_in_tree() and not button.disabled,"visible native control")
        button.pressed.emit()
        var evidence:Dictionary=Integral.evidence(actor)
        check(not evidence.is_empty() and actor.has_meta(Integral.FLAG),"integral actual resource receipt")
        check(evidence.get("body_textures")==39 and evidence.get("head_textures")==11,"exact PBR inventory")
        check(evidence.get("lower_triangles")==512 and evidence.get("lower_original_triangles")==864,"lower armor mesh budget")
        check(host.get("model_root")==actor and host.get("preview")==view and camera.global_transform==pose and camera.size==zoom,"same actor, viewport and camera")
        check(button.text=="Integral · restaurar","restore label")
        var polished:PackedByteArray=await frame(view,"f%d-integral"%faction)
        check(not ordinary.is_empty() and not polished.is_empty() and polished!=ordinary,"actual raster changed")
        button.pressed.emit()
        check(not actor.has_meta(Integral.FLAG) and Body.mask(actor)==prior_mask and inventory(actor)==before,"exact resource rollback")
        var restored:PackedByteArray=await frame(view,"f%d-restored"%faction)
        check(restored==ordinary and not restored.is_empty(),"exact raster rollback")
        receipts.append({"faction":faction,"body_textures":evidence.get("body_textures"),"head_textures":evidence.get("head_textures"),"lower_triangles":evidence.get("lower_triangles"),"same_actor":host.get("model_root")==actor,"exact_restore":restored==ordinary})
        retired.append(weakref(actor))
        host.call("_display_role","infantry_engineer")
        await process_frame
        check(not Integral.apply(host.get("model_root")),"specialist never changed")
    await process_frame
    await process_frame
    var retained:int=0
    for w in retired:
        if w.get_ref()!=null:
            retained+=1
    check(receipts.size()==8 and retired.size()==8 and retained==0,"all factions and retired actors")
    var receipt:=FileAccess.open(OUT+"/receipt.json",FileAccess.WRITE)
    if receipt==null:
        check(false,"receipt")
    else:
        receipt.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE") if not OS.get_environment("TARVOKA_QA_SOURCE").is_empty() else OS.get_environment("GITHUB_SHA"),"cases":receipts,"retained":retained,"failures":failures},"  "))
        receipt.close()
    host.free()
    if failures==0:
        print("PASS GUARD RECOVERY: eight factions, native control, 24 real frames and exact restore")
    quit(int(failures>0))
