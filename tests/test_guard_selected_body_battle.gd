extends "res://tests/test_guard_face_battle.gd"
const Body=preload("res://scripts/ui/InfantryGuardBodyPreset.gd")
const BODY_OUT="res://build/qa/guard-selected-body-battle"
const ReviewView=preload("res://scripts/ui/Battle3DMapView.gd")

func _body_map_frame(view:SubViewport,label:String)->PackedByteArray:
    for i in range(2):
        await process_frame
        await RenderingServer.frame_post_draw
    var image:Image=view.get_texture().get_image()
    if image==null or image.is_empty():return PackedByteArray()
    image.convert(Image.FORMAT_RGBA8)
    check(image.get_size()==Vector2i(640,400) and image.save_png(BODY_OUT+"/"+label+".png")==OK,"actual map capture "+label)
    return image.get_data()

# Compare actual render mesh arrays, materials and rig transforms across the
# two public factory builds after restoration, not their process-local RIDs.
func _body_restored_structure(a:Node3D,b:Node3D)->Dictionary:
    var left:Dictionary=_snapshot(a)
    var right:Dictionary=_snapshot(b)
    var differences:Array[String]=[]
    for path in left:
        if not right.has(path) or left[path]!=right[path]:
            differences.append(str(path))
    for path in right:
        if not left.has(path):differences.append(str(path))
    differences.sort()
    var ground_equal:bool=a.get_meta("tarvoka_infantry_ground_contact",false)==true and b.get_meta("tarvoka_infantry_ground_contact",false)==true and a.has_meta("tarvoka_infantry_ground_offset") and b.has_meta("tarvoka_infantry_ground_offset") and a.get_meta("tarvoka_infantry_ground_offset")==b.get_meta("tarvoka_infantry_ground_offset")
    return {"root_equal":a.global_transform==b.global_transform,"ground_equal":ground_equal,"node_differences":differences,"root_position_delta":str(a.global_position-b.global_position)}

