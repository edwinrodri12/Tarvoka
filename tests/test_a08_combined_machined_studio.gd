extends "res://tests/test_a08_twelve_native_studio.gd"
const Sculpt=preload("res://scripts/ui/A08CombinedAirframeSculpt.gd")
const Machined=preload("res://scripts/ui/A08MachinedAirframeReview.gd")
const MACHINED_STUDIO_OUT:String="res://build/qa/a08-combined-machined-studio"

func machined_receipt(studio:Control,lod:int,stage:int,requested:bool)->Dictionary:
    var r:Dictionary=studio.call("_a08_entry_evidence")
    var actor:=studio.get("model_root") as Node3D
    var active:bool=requested and lod==13
    check(r.get("review")=="satin" and r.get("lod")==lod and r.get("stage")==stage and r.get("transparent")==0,"native sculpt state")
    check(Stack.level(actor)==(6 if lod==13 else 0) and actor.has_meta(Machined.BANK)==active,"actual combined layer")
    check(r.has("machined_airframe")==requested and not r.has("rounded_profile") and not r.has("combined_sculpt"),"independent receipts")
    if requested:
        var entry:Dictionary=r.get("machined_airframe",{})
        check(entry.get("requested")==true and entry.get("active")==active,"requested versus active")
        var proof:Dictionary=entry.get("proof",{})
        if active:
            check(proof==Machined.evidence(actor),"live exact composition proof")
            check_machined(proof)
            if stage==0:check(r.get("triangles")==6500 and r.get("visible_meshes")==128,"exact combined inventory")
        else:check(proof.is_empty() and Machined.clean(actor),"no tactical sculpture")
    else:
        satin_receipt(studio,lod,stage)
        check(Machined.clean(actor),"ordinary actor contains no experimental banks")
    var controls:Dictionary=studio.call("_a08_web_controls_snapshot")
    var state:Dictionary=controls.get("state",{})
    check(state.has("machined_airframe_requested")==requested and not state.has("rounded_profile_requested") and not state.has("combined_sculpt_requested"),"control receipt isolation")
    if requested:check(state.get("machined_airframe_active")==active,"live control receipt")
    check_clip_geometry(studio)
    return r

func check_machined(proof:Dictionary)->void:
    check(proof.get("triangles_added")==744 and proof.get("mesh_delta")==0 and proof.get("material_delta")==1 and proof.get("texture_delta")==2 and proof.get("decoded_texture_bytes_added")==174760,"exact aggregate budget")
    var geometry:Dictionary=proof.get("sculpt",{})
    var finish:Dictionary=proof.get("finish",{})
    check(geometry.get("triangles_added")==744 and geometry.get("material_delta")==0 and geometry.get("texture_delta")==0,"unchanged certified geometry budget")
    check(finish.get("triangle_delta")==0 and finish.get("mesh_delta")==0 and finish.get("material_delta")==1 and finish.get("texture_delta")==2 and finish.get("decoded_texture_bytes")==174760,"bounded finish")
    check(finish.get("size",[])==[128,128] and finish.get("panels",[]).size()==2,"two mapped panels")
    var p:Dictionary=geometry.get("profile",{})
    var s:Dictionary=geometry.get("seam",{})
    var f:Dictionary=geometry.get("fin",{})
    check(p.get("triangles_added")==416 and p.get("support_samples")==168 and p.get("support_error",INF)<=0.00001,"rounded predecessor proof")
    check(s.get("triangles_added")==224 and s.get("preserved_vertices")==1392 and s.get("preserved_normal_error")==0 and s.get("preserved_normals_changed")==0,"exact rear transition")
    var radial:Dictionary=s.get("radial",{})
    check(radial.get("samples")==1728 and radial.get("crossing_spread",INF)<=0.006 and radial.get("min_inner",-INF)>=0.002 and radial.get("min_outer",-INF)>=0.002,"closed single crossing")
    check(f.get("triangles_added")==104 and f.get("panels",[]).size()==2,"two conformal fin panels")

