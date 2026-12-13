extends "res://tests/test_a08_twelve_native_studio.gd"
const Sculpt=preload("res://scripts/ui/A08CombinedAirframeSculpt.gd")
const Machined=preload("res://scripts/ui/A08MachinedAirframeReview.gd")
const Integral=preload("res://scripts/ui/A08IntegralAirframeReview.gd")
const IntegralDorsal=preload("res://scripts/ui/A08IntegralDorsalReview.gd")
const DORSAL_STUDIO_OUT:String="res://build/qa/a08-integral-dorsal-studio"

func integral_dorsal_receipt(studio:Control,lod:int,stage:int,requested:bool)->Dictionary:
    var r:Dictionary=studio.call("_a08_entry_evidence")
    var actor:=studio.get("model_root") as Node3D
    var active:bool=requested and lod==13
    check(r.get("review")=="satin" and r.get("lod")==lod and r.get("stage")==stage and r.get("transparent")==0,"native sculpt state")
    check(Stack.level(actor)==(6 if lod==13 else 0) and actor.has_meta(IntegralDorsal.BANK)==active,"actual combined layer")
    check(r.has("integral_dorsal")==requested and not r.has("rounded_profile") and not r.has("combined_sculpt") and not r.has("machined_airframe") and not r.has("integral_airframe"),"independent receipts")
    if requested:
        var entry:Dictionary=r.get("integral_dorsal",{})
        check(entry.get("requested")==true and entry.get("active")==active,"requested versus active")
        var proof:Dictionary=entry.get("proof",{})
        if active:
            check(proof==IntegralDorsal.evidence(actor),"live exact composition proof")
            check_dorsal(proof)
            if stage==0:check(r.get("triangles")==6500 and r.get("visible_meshes")==128,"exact combined inventory")
        else:check(proof.is_empty() and IntegralDorsal.clean(actor),"no tactical sculpture")
    else:
        satin_receipt(studio,lod,stage)
        check(IntegralDorsal.clean(actor),"ordinary actor contains no experimental banks")
    var controls:Dictionary=studio.call("_a08_web_controls_snapshot")
    var state:Dictionary=controls.get("state",{})
    check(state.has("integral_dorsal_requested")==requested and not state.has("rounded_profile_requested") and not state.has("combined_sculpt_requested") and not state.has("machined_airframe_requested") and not state.has("integral_airframe_requested"),"control receipt isolation")
    if requested:check(state.get("integral_dorsal_active")==active,"live control receipt")
    check_clip_geometry(studio)
    return r

func check_dorsal(proof:Dictionary)->void:
    check(proof.get("triangles_added")==744 and proof.get("mesh_delta")==0 and proof.get("material_delta")==2 and proof.get("texture_delta")==6 and proof.get("decoded_texture_bytes_added")==524296,"exact six-layer budget")
    var spine:Dictionary=proof.get("dorsal",{})
    check(spine.get("path")=="Airframe/DorsalSpine" and spine.get("triangles")==128 and spine.get("uv_count")==384 and spine.get("opaque")==true and spine.get("shared_original",0)>0,"actual original spine")
    check(spine.get("mesh_delta")==0 and spine.get("triangle_delta")==0 and spine.get("material_delta")==1 and spine.get("texture_delta")==2 and spine.get("size",[])==[64,256] and spine.get("decoded_texture_bytes")==174776,"exact spine finish")
    check_integral(proof.get("integral",{}))

