extends "res://tests/test_a08_integral_bastion_matrix.gd"
const Assembly=preload("res://scripts/ui/A08IntegralLatchesReview.gd")
const Coating=preload("res://scripts/ui/A08WingPanelCoatingPrototype.gd")
const COATING_OUT:String="res://build/qa/a08-wing-panel-coating"

func check_proof(p:Dictionary)->void:
    check(p.get("paths")==Coating.PATHS and p.get("triangles_added")==0 and p.get("mesh_delta")==0 and p.get("material_delta")==0,"only four existing material users")
    check(p.get("active_texture_delta")==0 and p.get("active_decoded_bytes_delta")==0 and p.get("additional_shared_cache_bytes")==699048 and p.get("size")==[256,256],"active texture budget and explicit cache overhead")
    check(p.get("normal_unchanged")==true and p.get("faction_repaint_preserved")==true,"normal and repaint contract")

func texture_contract(folder:String)->Dictionary:
    var protected:int=0
    var changed:Array[int]=[0,0]
    var authored:Image=Coating.Neutral._source(false,false).get_image()
    authored.save_png(folder+"/authored.png")
    for channel in range(2):
        var rough:bool=channel==1
        var source:Image=Coating.Neutral._texture(false,rough).get_image()
        var candidate:Image=Coating.texture(rough).get_image()
        check(source.get_size()==candidate.get_size() and source.get_data().size()==candidate.get_data().size(),"same actual atlas footprint")
        for y in range(256):
            for x in range(256):
                var a:Color=source.get_pixel(x,y)
                var b:Color=candidate.get_pixel(x,y)
                var guarded:bool=Coating._panel(x,y).z==0.0 or Coating._protected(authored,x,y)
                if guarded:
                    check(a==b,"protected original atlas texel")
                    if channel==0:protected+=1
                elif a!=b:changed[channel]+=1
                check(b.a==1.0 and is_equal_approx(b.r,b.g) and is_equal_approx(b.g,b.b),"opaque neutral atlas")
        check(changed[channel]>1000,"meaningful painted panel variation")
        source.save_png(folder+"/before_%d.png"%channel)
        candidate.save_png(folder+"/candidate_%d.png"%channel)
    return {"protected":protected,"changed":changed}

func coating_matrix()->Array[Dictionary]:
    var rows:Array[Dictionary]=[]
    for lod in [6,8,13]:
        for faction in range(-1,8):
            var actor:=Art.build(faction,lod,true,true,true,true,true,true,true,true,true,true,true,true,true,true)
            var original:=resource_snapshot(actor)
            check(not Coating.apply(actor) and resource_snapshot(actor)==original,"requires seven-layer predecessor")
            if lod<13:
                rows.append({"lod":lod,"faction":faction,"active":false})
                actor.free()
                continue
            check(Integral.Machined.Sculpt.Stack.set_level(actor,6) and Assembly.apply(actor),"actual seven-layer assembly")
            var before:=resource_snapshot(actor)
            var mat:=actor.get_meta("a08_surface_enamel") as StandardMaterial3D
            var old_a:Texture2D=mat.albedo_texture
            var old_r:Texture2D=mat.roughness_texture
            var normal:Texture2D=mat.normal_texture
            var color:Color=mat.albedo_color
            var final_part:=actor.get_node(Coating.PATHS[3]) as MeshInstance3D
            if faction==-1:
                final_part.material_override=null
                var bad:=resource_snapshot(actor)
                check(not Coating.apply(actor) and resource_snapshot(actor)==bad and mat.albedo_texture==old_a,"atomic preflight")
                final_part.material_override=mat
            if not Coating.apply(actor):
                check(false,"coating rejected "+str(faction))
                actor.free()
                continue
            var proof:=Coating.evidence(actor)
            check_proof(proof)
            check(resource_snapshot(actor)==before and mat.albedo_color==color and mat.normal_texture==normal,"exact mesh/material identities, transforms and faction color")
            check(not Coating.apply(actor) and not Assembly.restore(actor),"duplicate and out-of-order restore rejected")
            var peer:=Art.build(faction,13,true,true,true,true,true,true,true,true,true,true,true,true,true,true)
            var peer_mat:=peer.get_meta("a08_surface_enamel") as StandardMaterial3D
            check(peer_mat!=mat and peer_mat.albedo_texture==old_a and peer_mat.roughness_texture==old_r,"no cross-actor material mutation")
            peer.free()
            if faction==-1:
                mat.albedo_texture=old_a
                check(not Coating.restore(actor) and mat.roughness_texture==Coating.texture(true),"stale material prevents partial restore")
                mat.albedo_texture=Coating.texture(false)
                for repaint in range(-1,8):
                    check(Art.repaint(actor,repaint) and mat.albedo_color==(actor.get_meta("a08_enamel") as StandardMaterial3D).albedo_color and Coating.evidence(actor)==proof,"live repaint all factions")
                check(Art.repaint(actor,faction) and mat.albedo_color==color,"original faction")
            for stage in range(5):
                check(Art.pose(actor,"idle",0.0,stage) and Coating.evidence(actor)==proof,"damage retains paint resources")
            for action in ["move","attack","impact"]:
                check(Art.pose(actor,action,0.35,0) and Coating.evidence(actor)==proof,"animated wing retains coating")
            check(Art.pose(actor,"idle",0.0,0),"repair")
            check(Coating.restore(actor) and resource_snapshot(actor)==before and mat.albedo_texture==old_a and mat.roughness_texture==old_r and not actor.has_meta(Coating.BANK),"exact predecessor restored")
            check(Assembly.restore(actor) and Assembly.clean(actor),"seven-layer restore after coating")
            rows.append({"lod":lod,"faction":faction,"active":true,"proof":proof})
            actor.free()
    return rows

