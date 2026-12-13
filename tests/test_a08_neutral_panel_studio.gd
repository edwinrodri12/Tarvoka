extends "res://tests/test_a08_exhaust_studio.gd"
const Neutral=preload("res://scripts/ui/A08NeutralPanelFinishReview.gd")

# Check actual visible mesh AABB corners in camera space, not just
# projected width/height: a tighter depth interval must never crop damage.
func check_clip_geometry(studio:Control)->void:
    var camera:=studio.get("camera") as Camera3D
    var art:=studio.get("model_root") as Node3D
    var inverse:Transform3D=camera.global_transform.affine_inverse()
    for node in art.find_children("*","MeshInstance3D",true,false):
        var part:=node as MeshInstance3D
        if not part.is_visible_in_tree() or part.mesh==null:continue
        var xf:Transform3D=inverse*part.global_transform
        var bounds:AABB=part.mesh.get_aabb()
        for corner in range(8):
            var depth:float=-(xf*bounds.get_endpoint(corner)).z
            check(depth>camera.near and depth<camera.far,"clip containment "+str(art.get_path_to(part)))

func neutral_receipt(studio:Control,lod:int,stage:int)->Dictionary:
    check_clip_geometry(studio)
    var r:Dictionary=studio.call("_a08_entry_evidence")
    check(r.get("role")=="bomber" and r.get("revision")==Art.REVISION and r.get("same_selector")==true,"native catalog and revision")
    check(r.get("review")=="neutral" and r.get("review_active")==(lod==13),"exact panel mode")
    check(r.get("lod")==lod and r.get("stage")==stage and r.get("transparent")==0,"native state")
    check(r.get("review_extra_triangles")==(1164 if lod==13 else 0),"no extra panel geometry")
    if lod==13 and stage==0:
        check(r.get("visible_meshes")==110 and r.get("triangles")==4820,"exact exhaust geometry retained")
    check(float(r.get("width_ratio",2.0))>0.0 and float(r.get("width_ratio",2.0))<=0.84 and float(r.get("height_ratio",2.0))>0.0 and float(r.get("height_ratio",2.0))<=0.80,"valid frame")
    return r

# Compare all actual mesh faces, local/global transforms and relevant opaque
# material parameters, including texture bytes, independent of resource IDs.
func texture_digest(texture:Texture2D,cache:Dictionary)->String:
    if texture==null:return ""
    if cache.has(texture):return str(cache[texture])
    var img:Image=texture.get_image()
    if img==null:return "missing"
    var digest:String=img.get_data().hex_encode().sha256_text()
    cache[texture]=digest
    return digest

func state_digest(studio:Control)->String:
    var art:=studio.get("model_root") as Node3D
    var textures:Dictionary={}
    var records:Dictionary={}
    for node in art.find_children("*","MeshInstance3D",true,false):
        var part:=node as MeshInstance3D
        var material:=part.material_override as StandardMaterial3D
        var geometry:Array=[]
        for i in range(part.mesh.get_surface_count()):
            geometry.append(part.mesh.surface_get_arrays(i))
        var data:Array=[part.transform,part.global_transform,part.visible,part.is_visible_in_tree(),part.mesh.get_aabb(),geometry]
        if material!=null:
            data.append_array([material.albedo_color,material.roughness,material.metallic,material.transparency,material.cull_mode,material.normal_enabled,material.normal_scale,material.uv1_triplanar,material.uv1_scale,material.uv1_offset,material.texture_filter,material.texture_repeat,material.emission_enabled,material.emission,material.emission_energy_multiplier,texture_digest(material.albedo_texture,textures),texture_digest(material.roughness_texture,textures),texture_digest(material.normal_texture,textures)])
        records[str(art.get_path_to(part))]=var_to_bytes(data).hex_encode().sha256_text()
    var paths:Array=records.keys()
    paths.sort()
    var ordered:Array=[]
    for path in paths:ordered.append([path,records[path]])
    return var_to_bytes(ordered).hex_encode().sha256_text()