func check_integral(proof:Dictionary)->void:
    check(proof.get("triangles_added")==744 and proof.get("mesh_delta")==0 and proof.get("material_delta")==1 and proof.get("texture_delta")==4 and proof.get("decoded_texture_bytes_added")==349520,"exact aggregate budget")
    var machined:Dictionary=proof.get("machined",{})
    var optical:Dictionary=proof.get("optical",{})
    check(machined.get("triangles_added")==744 and machined.get("decoded_texture_bytes_added")==174760,"certified machined budget")
    check(optical.get("path")=="Airframe/OpaqueCanopy" and optical.get("triangles")==224 and optical.get("uv_count")==672 and optical.get("opaque")==true and optical.get("triangle_delta")==0 and optical.get("mesh_delta")==0 and optical.get("material_delta")==0 and optical.get("texture_delta")==2 and optical.get("decoded_texture_bytes")==174760,"exact canopy proof")
    var geometry:Dictionary=machined.get("sculpt",{})
    var finish:Dictionary=machined.get("finish",{})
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
                check(not IntegralDorsal.apply(actor) and IntegralDorsal.clean(actor) and resources(actor)==original,"direct tactical rejection")
                variants.append({"lod":lod,"faction":faction,"active":false})
                actor.free()
                continue
            var right:=actor.get_node("Airframe/Fin_1/FinStripe") as MeshInstance3D
            # Force a late component rejection after nose and seam succeed.
            if faction==-1:
                var right_material:Material=right.material_override
                right.material_override=null
                var invalid:=resources(actor)
                check(not IntegralDorsal.apply(actor) and IntegralDorsal.clean(actor) and resources(actor)==invalid,"late fin failure rolls back both nose layers")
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
                check(not IntegralDorsal.apply(actor) and IntegralDorsal.clean(actor) and resources(actor)==late_invalid,"late finish rejection restores complete geometry")
                right.material_override=original_material
                left.material_override=original_left
                check(resources(actor)==original,"original material recovered")
            if faction==-1:
                var canopy:=actor.get_node("Airframe/OpaqueCanopy") as MeshInstance3D
                var old_mat:Material=canopy.material_override
                var incompatible:=old_mat.duplicate() as StandardMaterial3D
                incompatible.emission_enabled=true
                canopy.material_override=incompatible
                var invalid_optical:=resources(actor)
                check(not IntegralDorsal.apply(actor) and IntegralDorsal.clean(actor) and resources(actor)==invalid_optical,"fifth-layer failure rolls back all previous layers")
                canopy.material_override=old_mat
                check(resources(actor)==original,"exact canopy restored")
            if faction==-1:
                var spine:=actor.get_node("Airframe/DorsalSpine") as MeshInstance3D
                var original_spine:Material=spine.material_override
                var incompatible:=original_spine.duplicate() as StandardMaterial3D
                incompatible.emission_enabled=true
                spine.material_override=incompatible
                var invalid_spine:=resources(actor)
                check(not IntegralDorsal.apply(actor) and IntegralDorsal.clean(actor) and resources(actor)==invalid_spine,"sixth-layer failure rolls back all five prior layers")
                spine.material_override=original_spine
                check(resources(actor)==original,"exact spine recovered")
            if not IntegralDorsal.apply(actor):
                check(false,"direct sculpture rejected")
                actor.free()
                continue
            var proof:=IntegralDorsal.evidence(actor)
            check_dorsal(proof)
            var changed:=resources(actor)
            var allowed:Array[String]=["Airframe/NoseCap","Airframe/Fin_-1/FinStripe","Airframe/Fin_1/FinStripe","Airframe/OpaqueCanopy","Airframe/DorsalSpine"]
            check(changed.size()==original.size(),"no new nodes")
            for path in original:
                var a:Array=original[path]
                var b:Array=changed[path]
                var panel:bool=path in ["Airframe/Fin_-1/FinStripe","Airframe/Fin_1/FinStripe","Airframe/OpaqueCanopy","Airframe/DorsalSpine"]
                check((a[0]!=b[0])==allowed.has(path) and (a[1]!=b[1])==panel and a.slice(2)==b.slice(2),"only intended mesh/material resources "+str(path))
            var finish_bank:Dictionary=actor.get_meta(Machined.Finish.BANK)
            for entry in finish_bank["entries"]:
                var part:=actor.get_node(entry["path"]) as MeshInstance3D
                var old:Array=entry["mesh"].surface_get_arrays(0)
                var revised:Array=part.mesh.surface_get_arrays(0)
                for slot in range(Mesh.ARRAY_MAX):
                    if slot!=Mesh.ARRAY_TEX_UV:check(old[slot]==revised[slot],"exact non-UV geometry slot")
                check(part.mesh.get_faces()==entry["mesh"].get_faces() and part.mesh.get_aabb()==entry["mesh"].get_aabb(),"unchanged conformal geometry")
            var canopy:=actor.get_node("Airframe/OpaqueCanopy") as MeshInstance3D
            var original_canopy:Mesh=original["Airframe/OpaqueCanopy"][0]
            var canopy_arrays:Array=original_canopy.surface_get_arrays(0)
            var coated_arrays:Array=canopy.mesh.surface_get_arrays(0)
            for slot in range(Mesh.ARRAY_MAX):
                if slot!=Mesh.ARRAY_TEX_UV:check(canopy_arrays[slot]==coated_arrays[slot],"exact optical geometry")
            var spine:=actor.get_node("Airframe/DorsalSpine") as MeshInstance3D
            var old_spine:Mesh=original["Airframe/DorsalSpine"][0]
            var old_arrays:Array=old_spine.surface_get_arrays(0)
            var new_arrays:Array=spine.mesh.surface_get_arrays(0)
            for slot in range(Mesh.ARRAY_MAX):
                if slot!=Mesh.ARRAY_TEX_UV:check(old_arrays[slot]==new_arrays[slot],"exact original spine support")
            check(not IntegralDorsal.apply(actor) and resources(actor)==changed,"duplicate direct request rejected")
            if faction==-1:
                var valid_mesh:Mesh=right.mesh
                right.mesh=original["Airframe/Fin_1/FinStripe"][0]
                var corrupted:=resources(actor)
                check(not IntegralDorsal.restore(actor) and resources(actor)==corrupted and actor.has_meta(IntegralDorsal.BANK),"late corrupted resource prevents partial restore")
                right.mesh=valid_mesh
                check(resources(actor)==changed,"candidate recovered")
                check(not Sculpt.restore(actor) and not Sculpt.Profile.restore(actor) and not Integral.restore(actor) and not IntegralDorsal.Spine.restore(actor) and resources(actor)==changed,"out of order geometry restoration rejected")
                var live_spine:Material=spine.material_override
                spine.material_override=original["Airframe/DorsalSpine"][1]
                var stale:=resources(actor)
                check(not IntegralDorsal.restore(actor) and resources(actor)==stale,"stale dorsal material prevents any restoration")
                spine.material_override=live_spine
                var bank:Dictionary=actor.get_meta(IntegralDorsal.Spine.BANK)
                var saved:Mesh=bank["mesh"]
                bank["mesh"]=null
                actor.set_meta(IntegralDorsal.Spine.BANK,bank)
                check(not IntegralDorsal.restore(actor) and resources(actor)==changed,"missing original prevents partial restore")
                bank["mesh"]=saved
                actor.set_meta(IntegralDorsal.Spine.BANK,bank)
            for stage in range(5):
                check(Art.pose(actor,"idle",0.0,stage) and not IntegralDorsal.evidence(actor).is_empty(),"damage preserves sculpture")
            for action in ["move","attack","impact"]:
                check(Art.pose(actor,action,0.35,0) and not IntegralDorsal.evidence(actor).is_empty(),"actions preserve all three resources")
            check(Art.pose(actor,"idle",0.0,0),"repair")
            check(IntegralDorsal.restore(actor) and resources(actor)==original and IntegralDorsal.clean(actor),"transaction restores exact original resources")
            check(not IntegralDorsal.restore(actor),"duplicate restore")
            variants.append({"lod":lod,"faction":faction,"active":true,"proof":proof})
            actor.free()
    return variants