func _body_public_map()->Dictionary:
    var state:Dictionary=Context.make_state(0,Biomes.TEMPERATE)
    state["units"]=[Roles.make_unit("guard_art",0,Vector2i(3,3),"line")]
    for y in range(2,5):
        for x in range(2,5):state["terrain"][y][x]="plain"
    state["visual_factions"]={"0":Style.FACTIONS[5]["key"],"1":Style.FACTIONS[0]["key"]}
    var saved:Dictionary=state.duplicate(true)
    var baseline:Node3D=Battle.build(state,"guard_art",0,true,true,true,true,true)
    var candidate:Node3D=Battle.build(state,"guard_art",0,true,true,true,true,true,true)
    if baseline==null or candidate==null:
        check(false,"public selected body map build")
        if baseline!=null:baseline.free()
        if candidate!=null:candidate.free()
        return {}
    var view:=SubViewport.new()
    view.size=Vector2i(640,400)
    view.own_world_3d=true
    view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    root.add_child(view)
    var world:=WorldEnvironment.new()
    var env:=Environment.new()
    env.background_mode=Environment.BG_COLOR
    env.background_color=Color("#263f50")
    env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color=Color("#dce8ef")
    env.ambient_light_energy=.55
    world.environment=env
    view.add_child(world)
    var light:=DirectionalLight3D.new()
    light.rotation_degrees=Vector3(-56,-36,0)
    light.light_energy=1.0
    view.add_child(light)
    var camera:=Camera3D.new()
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.size=4.2
    view.add_child(camera)
    var focus:Vector3=Battle.world_at(Vector2i(3,3))+Vector3(0,1,0)
    camera.position=focus+Vector3(2,2.5,-5)
    camera.look_at(focus)
    camera.current=true
    view.add_child(baseline)
    view.add_child(candidate)
    var a:Node3D=baseline.get_node_or_null("Unidad3D_guard_art") as Node3D
    var b:Node3D=candidate.get_node_or_null("Unidad3D_guard_art") as Node3D
    if a==null or b==null:
        check(false,"actual public selected Guard");view.free();return {}
    check(Body.mask(a)==0 and Body.mask(b)==Body.FULL and _geometry(b)==Vector2i(68,5720),"public factory forwards selected option")
    candidate.hide()
    var rect_a:Rect2i=_project_actor(a,camera,view.size)
    var before:PackedByteArray=await _body_map_frame(view,"map_face")
    var baseline_idle:PackedByteArray=await _body_map_frame(view,"map_face_repeated")
    baseline.hide()
    candidate.show()
    var rect_b:Rect2i=_project_actor(b,camera,view.size)
    var after:PackedByteArray=await _body_map_frame(view,"map_body")
    var proof:Dictionary=_map_raster(before,after,view.size,rect_a.merge(rect_b))
    check(_map_gate(proof),"localized map raster "+str(proof))
    check(Body.toggle(b) and Body.mask(b)==0,"public map restore")
    var restored:PackedByteArray=await _body_map_frame(view,"map_restored")
    check(before==restored and not restored.is_empty(),"public map exact RGBA restoration")
    check(state==saved,"public map state read-only")
    proof["exact_restore"]=before==restored and not restored.is_empty()
    # Separate a cross-build discrepancy from reversibility in one live scene.
    # The independent baseline gate above remains mandatory.
    proof["cross_build_restore_delta"]=_map_raster(before,restored,view.size,rect_a.merge(rect_b))
    proof["baseline_transform"]=str(a.transform)
    proof["candidate_transform"]=str(b.transform)
    var structure:Dictionary=_body_restored_structure(a,b)
    proof["restored_structure"]=structure
    check(structure["root_equal"] and structure["ground_equal"] and structure["node_differences"].is_empty(),"public map restored structural equivalence "+str(structure))
    check(Body.toggle(b) and Body.mask(b)==Body.FULL,"same scene reactivation")
    var again:PackedByteArray=await _body_map_frame(view,"map_body_reactivated")
    check(Body.toggle(b) and Body.mask(b)==0,"same scene second restoration")
    var restored_again:PackedByteArray=await _body_map_frame(view,"map_restored_again")
    proof["same_scene_exact"]=restored==restored_again and not restored_again.is_empty()
    proof["same_scene_body_exact"]=after==again and not again.is_empty()
    check(proof["same_scene_exact"] and proof["same_scene_body_exact"],"same scene exact raster replay")
    # The public owner path releases the bank, unlike the direct warm
    # comparison above. Validate a genuinely cold allocation on the same
    # actor. Keep independent baseline replays to detect renderer drift.
    check(Body.toggle(b) and Body.mask(b)==Body.FULL,"restore warm owner before public clear")
    var cleared:Dictionary=Battle.sync_selected_guard_body(candidate,"",0)
    check(cleared.get("accepted")==true and cleared.get("active")=="" and Body.mask(b)==0,"public cold clear")
    for key in Body.BANKS:check(not b.has_meta(key),"public cold bank removed")
    var cold_base:PackedByteArray=await _body_map_frame(view,"map_public_cleared")
    var reactivated:Dictionary=Battle.sync_selected_guard_body(candidate,"guard_art",0)
    check(reactivated.get("accepted")==true and reactivated.get("active")=="guard_art" and Body.mask(b)==Body.FULL,"public cold activation")
    var cold_body:PackedByteArray=await _body_map_frame(view,"map_public_reactivated")
    candidate.hide()
    baseline.show()
    var baseline_return:PackedByteArray=await _body_map_frame(view,"map_face_returned")
    var region:Rect2i=rect_a.merge(rect_b)
    proof["diagnostic_replay"]={"baseline_idle":_map_raster(before,baseline_idle,view.size,region),"baseline_return":_map_raster(before,baseline_return,view.size,region),"public_clear":_map_raster(restored,cold_base,view.size,region),"public_reactivate":_map_raster(after,cold_body,view.size,region)}
    for key in proof["diagnostic_replay"]:
        var delta:Dictionary=proof["diagnostic_replay"][key]
        check(not delta.is_empty() and delta.get("changed_pixels",-1)==0,"exact diagnostic replay "+str(key)+" "+str(delta))
    view.free()
    return proof

