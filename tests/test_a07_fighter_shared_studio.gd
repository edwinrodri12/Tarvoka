extends SceneTree

const Models=preload("res://scripts/ui/UnitModels3D.gd")
const OUT="res://build/qa/a07-v3/a07-shared-studio.png"
var failures: int=0

func check(ok: bool,message: String) -> void:
    if not ok:
        failures+=1
        push_error("A07 shared Studio: "+message)

func _initialize() -> void:
    call_deferred("_run")

func _action_button(studio: Control,label: String) -> Button:
    var inventory := studio.get("studio_animation_inventory") as Control
    if inventory==null:
        return null
    for node in inventory.find_children("*","Button",true,false):
        var button := node as Button
        if button.text==label:
            return button
    return null

func _run() -> void:
    var packed := load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    check(packed!=null,"original scene")
    if packed==null:
        quit(1)
        return
    var studio := packed.instantiate() as Control
    check(studio!=null,"original Studio instantiated")
    if studio==null:
        quit(1)
        return
    root.add_child(studio)
    await process_frame
    await process_frame
    var roles := studio.get("role_picker") as OptionButton
    var factions := studio.get("faction_picker") as OptionButton
    var damage := studio.get("damage_picker") as OptionButton
    var index: int=Models.ROLES.find("fighter")
    check(roles!=null and index>=0 and index<roles.item_count,"existing unit picker")
    if roles==null or index<0 or index>=roles.item_count:
        studio.queue_free()
        await process_frame
        quit(1)
        return
    check(roles.get_item_text(index).contains("A07") and roles.get_item_text(index).contains("EN REVISIÓN"),
        "candidate not labeled final")
    check(studio.call("_studio_role_from_link_key","a07")=="fighter","safe existing Studio deep link")
    check(studio.call("_studio_role_from_link_key","a01")=="uav_recon","A01 deep link preserved")
    roles.select(index)
    studio.call("_display_role","fighter")
    studio.call("_studio_select_tab",0)
    await process_frame
    var model := studio.get("model_root") as Node3D
    var preview := studio.get("preview") as Node
    var camera := studio.get("camera") as Camera3D
    check(model!=null and model.get_meta("fighter_art_revision","")=="V3 candidate","real native model")
    check(factions!=null and factions.visible and factions.item_count==8,"eight faction picker")
    check(damage!=null and damage.visible,"damage picker")
    if model==null or factions==null or damage==null:
        studio.queue_free()
        await process_frame
        quit(1)
        return
    var hit := _action_button(studio,"Reacción a impacto")
    var explosive := _action_button(studio,"Impacto explosivo")
    var attack := _action_button(studio,"Maniobra de ataque y destello")
    var lod8 := _action_button(studio,"LOD8 · Android")
    var lod13 := _action_button(studio,"LOD13 · detalle")
    var stop := _action_button(studio,"Detener / conservar daño")
    var d4 := _action_button(studio,"D4 · caída y ala rota")
    var d0 := _action_button(studio,"D0 · reparar")
    check(hit!=null and explosive!=null and attack!=null and lod8!=null and lod13!=null and stop!=null and d4!=null and d0!=null,
        "real action buttons on original Studio")
    studio.call("_on_faction",5)
    var mark := model.find_child("FaccionFighterFranja1",true,false) as MeshInstance3D
    check(mark!=null and mark.material_override is StandardMaterial3D and
        (mark.material_override as StandardMaterial3D).albedo_color.is_equal_approx(
            Models.faction_paint_color(5).darkened(0.31)),"actual faction repaint")
    studio.call("_set_damage",3)
    check(Models.fighter_damage_stage(model)==3,"D3 through shared damage picker path")
    if lod8!=null:
        lod8.pressed.emit()
        await process_frame
        model=studio.get("model_root") as Node3D
        check(model!=null and int(studio.get("_fighter_review_lod"))==8 and
            Models.fighter_damage_stage(model)==3,"LOD8 preserves D3")
        check(studio.get("preview")==preview and studio.get("camera")==camera,"same viewport and camera")
        if model!=null:
            mark=model.find_child("FaccionFighterFranja1",true,false) as MeshInstance3D
            check(mark!=null and (mark.material_override as StandardMaterial3D).albedo_color.is_equal_approx(
                Models.faction_paint_color(5).darkened(0.31)),"LOD8 preserves actual palette")
    if lod13!=null:
        lod13.pressed.emit()
        await process_frame
        model=studio.get("model_root") as Node3D
        check(model!=null and int(studio.get("_fighter_review_lod"))==13 and
            Models.fighter_damage_stage(model)==3,"LOD13 restores full detail without resetting damage")
    if d4!=null and stop!=null and model!=null:
        d4.pressed.emit()
        await process_frame
        check(Models.fighter_damage_stage(model)==4,"D4 action")
        stop.pressed.emit()
        var rig := model.get_node_or_null("FighterAirframe") as Node3D
        check(rig!=null and rig.rotation_degrees.z>20.0 and Models.fighter_damage_stage(model)==4,
            "Stop settles D4 without repair")
    if d0!=null and hit!=null and stop!=null and model!=null:
        d0.pressed.emit()
        hit.pressed.emit()
        await process_frame
        stop.pressed.emit()
        var rig := model.get_node_or_null("FighterAirframe") as Node3D
        check(Models.fighter_damage_stage(model)==0 and rig!=null and rig.rotation_degrees.is_zero_approx(),
            "D0 and Stop restore undamaged flight")
    if DisplayServer.get_name()!="headless":
        DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/qa/a07-v3"))
        await process_frame
        await process_frame
        await process_frame
        var shot: Image=root.get_texture().get_image()
        check(shot!=null and not shot.is_empty(),"original Studio actual screenshot")
        if shot!=null and not shot.is_empty():
            check(shot.save_png(OUT)==OK,"saved actual Studio frame")
    studio.call("_display_role","uav_recon")
    await process_frame
    var recon := studio.get("model_root") as Node3D
    check(recon!=null and not recon.has_meta("fighter_art_revision"),"switch away safely to A01")
    studio.queue_free()
    await process_frame
    if failures==0:
        print("PASS A07 shared Studio V3")
    quit(0 if failures==0 else 1)