func _run()->void:
    root.size=Vector2i(1280,720)
    var folder:String=ProjectSettings.globalize_path(DORSAL_STUDIO_OUT)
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
    check(studio.call("_a08_integral_dorsal_key","integral-dorsal") and not studio.call("_a08_integral_dorsal_key","satin") and not studio.call("_a08_integral_dorsal_key",""),"explicit profile key")
    select_role(studio,"bomber")
    await process_frame
    mode_receipt(studio,"standard",13,0)
    check(not studio.call("_a08_set_integral_dorsal_review",true),"standard rejects optional profile")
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
            integral_dorsal_receipt(studio,13,0,false)
            var original_digest:String=state_digest(studio)
            var original_transform:Transform3D=camera.global_transform
            var original_size:float=camera.size
            var key:String="%s_f%d"%[suffix,faction]
            await capture(studio,folder+"/satin_"+key+".png")
            retired.append(weakref(studio.get("model_root")))
            check(studio.call("_a08_set_integral_dorsal_review",true),"actual profile opt-in")
            var selected:=integral_dorsal_receipt(studio,13,0,true)
            var candidate_digest:String=state_digest(studio)
            var actor:=studio.get("model_root") as Node3D
            check(candidate_digest!=original_digest and actor.get_meta("a08_faction")==faction,"actual changed native model")
            check((studio.get("status_label") as Label).text.contains("INTEGRAL DORSAL"),"explicit candidate label")
            await capture(studio,folder+"/dorsal_"+key+".png")
            check(studio.call("_a08_set_integral_dorsal_review",true) and studio.get("model_root")==actor and state_digest(studio)==candidate_digest,"idempotent opt-in")
            check(not studio.call("_a08_set_profile_review",true) and not studio.call("_a08_set_sculpt_review",true) and not studio.call("_a08_set_machined_review",true) and not studio.call("_a08_set_integral_review",true) and studio.get("model_root")==actor,"mutually exclusive comparison")
            for damage in range(1,5):
                studio.call("_studio_run_animation","damage_%d"%damage)
                integral_dorsal_receipt(studio,13,damage,true)
                studio.call("_studio_run_animation","damage_0")
                integral_dorsal_receipt(studio,13,0,true)
                check(studio.get("model_root")==actor and state_digest(studio)==candidate_digest,"same actor exact damage recovery")
            retired.append(weakref(actor))
            check(studio.call("_a08_set_integral_dorsal_review",false),"opt-out")
            integral_dorsal_receipt(studio,13,0,false)
            check(state_digest(studio)==original_digest and camera.global_transform.is_equal_approx(original_transform) and is_equal_approx(camera.size,original_size),"exact ordinary satin restored")
            await capture(studio,folder+"/restored_"+key+".png")
            rows.append({"layout":suffix,"faction":faction,"proof":selected["integral_dorsal"]["proof"],"baseline":original_digest,"candidate":candidate_digest,"restored":state_digest(studio)})
        factions.select(0)
        factions.item_selected.emit(0)
        check(studio.call("_a08_set_integral_dorsal_review",true),"prepare lifecycle")
        await native_pointer_contract(studio)
        integral_dorsal_receipt(studio,13,0,true)
        for lod in [6,8]:
            studio.call("_studio_run_animation","a08_lod%d"%lod)
            integral_dorsal_receipt(studio,lod,0,true)
            var requested_digest:String=state_digest(studio)
            check(studio.call("_a08_set_integral_dorsal_review",false),"tactical opt-out")
            integral_dorsal_receipt(studio,lod,0,false)
            check(state_digest(studio)==requested_digest,"tactical arrays and material state exact")
            check(studio.call("_a08_set_integral_dorsal_review",true),"tactical opt-in only request")
            integral_dorsal_receipt(studio,lod,0,true)
            check(state_digest(studio)==requested_digest,"no tactical mutation")
            lifecycle.append({"layout":suffix,"lod":lod,"digest":requested_digest})
        studio.call("_studio_run_animation","a08_lod13")
        integral_dorsal_receipt(studio,13,0,true)
        check(studio.call("_a08_set_review_mode","dorsal") and not studio.get("_a08_integral_dorsal_requested"),"different finish clears opt-in")
        check(studio.call("_a08_set_review_mode","satin") and studio.call("_a08_set_integral_dorsal_review",true),"re-enter")
        select_role(studio,"line")
        await process_frame
        check(not studio.get("_a08_integral_dorsal_requested") and not studio.call("_a08_set_integral_dorsal_review",true),"wrong role rejects and clears")
        check((studio.call("_a08_entry_evidence") as Dictionary).is_empty(),"no A08 receipt on Guard")
        check(Vector2(camera.near,camera.far)==common,"shared camera restored")
        select_role(studio,"bomber")
        await process_frame
        mode_receipt(studio,"standard",13,0)
        check(studio.call("_a08_set_review_mode","satin") and studio.call("_a08_set_integral_dorsal_review",true),"re-enter for category")
        studio.call("_studio_jump_category",1)
        await process_frame
        check(not studio.get("_a08_integral_dorsal_requested") and (studio.call("_a08_entry_evidence") as Dictionary).is_empty(),"category clears profile")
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
    if failures==0:print("PASS A08 INTEGRAL DORSAL STUDIO: 16 faction-layout pairs and exact tactical isolation")
    quit(0 if failures==0 else 1)