func resources(actor:Node3D)->Dictionary:
    var result:Dictionary={}
    for node in actor.find_children("*","MeshInstance3D",true,false):
        var part:=node as MeshInstance3D
        result[str(actor.get_path_to(part))]=[part.mesh,part.material_override,part.transform,part.visible]
    return result

func direct_matrix()->Array[Dictionary]:
    var variants:Array[Dictionary]=[]
    for lod in [6,8,13]:
        for faction in range(-1,8):
            var actor:=Art.build(faction,lod,true,true,true,true,true,true,true,true,true,true,true,true,true,true)
            if lod==13:check(Stack.set_level(actor,6),"satin predecessor")
            var original:=resources(actor)
            if lod<13:
                check(not Machined.apply(actor) and Machined.clean(actor) and resources(actor)==original,"direct tactical rejection")
                variants.append({"lod":lod,"faction":faction,"active":false})
                actor.free()
                continue
            var right:=actor.get_node("Airframe/Fin_1/FinStripe") as MeshInstance3D
            # Force a late component rejection after nose and seam succeed.
            if faction==-1:
                var right_material:Material=right.material_override
                right.material_override=null
                var invalid:=resources(actor)
                check(not Machined.apply(actor) and Machined.clean(actor) and resources(actor)==invalid,"late fin failure rolls back both nose layers")
                right.material_override=right_material
                check(resources(actor)==original,"exact original repaired")
            # Deliberately make the fin material unacceptable only to the
            # surface layer; geometry must roll back as a complete transaction.
            if faction==-1:
                var original_material:Material=right.material_override
                var left:=actor.get_node("Airframe/Fin_-1/FinStripe") as MeshInstance3D
                var original_left:Material=left.material_override
                var incompatible:=original_material.duplicate() as StandardMaterial3D
                incompatible.emission_enabled=true
                right.material_override=incompatible
                left.material_override=incompatible
                var late_invalid:=resources(actor)
                check(not Machined.apply(actor) and Machined.clean(actor) and resources(actor)==late_invalid,"late finish rejection restores complete geometry")
                right.material_override=original_material
                left.material_override=original_left
                check(resources(actor)==original,"original material recovered")
            if not Machined.apply(actor):
                check(false,"direct sculpture rejected")
                actor.free()
                continue
            var proof:=Machined.evidence(actor)
            check_machined(proof)
            var changed:=resources(actor)
            var allowed:Array[String]=["Airframe/NoseCap","Airframe/Fin_-1/FinStripe","Airframe/Fin_1/FinStripe"]
            check(changed.size()==original.size(),"no new nodes")
            for path in original:
                var a:Array=original[path]
                var b:Array=changed[path]
                var panel:bool=path in ["Airframe/Fin_-1/FinStripe","Airframe/Fin_1/FinStripe"]
                check((a[0]!=b[0])==allowed.has(path) and (a[1]!=b[1])==panel and a.slice(2)==b.slice(2),"only intended mesh/material resources "+str(path))
            var finish_bank:Dictionary=actor.get_meta(Machined.Finish.BANK)
            for entry in finish_bank["entries"]:
                var part:=actor.get_node(entry["path"]) as MeshInstance3D
                var old:Array=entry["mesh"].surface_get_arrays(0)
                var revised:Array=part.mesh.surface_get_arrays(0)
                for slot in range(Mesh.ARRAY_MAX):
                    if slot!=Mesh.ARRAY_TEX_UV:check(old[slot]==revised[slot],"exact non-UV geometry slot")
                check(part.mesh.get_faces()==entry["mesh"].get_faces() and part.mesh.get_aabb()==entry["mesh"].get_aabb(),"unchanged conformal geometry")
            check(not Machined.apply(actor) and resources(actor)==changed,"duplicate direct request rejected")
            if faction==-1:
                var valid_mesh:Mesh=right.mesh
                right.mesh=original["Airframe/Fin_1/FinStripe"][0]
                var corrupted:=resources(actor)
                check(not Machined.restore(actor) and resources(actor)==corrupted and actor.has_meta(Machined.BANK),"late corrupted resource prevents partial restore")
                right.mesh=valid_mesh
                check(resources(actor)==changed,"candidate recovered")
                check(not Sculpt.restore(actor) and not Sculpt.Profile.restore(actor) and resources(actor)==changed,"out of order restoration rejected")
            for stage in range(5):
                check(Art.pose(actor,"idle",0.0,stage) and not Machined.evidence(actor).is_empty(),"damage preserves sculpture")
            for action in ["move","attack","impact"]:
                check(Art.pose(actor,action,0.35,0) and not Machined.evidence(actor).is_empty(),"actions preserve all three resources")
            check(Art.pose(actor,"idle",0.0,0),"repair")
            check(Machined.restore(actor) and resources(actor)==original and Machined.clean(actor),"transaction restores exact original resources")
            check(not Machined.restore(actor),"duplicate restore")
            variants.append({"lod":lod,"faction":faction,"active":true,"proof":proof})
            actor.free()
    return variants

