extends SceneTree
const Models=preload("res://scripts/ui/UnitModels3D.gd")
const Grip=preload("res://scripts/ui/InfantryGuardGripReview.gd")
const Shoulder=preload("res://scripts/ui/InfantryGuardShoulderReview.gd")
const Equipment=preload("res://scripts/ui/InfantryGuardEquipmentReview.gd")
const Face=preload("res://scripts/ui/InfantryGuardFaceFinish.gd")
const Integral=preload("res://scripts/ui/InfantryGuardIntegralReview.gd")
const Body=Integral.Body
const OUT="res://build/qa/guard-integral-finish"
var failures:int=0

func _initialize()->void:
    call_deferred("_run")

func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        push_error("GUARD INTEGRAL: "+label)

func state(actor:Node3D)->Dictionary:
    var rows:Dictionary={}
    for node in actor.find_children("*","MeshInstance3D",true,false):
        var p:MeshInstance3D=node as MeshInstance3D
        rows[str(actor.get_path_to(p))]=[p.get_instance_id(),p.mesh.get_instance_id() if p.mesh!=null else 0,p.material_override.get_instance_id() if p.material_override!=null else 0,p.transform,p.visible]
    var meta:Dictionary={}
    for key in Body.FLAGS+Body.BANKS+[Body.FLAG]+Integral.HEAD_FLAGS+Integral.HEAD_BANKS:
        if actor.has_meta(key):meta[key]=actor.get_meta(key)
    return {"rows":rows,"meta":meta}

func capture(view:SubViewport,label:String)->PackedByteArray:
    for i in range(3):
        await process_frame
        await RenderingServer.frame_post_draw
    var image:Image=view.get_texture().get_image()
    if image==null or image.is_empty():return PackedByteArray()
    image.convert(Image.FORMAT_RGBA8)
    check(image.save_png(OUT+"/"+label+".png")==OK,"capture "+label)
    return image.get_data()

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))==OK,"output")
    root.size=Vector2i(1280,720)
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
        root.size=Vector2i(1280,720) if faction<4 else Vector2i(844,390)
        studio.call("_display_role","line")
        studio.call("_on_faction",faction)
        check(studio.call("_guard_grip_compare",true,true,true,true,true,true),"base protection")
        await process_frame
        var actor:Node3D=studio.model_root
        var camera:Camera3D=studio.camera
        var view:SubViewport=studio.preview
        var prefix:String="f%d_"%faction
        # Force a late optical failure after body/crown/ear application.
        if faction==0:
            var lens:MeshInstance3D=actor.find_child(Face.VISOR,true,false) as MeshInstance3D
            var old:Material=lens.material_override
            var bad:StandardMaterial3D=old.duplicate() as StandardMaterial3D
            bad.emission_enabled=true
            lens.material_override=bad
            var rejected:Dictionary=state(actor)
            check(not Integral.apply(actor) and state(actor)==rejected and Body.mask(actor)==0,"late failure exact rollback")
            rejected={}
            lens.material_override=old
        check(Body.toggle(actor),"body baseline")
        var body:Dictionary=Body.part_evidence(actor)
        var before:Dictionary=state(actor)
        var base:Dictionary=studio.call("_guard_entry_evidence")
        var camera_pose:Transform3D=camera.global_transform
        var zoom:float=camera.size
        var original:PackedByteArray=await capture(view,prefix+"body")
        check(studio.call("_studio_apply_guard_entry","acabado-integral"),"integral entry")
        var active:Dictionary=Integral.evidence(actor)
        var current:Dictionary=studio.call("_guard_entry_evidence")
        check(not active.is_empty() and active.get("head_textures",0)>=8 and current.get("visible_meshes")==base.get("visible_meshes")-1 and current.get("transparent_surfaces")==0,"actual integrated geometry and maps")
        check(studio.model_root==actor and studio.preview==view and camera.global_transform==camera_pose and camera.size==zoom and Body.part_evidence(actor)==body,"same actor camera and twelve body layers")
        var live:Dictionary=state(actor)
        check(studio.call("_studio_apply_guard_entry","acabado-integral") and state(actor)==live and Integral.evidence(actor)==active,"idempotent entry")
        var candidate:PackedByteArray=await capture(view,prefix+"integral")
        check(not original.is_empty() and original!=candidate,"visible integral improvement")
        studio.call("_infantry_review_focus",true)
        studio.call("_infantry_review_look",270.0,"side")
        await capture(view,prefix+"closeup")
        studio.call("_infantry_review_focus",false)
        # Existing controls remain independently reversible, in dependency order.
        check(Integral.Lens.select(actor,false) and Integral.Ear.select(actor,false) and Integral.Helmet.select(actor,false) and Integral.Shell.select(actor,false) and Integral.Head.select(actor,false),"restore individual head layers")
        check(state(actor)["rows"]==before["rows"] and Body.part_evidence(actor)==body and Integral.evidence(actor).is_empty(),"exact original mesh/material identity")
        # Reopen from warm banks without replacing the actor.
        check(Integral.apply(actor) and state(actor)["rows"]==live["rows"] and Integral.evidence(actor)==active,"warm resource reuse")
        rows.append({"faction":faction,"body_textures":body.get("unique_textures"),"head_textures":active.get("head_textures"),"base_triangles":base.get("visible_triangles"),"triangles":current.get("visible_triangles"),"visible_meshes":current.get("visible_meshes"),"parts":active.get("parts",[]).size()})
        before={};live={};retired.append(weakref(actor))
        studio.call("_display_role","infantry_engineer")
        await process_frame
        check(not Integral.apply(studio.model_root) and Integral.evidence(studio.model_root).is_empty(),"specialist isolated")
    await process_frame
    await process_frame
    var retained:int=0
    for w in retired:
        if w.get_ref()!=null:retained+=1
    check(retired.size()==8 and retained==0,"retired actor lifecycle")
    var file:FileAccess=FileAccess.open(OUT+"/receipt.json",FileAccess.WRITE)
    if file==null:check(false,"receipt")
    else:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"retired":retired.size(),"retained":retained,"failures":failures},"  "))
        file.close()
    studio.free()
    if failures==0:print("PASS GUARD INTEGRAL FINISH")
    quit(0 if failures==0 else 1)
