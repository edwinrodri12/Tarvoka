extends "res://tests/test_guard_footwear_integrated.gd"
const HeadGeo=preload("res://scripts/ui/InfantryGuardHeadComparison.gd")
const ShellGeo=preload("res://scripts/ui/InfantryGuardShellComparison.gd")
const MaskFinish=preload("res://scripts/ui/InfantryGuardMaskSurfaceReview.gd")
const HelmetPBR=preload("res://scripts/ui/InfantryGuardHelmetPanelReview.gd")
const EarPBR=preload("res://scripts/ui/InfantryGuardEarPanelReview.gd")
const LensPBR=preload("res://scripts/ui/InfantryGuardVisorLaminateReview.gd")
const GALLERY_OUT:String="res://build/qa/guard-full-visual-gallery"

func _fit(actor:Node3D,cam:Camera3D,view:SubViewport,dir:Vector3)->bool:
    var box:=AABB()
    var first:bool=true
    for n in actor.find_children("*","MeshInstance3D",true,false):
        var p:MeshInstance3D=n as MeshInstance3D
        if not p.is_visible_in_tree() or p.mesh==null:continue
        var b:AABB=p.global_transform*p.mesh.get_aabb()
        if not b.position.is_finite() or not b.size.is_finite():return false
        box=b if first else box.merge(b)
        first=false
    if first or box.size.y<1.0:return false
    var center:Vector3=box.get_center()
    cam.projection=Camera3D.PROJECTION_ORTHOGONAL
    cam.keep_aspect=Camera3D.KEEP_HEIGHT
    cam.near=.05
    cam.far=100.0
    cam.global_position=center+dir.normalized()*8.0
    cam.look_at(center,Vector3.UP)
    var inverse:Transform3D=cam.global_transform.affine_inverse()
    var extent:=Vector2.ZERO
    for i in range(8):
        var q:Vector3=inverse*box.get_endpoint(i)
        extent=extent.max(Vector2(absf(q.x),absf(q.y)))
    var aspect:float=float(view.size.x)/float(view.size.y)
    cam.size=2.0*maxf(extent.y,extent.x/aspect)/.83
    return cam.size>0 and is_finite(cam.size)