func depth_hits(studio:Control,pixel:Vector2)->Array:
    var camera:=studio.get("camera") as Camera3D
    var art:=studio.get("model_root") as Node3D
    var origin:Vector3=camera.project_ray_origin(pixel)
    var ray:Vector3=camera.project_ray_normal(pixel)
    var hits:Array=[]
    for node in art.find_children("*","MeshInstance3D",true,false):
        var part:=node as MeshInstance3D
        if not part.is_visible_in_tree():continue
        var nearest:float=INF
        var xf:Transform3D=part.global_transform
        var faces:PackedVector3Array=part.mesh.get_faces()
        for i in range(0,faces.size(),3):
            var hit:Variant=Geometry3D.ray_intersects_triangle(origin,ray,xf*faces[i],xf*faces[i+1],xf*faces[i+2])
            if hit is Vector3:
                nearest=minf(nearest,(hit-origin).dot(ray))
        if is_finite(nearest):hits.append({"node":str(art.get_path_to(part)),"depth":nearest})
    hits.sort_custom(func(a:Dictionary,b:Dictionary)->bool:return float(a["depth"])<float(b["depth"]))
    return hits.slice(0,3)

func diagnose_restore(studio:Control,before_path:String,after_path:String)->Array:
    var a:Image=Image.load_from_file(before_path)
    var b:Image=Image.load_from_file(after_path)
    if a==null or b==null or a.get_size()!=b.get_size():return []
    a.convert(Image.FORMAT_RGBA8)
    b.convert(Image.FORMAT_RGBA8)
    var ad:PackedByteArray=a.get_data()
    var bd:PackedByteArray=b.get_data()
    var changed:Array[Vector2i]=[]
    for i in range(0,ad.size(),4):
        if maxi(absi(int(ad[i])-int(bd[i])),maxi(absi(int(ad[i+1])-int(bd[i+1])),absi(int(ad[i+2])-int(bd[i+2]))))>18:
            var index:int=i/4
            changed.append(Vector2i(index%a.get_width(),index/a.get_width()))
    var samples:Array=[]
    if changed.is_empty():return samples
    for i in range(mini(24,changed.size())):
        var at:int=int(float(i)*float(changed.size())/float(mini(24,changed.size())))
        var point:Vector2i=changed[at]
        var hits:Array=depth_hits(studio,Vector2(point)+Vector2(0.5,0.5))
        samples.append({"x":point.x,"y":point.y,"hits":hits,"gap":float(hits[1]["depth"])-float(hits[0]["depth"]) if hits.size()>=2 else -1.0})
    return samples