func _run()->void:
    root.size=Vector2i(1280,720)
    var folder:String=ProjectSettings.globalize_path(MACHINED_STUDIO_OUT)
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"output")
    var variants:=direct_matrix()
    check(variants.size()==27,"27 direct variants")
    var studio:=load("res://scenes/UnitArtStudioWeb.tscn").instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    studio.call("_studio_jump_category",0)
    var camera:=studio.get("camera") as Camera3D
    var common:=Vector2(camera.near,camera.far)
    check(studio.call("_a08_machined_key","mecanizado") and not studio.call("_a08_machined_key","satin") and not studio.call("_a08_machined_key",""),"explicit profile key")
    select_role(studio,"bomber")
    await process_frame
    mode_receipt(studio,"standard",13,0)
    check(not studio.call("_a08_set_machined_review",true),"standard rejects optional profile")
    var rows:Array[Dictionary]=[]
    var retired:Array[WeakRef]=[]
    var lifecycle:Array[Dictionary]=[]
    for layout in [Vector2i(1280,720),Vector2i(844,390)]:
        root.size=layout
        await process_frame
        await process_frame
        var suffix:String="desktop" if layout.x==1280 else "mobile"
        check(studio.call("_a08_set_review_mode","satin"),"normal satin")
        studio.call("_a08_look","general")
        studio.call("_studio_select_tab",1)
        var factions:=studio.get("faction_picker") as OptionButton
        for faction in range(8):
            factions.select(faction)
            factions.item_selected.emit(faction)
            await process_frame
            machined_receipt(studio,13,0,false)
            var original_digest:String=state_digest(studio)
            var original_transform:Transform3D=camera.global_transform
            var original_size:float=camera.size
            var key:String="%s_f%d"%[suffix,faction]
            await capture(studio,folder+"/satin_"+key+".png")
            retired.append(weakref(studio.get("model_root")))
            check(studio.call("_a08_set_machined_review",true),"actual profile opt-in")
            var selected:=machined_receipt(studio,13,0,true)
            var candidate_digest:String=state_digest(studio)
            var actor:=studio.get("model_root") as Node3D
            check(candidate_digest!=original_digest and actor.get_meta("a08_faction")==faction,"actual changed native model")
            check((studio.get("status_label") as Label).text.contains("FUSELAJE MECANIZADO"),"explicit candidate label")
            await capture(studio,folder+"/machined_"+key+".png")
            check(studio.call("_a08_set_machined_review",true) and studio.get("model_root")==actor and state_digest(studio)==candidate_digest,"idempotent opt-in")
            check(not studio.call("_a08_set_profile_review",true) and not studio.call("_a08_set_sculpt_review",true) and studio.get("model_root")==actor,"mutually exclusive comparison")
            for damage in range(1,5):
                studio.call("_studio_run_animation","damage_%d"%damage)
                machined_receipt(studio,13,damage,true)
                studio.call("_studio_run_animation","damage_0")
                machined_receipt(studio,13,0,true)
                check(studio.get("model_root")==actor and state_digest(studio)==candidate_digest,"same actor exact damage recovery")
            retired.append(weakref(actor))
            check(studio.call("_a08_set_machined_review",false),"opt-out")
            machined_receipt(studio,13,0,false)
            check(state_digest(studio)==original_digest and camera.global_transform.is_equal_approx(original_transform) and is_equal_approx(camera.size,original_size),"exact ordinary satin restored")
            await capture(studio,folder+"/restored_"+key+".png")
            rows.append({"layout":suffix,"faction":faction,"proof":selected["machined_airframe"]["proof"],"baseline":original_digest,"candidate":candidate_digest,"restored":state_digest(studio)})
        factions.select(0)
        factions.item_selected.emit(0)
        check(studio.call("_a08_set_machined_review",true),"prepare lifecycle")
        await native_pointer_contract(studio)
        machined_receipt(studio,13,0,true)
        for lod in [6,8]:
            studio.call("_studio_run_animation","a08_lod%d"%lod)
            machined_receipt(studio,lod,0,true)
            var requested_digest:String=state_digest(studio)
            check(studio.call("_a08_set_machined_review",false),"tactical opt-out")
            machined_receipt(studio,lod,0,false)
            check(state_digest(studio)==requested_digest,"tactical arrays and material state exact")
            check(studio.call("_a08_set_machined_review",true),"tactical opt-in only request")
            machined_receipt(studio,lod,0,true)
            check(state_digest(studio)==requested_digest,"no tactical mutation")
            lifecycle.append({"layout":suffix,"lod":lod,"digest":requested_digest})
        studio.call("_studio_run_animation","a08_lod13")
        machined_receipt(studio,13,0,true)
        check(studio.call("_a08_set_review_mode","dorsal") and not studio.get("_a08_machined_requested"),"different finish clears opt-in")
        check(studio.call("_a08_set_review_mode","satin") and studio.call("_a08_set_machined_review",true),"re-enter")
        select_role(studio,"line")
        await process_frame
        check(not studio.get("_a08_machined_requested") and not studio.call("_a08_set_machined_review",true),"wrong role rejects and clears")
        check((studio.call("_a08_entry_evidence") as Dictionary).is_empty(),"no A08 receipt on Guard")
        check(Vector2(camera.near,camera.far)==common,"shared camera restored")
        select_role(studio,"bomber")
        await process_frame
        mode_receipt(studio,"standard",13,0)
        check(studio.call("_a08_set_review_mode","satin") and studio.call("_a08_set_machined_review",true),"re-enter for category")
        studio.call("_studio_jump_category",1)
        await process_frame
        check(not studio.get("_a08_machined_requested") and (studio.call("_a08_entry_evidence") as Dictionary).is_empty(),"category clears profile")
        studio.call("_studio_jump_category",0)
        await process_frame
        select_role(studio,"bomber")
        await process_frame
        mode_receipt(studio,"standard",13,0)
    await process_frame
    var retained:int=0
    for ref in retired:
        if ref.get_ref()!=null:retained+=1
    check(rows.size()==16 and lifecycle.size()==4 and retired.size()==32 and retained==0,"full matrix and released actors")
    var file:=FileAccess.open(folder+"/receipt.json",FileAccess.WRITE)
    check(file!=null,"receipt")
    if file!=null:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"variants":variants,"lifecycle":lifecycle,"retired":retired.size(),"retained":retained,"failures":failures},"  "))
        file.close()
    studio.queue_free()
    await process_frame
    if failures==0:print("PASS A08 COMBINED MACHINED STUDIO: 16 faction-layout pairs and exact tactical isolation")
    quit(0 if failures==0 else 1)