func _body_detached_view()->bool:
    var state:Dictionary=Context.make_state(0,Biomes.TEMPERATE)
    state["units"]=[Roles.make_unit("qa_first",0,Vector2i(3,3),"line"),Roles.make_unit("qa_second",0,Vector2i(4,3),"line"),Roles.make_unit("qa_enemy",1,Vector2i(3,4),"line")]
    for y in range(2,5):
        for x in range(2,6):state["terrain"][y][x]="plain"
    var saved:Dictionary=state.duplicate(true)
    var view:Control=ReviewView.new()
    root.add_child(view)
    await process_frame
    if not view.open_from_state(state,"qa_first",0,false,true):
        check(false,"open detached full body review");view.free();return false
    var scene:Node3D=view._scene
    var a:Node3D=scene.get_node_or_null("Unidad3D_qa_first") as Node3D
    var b:Node3D=scene.get_node_or_null("Unidad3D_qa_second") as Node3D
    if a==null or b==null:
        check(false,"real detached public actors");view.free();return false
    var start:int=failures
    check(Body.mask(a)==Body.FULL and Body.mask(b)==0 and view.guard_body_review_receipt().get("active")=="qa_first","initial detached selection")
    var original:WeakRef=weakref(scene)
    check(view.inspect_cell(Vector2i(4,3),false),"detached cell selection")
    check(view._scene==scene and Body.mask(a)==0 and Body.mask(b)==Body.FULL and view.guard_body_review_receipt().get("active")=="qa_second","same scene transfer through real view")
    for key in Body.BANKS:check(not a.has_meta(key),"view old bank released")
    check(state==saved,"view read-only")
    check(not view.open_from_state({"terrain":[]},"",0,false,false) and view._scene==scene and view.guard_body_review_receipt().get("active")=="qa_second","invalid open preserves review")
    check(not view.inspect_cell(Vector2i(-1,-1),false) and Body.mask(b)==Body.FULL,"invalid cell preserves active actor")
    var hint:String=view._selected_hint_unit_id
    var tracked:Array[WeakRef]=[]
    var ids:Dictionary={}
    for item in Body.part_evidence(b).get("parts",[]):
        var part:MeshInstance3D=b.find_child(item["name"],true,false) as MeshInstance3D
        var mat:StandardMaterial3D=part.material_override as StandardMaterial3D
        for tex in [mat.albedo_texture,mat.roughness_texture,mat.normal_texture]:
            if tex!=null and not ids.has(tex.get_instance_id()):
                ids[tex.get_instance_id()]=true
                tracked.append(weakref(tex))
    check(tracked.size()==39,"detached active texture inventory")
    check(view.inspect_cell(Vector2i(2,3),false) and view._scene==scene and Body.mask(a)==0 and Body.mask(b)==0 and view.guard_body_review_receipt().get("accepted")==true and view.guard_body_review_receipt().get("active")=="","empty inspection retires full body")
    check(view._selected_hint_unit_id==hint,"empty art inspection preserves range hint")
    for key in Body.BANKS:check(not b.has_meta(key),"empty inspection removes old bank")
    await process_frame
    await process_frame
    for ref in tracked:check(ref.get_ref()==null,"empty inspection releases old texture")
    view._refresh_ranges()
    check(Body.mask(b)==0 and view.guard_body_review_receipt().get("active")=="","range refresh does not reactivate stale hint")
    check(view.inspect_cell(Vector2i(3,3),false) and Body.mask(a)==Body.FULL,"friendly reselect after empty")
    check(view.inspect_cell(Vector2i(3,4),false) and Body.mask(a)==0 and Body.mask(b)==0 and view.guard_body_review_receipt().get("active")=="","enemy inspection retires friendly owner")
    var enemy:Node3D=scene.get_node_or_null("Unidad3D_qa_enemy") as Node3D
    check(enemy!=null and Body.mask(enemy)==0,"public enemy stays unmodified")
    for key in Body.BANKS:check(not a.has_meta(key),"enemy inspection removes old bank")
    check(state==saved,"detached inspection read-only through empty and enemy cells")
    check(view.open_from_state(state,"qa_first",0,false),"default normal view")
    check(original.get_ref()==null and view.guard_body_review_receipt().is_empty(),"normal rebuild releases opt-in scene")
    var normal:Node3D=view._scene.get_node_or_null("Unidad3D_qa_first") as Node3D
    check(normal!=null and Body.mask(normal)==0 and not normal.has_meta(Body.FLAG),"normal path unchanged")
    view.close_view(false)
    check(view.guard_body_review_receipt().is_empty(),"closed review reset")
    view.free()
    return failures==start

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(BODY_OUT))==OK,"output")
    var fixture:Dictionary=_fixture()
    var saved:Dictionary=fixture.duplicate(true)
    var state:Dictionary=fixture["state"]
    var cells:Dictionary=fixture["cells"]
    var baseline:=Node3D.new()
    var candidate:=Node3D.new()
    root.add_child(baseline)
    root.add_child(candidate)
    var old:Dictionary=Battle._make_units(baseline,state,cells,"guard_0",0,true,true,true,true,true,true)
    var report:Dictionary=Battle._make_units(candidate,state,cells,"guard_0",0,true,true,true,true,true,true,true)
    check(report["guard_selected_body_count"]==1 and report["guard_selected_body_rejected"]==0 and old["guard_selected_body_count"]==0,"explicit selected-only finish")
    check(report["detailed"]==old["detailed"] and report["visible"]==old["visible"] and report["hidden_enemies"]==old["hidden_enemies"],"same detail cap and fog")
    check(not candidate.has_node("Unidad3D_hidden") and not candidate.has_node("Unidad3D_dead"),"hidden dead excluded")
    var actor:Node3D=candidate.get_node("Unidad3D_guard_0") as Node3D
    var prior:Node3D=baseline.get_node("Unidad3D_guard_0") as Node3D
    check(Body.mask(actor)==Body.FULL and Body.mask(prior)==0,"selected full and legacy baseline")
    var inventory:Dictionary=Body.part_evidence(actor)
    check(inventory.get("unique_textures")==39 and inventory.get("parts",[]).size()==29,"one full texture inventory")
    check(_geometry(actor)==Vector2i(68,5720) and _ground(actor,cells) and _contact(actor),"selected geometry and contact")
    for i in range(1,9):
        var a:Node3D=baseline.get_node("Unidad3D_guard_%d"%i) as Node3D
        var b:Node3D=candidate.get_node("Unidad3D_guard_%d"%i) as Node3D
        check(Body.mask(b)==0 and _geometry(a)==_geometry(b),"unselected unchanged "+str(i))
        check(_snapshot(a)==_snapshot(b),"unselected exact resources "+str(i))
    # Verify selected actor can restore after the battle factory has shared
    # base geometry. Banks must not point at pre-sharing resources.
    check(Body.toggle(actor) and Body.mask(actor)==0 and _geometry(actor)==_geometry(prior),"restore after sharing")
    check(_snapshot(actor)==_snapshot(prior),"exact previous tactical appearance")
    check(Body.toggle(actor) and Body.mask(actor)==Body.FULL,"warm selected activation")
    check(Body.part_evidence(actor)==inventory,"warm identities")
    # Switching releases the old cold bank, not just its visible materials.
    # Track actual texture weak references, not a predicted memory figure.
    var refs:Array[WeakRef]=[]
    var seen:Dictionary={}
    for item in inventory.get("parts",[]):
        var part:MeshInstance3D=actor.find_child(item["name"],true,false) as MeshInstance3D
        var mat:StandardMaterial3D=part.material_override as StandardMaterial3D
        for tex in [mat.albedo_texture,mat.roughness_texture,mat.normal_texture]:
            if tex!=null and not seen.has(tex.get_instance_id()):
                seen[tex.get_instance_id()]=true
                refs.append(weakref(tex))
    check(refs.size()==39,"track real texture lifetime")
    var same:Dictionary=Battle.sync_selected_guard_body(candidate,"guard_0",0)
    check(same.get("accepted")==true and Body.part_evidence(actor)==inventory,"same selection does not allocate")
    check(Body.cold_owner_bank_shape(actor),"valid cold owner structure")
    # Each missing bank must fail the same-owner fast path without altering
    # the actor, the current pose or any other layer. Restore only the
    # deliberately damaged fixture before testing the next bank.
    for key in Body.BANKS:
        var saved_bank:Variant=actor.get_meta(key)
        actor.remove_meta(key)
        var bad:Dictionary=Battle.sync_selected_guard_body(candidate,"guard_0",0)
        check(bad.get("accepted")==false and bad.get("reason")=="owner_bank_invalid" and bad.get("active")=="guard_0" and not actor.has_meta(key) and Body.part_evidence(actor)==inventory,"missing bank rejected without allocation "+key)
        actor.set_meta(key,saved_bank)
    var saved_owner:Variant=actor.get_meta(Body.FLAG)
    actor.set_meta(Body.FLAG,{"actor":actor.get_instance_id()+1,"mask":0})
    var bad_owner:Dictionary=Battle.sync_selected_guard_body(candidate,"guard_0",0)
    check(bad_owner.get("accepted")==false and bad_owner.get("reason")=="owner_bank_invalid" and Body.part_evidence(actor)==inventory,"wrong owner receipt rejected")
    actor.set_meta(Body.FLAG,saved_owner)
    check(Battle.sync_selected_guard_body(candidate,"guard_0",0).get("accepted")==true and Body.part_evidence(actor)==inventory,"same valid owner resumes without rebuild")
    # Exercise both actual model rigs in identical visual actions. The
    # subsequent cold-bank retirement must keep the current pose and damage.
    var soldier:Node3D=actor.find_child("Infanteria_3D",true,false) as Node3D
    check(is_instance_valid(soldier),"actual soldier rig")
    for model in [actor,prior]:
        check(Family.set_damage(model,2) and Models.pose_model("line",model,"hit_bullet",.5),"nonlethal impact")
        var rig:Node3D=model.find_child("Infanteria_3D",true,false) as Node3D
        check(absf(rig.rotation_degrees.z)>5.0 and Family.damage_stage(model)==2,"transient hit roll")
        check(Models.pose_model("line",model,"move",.375) and absf(rig.rotation_degrees.z)<.001 and Family.damage_stage(model)==2,"move clears impact roll without healing")
        check(Models.pose_model("line",model,"damage",1.0) and Family.damage_stage(model)==4 and is_equal_approx(rig.rotation_degrees.z,-74.0) and is_equal_approx(rig.position.y,-.22),"same-frame destruction")
        check(Models.pose_model("line",model,"idle",0.0) and is_equal_approx(rig.rotation_degrees.z,-74.0),"destroyed state remains fallen")
        # Reset only this test fixture for a living mid-action transfer.
        check(Family.set_damage(model,2) and Models.pose_model("line",model,"attack",.375) and absf(rig.rotation_degrees.z)<.001,"living fixture resumes exact attack")
    var attack_pose:Transform3D=soldier.transform
    var damage_before:int=Family.damage_stage(actor)
    # Negative control: corrupted active bank must block the next allocation.
    var bank:Variant=actor.get_meta(Body.Toe.BANK)
    actor.set_meta(Body.Toe.BANK,{"rows":[]})
    var bad_same:Dictionary=Battle.sync_selected_guard_body(candidate,"guard_0",0)
    check(bad_same.get("accepted")==false and bad_same.get("reason")=="owner_bank_invalid" and Body.mask(actor)==Body.FULL,"malformed same-owner bank rejected")
    var rejected:Dictionary=Battle.sync_selected_guard_body(candidate,"guard_2",0)
    var next:Node3D=candidate.get_node("Unidad3D_guard_2") as Node3D
    check(rejected.get("accepted")==false and rejected.get("active")=="guard_0" and Body.mask(next)==0 and Body.mask(actor)==Body.FULL,"fail closed on retirement")
    actor.set_meta(Body.Toe.BANK,bank)
    bank=null
    var transferred:Dictionary=Battle.sync_selected_guard_body(candidate,"guard_2",0)
    check(transferred.get("accepted")==true and transferred.get("active")=="guard_2" and Body.mask(actor)==0 and Body.mask(next)==Body.FULL,"transfer selected finish")
    var soldier_pose_verified:bool=_snapshot(actor)==_snapshot(prior) and soldier.transform==attack_pose and Family.damage_stage(actor)==damage_before
    check(soldier_pose_verified,"retirement preserves live animation and damage")
    for key in Body.BANKS:check(not actor.has_meta(key),"retired bank removed")
    await process_frame
    await process_frame
    var retained:int=0
    for ref in refs:
        if ref.get_ref()!=null:retained+=1
    check(retained==0,"old selected texture resources retired")
    var clear:Dictionary=Battle.sync_selected_guard_body(candidate,"guard_1",0)
    check(clear.get("accepted")==true and clear.get("active")=="" and Body.mask(next)==0,"enemy selection cannot allocate")
    for key in Body.BANKS:check(not next.has_meta(key),"cleared bank removed")
    # A public root hidden by a visual transition is not a new target.
    next.hide()
    var hidden_target:Dictionary=Battle.sync_selected_guard_body(candidate,"guard_2",0)
    check(hidden_target.get("accepted")==true and hidden_target.get("active")=="" and Body.mask(next)==0,"hidden root cannot allocate")
    next.show()
    check(Battle.sync_selected_guard_body(candidate,"guard_0",0).get("active")=="guard_0","allocate before deferred removal")
    var retiring:WeakRef=weakref(actor)
    actor.queue_free()
    var deferred:Dictionary=Battle.sync_selected_guard_body(candidate,"guard_2",0)
    var deferred_safe:bool=deferred.get("accepted")==false and deferred.get("reason")=="owner_queued_for_deletion" and Body.mask(next)==0
    check(deferred_safe,"queued owner blocks allocation in same frame")
    await process_frame
    await process_frame
    check(retiring.get_ref()==null and Battle.sync_selected_guard_body(candidate,"guard_2",0).get("active")=="guard_2" and Body.mask(next)==Body.FULL,"new owner only after deletion")
    check(Battle.sync_selected_guard_body(candidate,"",0).get("accepted")==true and Body.mask(next)==0,"final clear")
    baseline.free()
    candidate.free()
    for selected in ["","hidden","dead","guard_8","guard_1"]:
        var parent:=Node3D.new()
        root.add_child(parent)
        var result:Dictionary=Battle._make_units(parent,state,cells,selected,0,true,true,true,true,true,true,true)
        check(result["guard_selected_body_count"]==0,"no eligible selected Guard "+selected)
        parent.free()
    var parent:=Node3D.new()
    root.add_child(parent)
    var no_face:Dictionary=Battle._make_units(parent,state,cells,"guard_0",0,true,true,true,true,true,false,true)
    check(no_face["guard_selected_body_count"]==0,"prerequisite preserved")
    parent.free()
    check(fixture==saved,"no simulation mutation")
    var map_proof:Dictionary=await _body_public_map()
    var view_proof:bool=await _body_detached_view()
    var file:FileAccess=FileAccess.open(BODY_OUT+"/receipt.json",FileAccess.WRITE)
    if file==null:check(false,"receipt")
    else:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"report":report,"map":map_proof,"detached_view":view_proof,"retired_textures":retained,"tracked_textures":refs.size(),"pose_preserved":soldier_pose_verified,"deferred_owner_safe":deferred_safe,"parts":inventory.get("parts",[]).size(),"textures":inventory.get("unique_textures",-1),"failures":failures},"  "))
        file.close()
    if failures==0:print("PASS GUARD SELECTED BODY BATTLE")
    quit(0 if failures==0 else 1)