func _run()->void:
    root.size=Vector2i(1280,720)
    var folder:String=ProjectSettings.globalize_path("res://build/qa/a08-neutral-panel-studio")
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"capture directory")
    var packed:=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    var studio:=packed.instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    check(studio.call("_a08_review_key","revision-paneles")==true and studio.call("_a08_review_key","paneles")==false,"explicit URL only")
    var shared_camera:=studio.get("camera") as Camera3D
    var shared_clip:=Vector2(shared_camera.near,shared_camera.far)
    select_role(studio,"bomber")
    await process_frame
    check(Vector2(shared_camera.near,shared_camera.far)==Vector2(0.5,24.0),"scoped A08 clip planes")
    var baseline:Dictionary=mode_receipt(studio,"standard",13,0)
    var initial_factions:=studio.get("faction_picker") as OptionButton
    initial_factions.select(0)
    initial_factions.item_selected.emit(0)
    var reports:Dictionary={}
    for layout in [Vector2i(1280,720),Vector2i(844,390)]:
        root.size=layout
        await process_frame
        await process_frame
        var suffix:String="desktop" if layout.x==1280 else "mobile"
        studio.call("_a08_look","general")
        check(studio.call("_a08_set_review_mode","exhaust")==true,"prior mode")
        var previous:Dictionary=mode_receipt(studio,"exhaust",13,0)
        await capture(studio,folder+"/exhaust_"+suffix+".png")
        var baseline_digest:String=state_digest(studio)
        var camera:=studio.get("camera") as Camera3D
        var baseline_camera:Transform3D=camera.global_transform
        var baseline_size:float=camera.size
        var baseline_clip:=Vector2(camera.near,camera.far)
        check(baseline_clip==Vector2(0.5,24.0),"precise inspection depth interval")
        var controls:Array[String]=[]
        for i in range(3):
            check(studio.call("_a08_set_review_mode","exhaust")==true,"same-mode control rebuild")
            mode_receipt(studio,"exhaust",13,0)
            check(state_digest(studio)==baseline_digest,"same-mode exact geometry/material state")
            check(camera.global_transform.is_equal_approx(baseline_camera) and is_equal_approx(camera.size,baseline_size),"same-mode exact camera")
            await capture(studio,folder+"/control%d_"%i+suffix+".png")
            controls.append(state_digest(studio))
        check(studio.call("_a08_set_review_mode","neutral")==true,"new mode")
        var selected:Dictionary=neutral_receipt(studio,13,0)
        check(selected["actions"]==baseline["actions"] and selected["triangles"]==previous["triangles"],"unchanged native actions and geometry")
        check((studio.get("status_label") as Label).text.contains("PANELES NO FINAL"),"candidate label")
        await capture(studio,folder+"/neutral_"+suffix+".png")
        studio.call("_a08_look","engines")
        check(studio.get("_a08_focus")!="engines","macro remains exhaust-only")
        for focus in ["front","rear","left","right","top","bottom","general"]:
            studio.call("_a08_look",focus)
            check_clip_geometry(studio)
        studio.call("_a08_look","general")
        var factions:=studio.get("faction_picker") as OptionButton
        for faction in range(8):
            factions.select(faction)
            factions.item_selected.emit(faction)
            var model:=studio.get("model_root") as Node3D
            check(model.has_meta(Neutral.FLAG) and model.get_meta("a08_faction")==faction,"eight faction palettes")
            var wing:=model.get_node("Airframe/Wing_-1/WingShell") as MeshInstance3D
            var enamel:=model.get_meta("a08_enamel") as StandardMaterial3D
            check((wing.material_override as StandardMaterial3D).albedo_color==enamel.albedo_color,"repaint reaches new panel material")
        factions.select(0)
        factions.item_selected.emit(0)
        for lod in [6,8,13]:
            studio.call("_studio_run_animation","a08_lod%d"%lod)
            var before:Dictionary=neutral_receipt(studio,lod,0)
            for stage in [1,2,3,4]:
                studio.call("_studio_run_animation","damage_%d"%stage)
                neutral_receipt(studio,lod,stage)
                studio.call("_studio_run_animation","damage_0")
                var restored:Dictionary=neutral_receipt(studio,lod,0)
                check(restored["visible_meshes"]==before["visible_meshes"] and restored["triangles"]==before["triangles"],"exact geometry restoration")
            if lod<13:
                check(studio.call("_a08_set_review_mode","standard")==true,"tactical opt-out")
                var tactical:Dictionary=mode_receipt(studio,"standard",lod,0)
                check(tactical["triangles"]==before["triangles"] and tactical["visible_meshes"]==before["visible_meshes"],"unchanged tactical geometry")
                check(studio.call("_a08_set_review_mode","neutral")==true,"requested mode retained")
        check(studio.call("_a08_set_review_mode","exhaust")==true,"prior finish restored")
        mode_receipt(studio,"exhaust",13,0)
        await capture(studio,folder+"/restored_"+suffix+".png")
        var restored_digest:String=state_digest(studio)
        check(restored_digest==baseline_digest,"restored geometry/material bytes exactly equal")
        check(camera.global_transform.is_equal_approx(baseline_camera) and is_equal_approx(camera.size,baseline_size),"restored camera exact")
        check(Vector2(camera.near,camera.far)==baseline_clip,"restored clip planes exact")
        reports[suffix]={"clip":[camera.near,camera.far],"native":selected,"baseline_digest":baseline_digest,"control_digests":controls,"restored_digest":restored_digest,"depth_samples":diagnose_restore(studio,folder+"/exhaust_"+suffix+".png",folder+"/restored_"+suffix+".png")}
        check(studio.call("_a08_set_review_mode","standard")==true,"standard reset")
        mode_receipt(studio,"standard",13,0)
    check(studio.call("_a08_set_review_mode","neutral")==true,"activate before role exit")
    select_role(studio,"fighter")
    await process_frame
    check(Vector2(shared_camera.near,shared_camera.far)==shared_clip,"other role inherits original clip planes")
    check(not studio.get("_a08_neutral_requested") and not studio.get("_a08_review_requested") and not studio.get("_a08_cockpit_requested") and not studio.get("_a08_exhaust_requested"),"all mode flags reset")
    select_role(studio,"bomber")
    await process_frame
    mode_receipt(studio,"standard",13,0)
    var file:=FileAccess.open(folder+"/receipt.json",FileAccess.WRITE)
    check(file!=null,"receipt")
    if file!=null:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"layouts":reports,"failures":failures},"  "))
        file.close()
    studio.queue_free()
    await process_frame
    if failures==0:print("PASS A08 NEUTRAL STUDIO: five modes, eight factions, two layouts, 24 damage restorations, 12 native frames with rebuild controls")
    quit(0 if failures==0 else 1)
