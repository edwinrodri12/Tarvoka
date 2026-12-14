extends SceneTree
const Models = preload("res://scripts/ui/UnitModels3D.gd")
const Art = preload("res://scripts/ui/M02MissileBoatV1.gd")
var failures: int=0

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool,label: String) -> void:
    if not ok:
        failures+=1
        push_error("M02 STUDIO: "+label)

func _run() -> void:
    root.size=Vector2i(1280,720)
    var packed:=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    var studio:=packed.instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    var selector:=studio.get("role_picker") as OptionButton
    var index:=Models.ROLES.find("missile_boat")
    check(index>=0 and index<selector.item_count and selector.get_item_text(index).contains("M02"),"actual catalog row")
    check(studio.call("_studio_role_from_link_key","m02")=="missile_boat","direct link")
    var preview:=studio.get("preview") as SubViewport
    var camera:=studio.get("camera") as Camera3D
    selector.select(index)
    selector.item_selected.emit(index)
    await process_frame
    var actor:=studio.get("model_root") as Node3D
    check(Art.has_model(actor) and actor.get_meta("m02_lod")==13,"actual hero")
    if not Art.has_model(actor):
        studio.free()
        quit(1)
        return
    check(studio.get("faction_picker").visible and studio.get("damage_picker").visible,"native controls visible")
    var entry: Dictionary=studio.call("_m02_web_snapshot")
    check(entry.get("role")=="missile_boat" and entry.get("native_viewport")==true and entry.get("same_selector")==true,"native receipt from actual model")
    check(entry.get("revision")==Art.REVISION and entry.get("lod")==13,"native receipt revision")
    for key in ["m02_move","m02_attack","m02_impact","m02_sink","damage_0","damage_4","m02_lod6","m02_lod13","stop"]:
        check(entry.get("buttons",{}).has(key),"real inventory control "+key)
    studio.call("_studio_quick_action","move")
    var quick_move:=studio.get("_m02_tween") as Tween
    check(quick_move!=null,"quick navigation")
    if quick_move!=null:
        quick_move.pause()
        quick_move.custom_step(0.30)
        check(actor.get_node("WaterFX/Wake").visible,"quick navigation uses real M02 wake")
    studio.call("_studio_quick_stop")
    studio.call("_studio_quick_action","hit_bullet")
    var quick_hit:=studio.get("_m02_tween") as Tween
    check(quick_hit!=null,"quick hit routed")
    if quick_hit!=null:
        quick_hit.pause()
        quick_hit.custom_step(0.70)
        check(actor.get_node("Body/Damage/ImpactFlash").visible,"quick impact actual M02 FX")
    studio.call("_studio_quick_stop")
    var actions: Array=studio.call("_studio_animation_specs","missile_boat")
    for key in ["m02_move","m02_attack","m02_impact","m02_sink","m02_lod6","m02_lod8","m02_lod13","damage_0","damage_4","stop"]:
        check(actions.any(func(row: Dictionary)->bool: return row.get("action","")==key),"action "+key)
    for faction in range(8):
        studio.call("_on_faction",faction)
        check(studio.get("model_root")==actor and actor.get_meta("m02_faction")==faction,"same actor recolor")
    studio.call("_studio_run_animation","m02_move")
    var move_tween := studio.get("_m02_tween") as Tween
    check(move_tween!=null,"real tween")
    if move_tween!=null:
        move_tween.pause()
        move_tween.custom_step(0.30)
        check(actor.get_node("WaterFX/Wake").visible,"shared tween animates real wake")
    studio.call("_studio_run_animation","m02_move")
    var resumed:Dictionary=studio.call("_m02_web_snapshot")
    check(resumed.get("playing")==true and int(resumed.get("resumes"))>0,"resume paused move")
    var body_at_resume:Transform3D=actor.get_node("Body").transform
    studio.call("_studio_run_animation","m02_move")
    var held:Dictionary=studio.call("_m02_web_snapshot")
    check(held.get("paused")==true and held.get("playback_id")==resumed.get("playback_id"),"pause same native playback")
    await create_timer(0.25).timeout
    check(actor.get_node("Body").transform.is_equal_approx(body_at_resume) and (studio.call("_m02_web_snapshot") as Dictionary).get("phase")==held.get("phase"),"paused pose and phase held")
    studio.call("_studio_run_animation","m02_move")
    var resume_again:Dictionary=studio.call("_m02_web_snapshot")
    check(int(resume_again.get("resumes"))==int(held.get("resumes"))+1,"resume count exact")
    move_tween.pause()
    move_tween.custom_step(5.0)
    var completed:Dictionary=studio.call("_m02_web_snapshot")
    check(completed.get("completed_id")==held.get("playback_id") and not completed.get("playing") and not completed.get("paused"),"natural completion receipt")
    studio.call("_studio_run_animation","stop")
    check(studio.get("_m02_tween")==null and not actor.get_node("WaterFX/Wake").visible,"stop clears tween and wake")
    studio.call("_studio_run_animation","m02_impact")
    var impact_tween := studio.get("_m02_tween") as Tween
    check(impact_tween!=null,"shared impact tween")
    if impact_tween!=null:
        impact_tween.pause()
        impact_tween.custom_step(0.70)
        check(actor.get_node("Body/Damage/ImpactFlash").visible and actor.get_node("WaterFX/Disturbance").visible,"actual impact and surface FX")
        check(not actor.get_node("Body/Damage/ActionFlash").visible,"impact distinct from attack")
    studio.call("_studio_run_animation","stop")
    check(not actor.get_node("WaterFX/Disturbance").visible and not actor.get_node("Body/Damage/ImpactFlash").visible,"stop clears impact FX")
    for lod in [6,8,13]:
        var old: WeakRef=weakref(studio.get("model_root"))
        studio.call("_studio_run_animation","m02_lod%d"%lod)
        await process_frame
        await process_frame
        actor=studio.get("model_root")
        check(old.get_ref()==null and Art.has_model(actor) and actor.get_meta("m02_lod")==lod,"LOD replacement")
        check(actor.get_meta("m02_faction")==7,"LOD faction preserved")
        check(studio.get("preview")==preview and studio.get("camera")==camera,"same native viewport")
    var last: Dictionary=(studio.call("_m02_web_snapshot") as Dictionary).get("last",{})
    var serial: int=int(last.get("serial",-1))
    for stage in [2,3,0]:
        studio.call("_studio_run_animation","damage_%d"%stage)
        serial+=1
        var receipt: Dictionary=studio.call("_m02_web_snapshot")
        check(receipt.get("stage")==stage and receipt.get("playing")==false,"native D%d after LOD replacement"%stage)
        check(receipt.get("last",{}).get("serial")==serial and receipt.get("last",{}).get("action")=="damage_%d"%stage,"native action acknowledgement")
    studio.call("_studio_run_animation","damage_4")
    check(actor.get_meta("m02_damage")==4 and studio.get("_m02_tween")!=null,"sinking animation")
    var sink_tween := studio.get("_m02_tween") as Tween
    if sink_tween!=null:
        sink_tween.pause()
        sink_tween.custom_step(1.0)
        check(actor.get_node("WaterFX/Disturbance").visible and actor.get_node("Body").position.y < -1.0,"shared sinking progresses")
    var mid_body: Transform3D=actor.get_node("Body").transform
    var mid_phase: float=float(actor.get_meta("m02_studio_sink_phase",0.0))
    check(mid_phase>0.0 and mid_phase<1.0,"sinking phase recorded on actual actor")
    for blocked in ["m02_move","m02_attack","m02_impact"]:
        studio.call("_studio_run_animation",blocked)
        check(studio.get("_m02_tween")==sink_tween,"destroyed action cannot cancel sink "+blocked)
        check(actor.get_node("Body").transform.is_equal_approx(mid_body),"destroyed action preserves pose")
    studio.call("_studio_run_animation","stop")
    check(studio.get("_m02_tween")==null and actor.get_node("Body").transform.is_equal_approx(mid_body),"stop preserves interrupted wreck depth and rotation")
    check(not actor.get_node("WaterFX/Disturbance").visible,"stop removes transient foam")
    for lod in [6,8,13]:
        var old_wreck: WeakRef=weakref(actor)
        studio.call("_studio_run_animation","m02_lod%d"%lod)
        await process_frame
        await process_frame
        actor=studio.get("model_root")
        check(old_wreck.get_ref()==null and actor.get_meta("m02_damage")==4,"wreck LOD replacement")
        check(actor.get_node("Body").transform.is_equal_approx(mid_body),"wreck LOD retains interrupted sink pose")
        check(is_equal_approx(float(actor.get_meta("m02_studio_sink_phase")),mid_phase),"wreck phase retained")
        check(not actor.get_node("WaterFX/Disturbance").visible,"wreck LOD no frozen foam")
    # Explicit replay starts a new sink. Natural completion must stay sunk
    # across stop, rejected actions, faction recolor and LOD reconstruction.
    studio.call("_studio_run_animation","m02_sink")
    var replay_tween:=studio.get("_m02_tween") as Tween
    check(replay_tween!=null,"explicit sink replay")
    if replay_tween!=null:
        replay_tween.pause()
        replay_tween.custom_step(2.1)
    var final_body: Transform3D=actor.get_node("Body").transform
    check(studio.get("_m02_tween")==null and final_body.origin.y < -2.0,"natural sink complete")
    studio.call("_studio_run_animation","stop")
    studio.call("_studio_run_animation","m02_attack")
    studio.call("_on_faction",3)
    check(actor.get_node("Body").transform.is_equal_approx(final_body),"completed wreck does not resurface")
    studio.call("_studio_run_animation","m02_lod6")
    await process_frame
    await process_frame
    actor=studio.get("model_root")
    check(actor.get_node("Body").transform.is_equal_approx(final_body) and actor.get_meta("m02_faction")==3,"completed wreck retains depth on LOD")
    var wreck_receipt: Dictionary=studio.call("_m02_web_snapshot")
    check(is_equal_approx(float(wreck_receipt.get("sink_phase",-1.0)),1.0),"completed phase in native receipt")
    studio.call("_studio_run_animation","damage_0")
    check(actor.get_meta("m02_damage")==0 and studio.get("_m02_tween")==null,"D0 restoration")
    check(actor.get_node("Body").transform.is_equal_approx(Transform3D.IDENTITY) and float(actor.get_meta("m02_studio_sink_phase"))==0.0,"D0 resets wreck transform and phase")
    check(not actor.get_node("WaterFX/Disturbance").visible and not actor.get_node("WaterFX/Wake").visible,"restored D0 clears surface FX")
    studio.call("_studio_run_animation","m02_attack")
    var prior: WeakRef=weakref(actor)
    selector.select(Models.ROLES.find("bomber"))
    selector.item_selected.emit(selector.selected)
    await process_frame
    await process_frame
    check(prior.get_ref()==null and studio.get("_m02_tween")==null,"role exit frees actor and tween")
    check(studio.get("preview")==preview and studio.get("camera")==camera,"no second studio")
    check((studio.call("_m02_web_snapshot") as Dictionary).is_empty(),"no stale M02 receipt on another role")
    studio.free()
    if failures==0:
        print("PASS M02 SHARED STUDIO: catalog, LODs, factions, animations and isolation")
    quit(0 if failures==0 else 1)