func _run()->void:
    root.size=Vector2i(1280,720)
    var folder:String=ProjectSettings.globalize_path(COATING_OUT)
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"output")
    var atlas:=texture_contract(folder)
    var variants:=coating_matrix()
    check(variants.size()==27,"27 direct variants")
    var studio:=load("res://scenes/UnitArtStudioWeb.tscn").instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    await select_catalog(studio,"bomber")
    check(studio.call("_a08_set_review_mode","satin") and studio.call("_a08_set_integral_latches_review",true),"actual seven-layer Studio")
    var model:=studio.get("model_root") as Node3D
    studio.set_process(false)
    model.rotation_degrees.y=0.0
    await process_frame
    var reference:=_world_corners(model)
    var original:=resource_snapshot(model)
    var before:=await matrix_capture(studio,model,reference,"before",folder)
    var candidate:Dictionary={}
    var proof:Dictionary={}
    var projected:Dictionary={}
    if Coating.apply(model):
        proof=Coating.evidence(model)
        check_proof(proof)
        candidate=await matrix_capture(studio,model,reference,"candidate",folder)
        # Use the same exact AABB projection as the capture, for all four
        # actual wing meshes. The auditor disallows changes outside it.
        var camera:=studio.get("camera") as Camera3D
        var viewport:=studio.get("preview") as SubViewport
        var bounds:=AABB(reference[0],Vector3.ZERO)
        for p in reference:bounds=bounds.expand(p)
        var center:Vector3=bounds.get_center()
        var distance:float=maxf(8.0,bounds.size.length()*3.0)
        for i in range(ANGLES.size()):
            var direction:Vector3=DIRS[i].normalized()
            camera.global_position=center+direction*distance
            camera.look_at(center,Vector3.FORWARD if absf(direction.y)>0.99 else Vector3.UP)
            camera.size=candidate["frames"][ANGLES[i]]["size"]
            var rects:Array=[]
            for path in Coating.PATHS:
                var part:=model.get_node(path) as MeshInstance3D
                var lo:=Vector2(INF,INF)
                var hi:=Vector2(-INF,-INF)
                for k in range(8):
                    var px:Vector2=camera.unproject_position(part.to_global(part.get_aabb().get_endpoint(k)))
                    lo=lo.min(px)
                    hi=hi.max(px)
                rects.append([maxi(0,floori(lo.x)-3),maxi(0,floori(lo.y)-3),mini(viewport.size.x,ceili(hi.x)+3),mini(viewport.size.y,ceili(hi.y)+3)])
            projected[ANGLES[i]]=rects
        check(before==candidate and resource_snapshot(model)==original,"same actual Studio metrics and resource identities")
        check(Coating.restore(model) and resource_snapshot(model)==original,"exact Studio predecessor")
    else:check(false,"actual Studio coating rejected")
    var restored:=await matrix_capture(studio,model,reference,"restored",folder)
    check(before==restored,"same restored camera and inventory")
    var f:=FileAccess.open(folder+"/receipt.json",FileAccess.WRITE)
    if f!=null:
        f.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"variants":variants,"atlas":atlas,"proof":proof,"before":before,"candidate":candidate,"restored":restored,"rects":projected,"failures":failures},"  "))
        f.close()
    else:check(false,"receipt")
    studio.queue_free()
    await process_frame
    if failures==0:print("PASS A08 WING PANEL COATING")
    quit(0 if failures==0 else 1)
