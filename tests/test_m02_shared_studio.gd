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
        quick_hit.custom_step(0.23)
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
    studio.call("_studio_run_animation","stop")
    check(studio.get("_m02_tween")==null and not actor.get_node("WaterFX/Wake").visible,"stop clears tween and wake")
    studio.call("_studio_run_animation","m02_impact")
    var impact_tween := studio.get("_m02_tween") as Tween
    check(impact_tween!=null,"shared impact tween")
    if impact_tween!=null:
        impact_tween.pause()
        impact_tween.custom_step(0.23)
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
    studio.call("_studio_run_animation","damage_4")
    check(actor.get_meta("m02_damage")==4 and studio.get("_m02_tween")!=null,"sinking animation")
    var sink_tween := studio.get("_m02_tween") as Tween
    if sink_tween!=null:
        sink_tween.pause()
        sink_tween.custom_step(1.0)
        check(actor.get_node("WaterFX/Disturbance").visible and actor.get_node("Body").position.y < -1.0,"shared sinking progresses")
    studio.call("_studio_run_animation","damage_0")
    check(actor.get_meta("m02_damage")==0 and studio.get("_m02_tween")==null,"D0 restoration")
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