func _gallery_frame(view:SubViewport,label:String)->PackedByteArray:
    for i in range(2):
        await process_frame
        await RenderingServer.frame_post_draw
    var im:Image=view.get_texture().get_image()
    if im==null or im.is_empty():return PackedByteArray()
    im.convert(Image.FORMAT_RGBA8)
    check(im.save_png(GALLERY_OUT+"/"+label+".png")==OK,"capture "+label)
    return im.get_data()

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(GALLERY_OUT))==OK,"output")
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
    for faction in range(8):
        studio.set_process(true)
        studio.set("_faction",faction)
        studio.call("_display_role","line")
        check(studio.call("_guard_grip_compare",true,true,true,true,true,true,2),"actual mask studio "+str(faction))
        await process_frame
        await process_frame
        studio.set_process(false)
        var actor:Node3D=studio.model_root
        var view:SubViewport=studio.preview
        var camera:Camera3D=studio.camera
        check(is_instance_valid(actor) and actor.get_meta("tarvoka_infantry_lod",0)==8,"native LOD8")
        var original:Dictionary=_state(actor)
        var base_triangles:int=_visible_triangles(actor)
        var base_parts:int=0
        for n in actor.find_children("*","MeshInstance3D",true,false):
            if (n as MeshInstance3D).is_visible_in_tree():base_parts+=1
        check(Lower.select(actor,true),"lower bevel")
        check(HeadGeo.select(actor,true) and ShellGeo.select(actor,true) and MaskFinish.select(actor,true),"head geometry and mask material")
        check(HelmetPBR.select(actor,true) and EarPBR.select(actor,true) and LensPBR.select(actor,true),"head PBR")
        var good:bool=true
        for i in range(10):good=_set_layer(actor,i,true) and good
        if not good:
            check(false,"all ten body layers");continue
        var active:Dictionary=_state(actor)
        var full_triangles:int=_visible_triangles(actor)
        var shots:Array[Dictionary]=[]
        for spec in [["front","idle",0.0,0,Vector3(0,.12,-1)],["oblique","idle",0.0,0,Vector3(.8,.2,-1)],["rear","idle",0.0,0,Vector3(-.6,.18,1)],["move","move",.375,0,Vector3(.8,.2,-1)],["attack","attack",.375,0,Vector3(.8,.2,-1)],["damage","damage",.375,3,Vector3(.8,.2,-1)]]:
            var name:String=spec[0]
            var kind:String=spec[1]
            var phase:float=spec[2]
            var damage:int=spec[3]
            check(Family.set_damage(actor,damage) and Models.pose_model("line",actor,kind,phase,Vector2i(0,-1)),"actual pose "+name)
            var contacts:Dictionary=_error(actor)
            check(contacts.get("wrist",1.0)<1e-5 and contacts.get("elbow",1.0)<1e-5,"physical contact "+name)
            for key in active:
                var n:Node=actor.get_node_or_null(NodePath(key))
                if not n is MeshInstance3D:continue
                var p:MeshInstance3D=n as MeshInstance3D
                check(p.mesh.get_instance_id()==active[key]["mesh"] and (p.material_override.get_instance_id() if p.material_override!=null else 0)==active[key]["material"],"pose retains candidate resources")
            var direction:Vector3=actor.global_transform.basis*(spec[4] as Vector3)
            check(_fit(actor,camera,view,direction),"full body camera")
            var file:String="f%d_%s"%[faction,name]
            var raw:PackedByteArray=await _gallery_frame(view,file)
            check(not raw.is_empty(),"native render "+file)
            shots.append({"file":file+".png","kind":kind,"phase":phase,"damage":damage,"wrist":contacts["wrist"],"elbow":contacts["elbow"],"triangles":_visible_triangles(actor),"camera_size":camera.size})
        check(Family.set_damage(actor,0) and Models.pose_model("line",actor,"idle",0.0,Vector2i(0,-1)),"idle restore")
        check(_fit(actor,camera,view,actor.global_transform.basis*Vector3(.8,.2,-1)),"comparison camera")
        var complete:PackedByteArray=await _gallery_frame(view,"f%d_comparison_full"%faction)
        # Restore independent material layers before their supporting geometry.
        for i in range(9,-1,-1):check(_set_layer(actor,i,false),"restore body layer")
        check(LensPBR.select(actor,false) and EarPBR.select(actor,false) and HelmetPBR.select(actor,false) and MaskFinish.select(actor,false) and ShellGeo.select(actor,false) and HeadGeo.select(actor,false) and Lower.select(actor,false),"restore head and bevel")
        var restored:Dictionary=_state(actor)
        check(restored.size()==original.size() and _visible_triangles(actor)==base_triangles,"original topology")
        for key in original:
            check(restored[key]["mesh"]==original[key]["mesh"] and restored[key]["material"]==original[key]["material"],"original identity")
        var base_image:PackedByteArray=await _gallery_frame(view,"f%d_comparison_base"%faction)
        check(base_image!=complete,"visible combined improvement")
        check(Lower.select(actor,true) and HeadGeo.select(actor,true) and ShellGeo.select(actor,true) and MaskFinish.select(actor,true) and HelmetPBR.select(actor,true) and EarPBR.select(actor,true) and LensPBR.select(actor,true),"warm head")
        for i in range(10):check(_set_layer(actor,i,true),"warm body layer")
        var warm:PackedByteArray=await _gallery_frame(view,"f%d_comparison_warm"%faction)
        check(warm==complete,"exact full body warm raster")
        rows.append({"faction":faction,"base_triangles":base_triangles,"full_triangles":full_triangles,"base_visible_parts":base_parts,"shots":shots,"exact_warm":true})
    studio.free()
    var file:FileAccess=FileAccess.open(GALLERY_OUT+"/receipt.json",FileAccess.WRITE)
    if file==null:check(false,"receipt")
    else:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"failures":failures,"scope":"actual native studio LOD8 mask + head geometry/PBR and ten certified body layers; comparative render; not deployed or gameplay default"},"  "))
        file.close()
    if failures==0:print("PASS GUARD FULL VISUAL GALLERY")
    quit(0 if failures==0 else 1)
