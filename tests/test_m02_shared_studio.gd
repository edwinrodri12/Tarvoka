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
    var actions: Array=studio.call("_studio_animation_specs","missile_boat")
    for key in ["m02_move","m02_attack","m02_impact","m02_sink","m02_lod6","m02_lod8","m02_lod13","damage_0","damage_4","stop"]:
        check(actions.any(func(row: Dictionary)->bool: return row.get("action","")==key),"action "+key)
    for faction in range(8):
        studio.call("_on_faction",faction)
        check(studio.get("model_root")==actor and actor.get_meta("m02_faction")==faction,"same actor recolor")
    studio.call("_studio_run_animation","m02_move")
    check(studio.get("_m02_tween")!=null,"real tween")
    studio.call("_studio_run_animation","stop")
    check(studio.get("_m02_tween")==null,"stop clears tween")
    for lod in [6,8,13]:
        var old:=weakref(studio.get("model_root"))
        studio.call("_studio_run_animation","m02_lod%d"%lod)
        await process_frame
        await process_frame
        actor=studio.get("model_root")
        check(old.get_ref()==null and Art.has_model(actor) and actor.get_meta("m02_lod")==lod,"LOD replacement")
        check(actor.get_meta("m02_faction")==7,"LOD faction preserved")
        check(studio.get("preview")==preview and studio.get("camera")==camera,"same native viewport")
    studio.call("_studio_run_animation","damage_4")
    check(actor.get_meta("m02_damage")==4 and studio.get("_m02_tween")!=null,"sinking animation")
    studio.call("_studio_run_animation","damage_0")
    check(actor.get_meta("m02_damage")==0 and studio.get("_m02_tween")==null,"D0 restoration")
    studio.call("_studio_run_animation","m02_attack")
    var prior:=weakref(actor)
    selector.select(Models.ROLES.find("bomber"))
    selector.item_selected.emit(selector.selected)
    await process_frame
    await process_frame
    check(prior.get_ref()==null and studio.get("_m02_tween")==null,"role exit frees actor and tween")
    check(studio.get("preview")==preview and studio.get("camera")==camera,"no second studio")
    studio.free()
    if failures==0:
        print("PASS M02 SHARED STUDIO: catalog, LODs, factions, animations and isolation")
    quit(0 if failures==0 else 1)
