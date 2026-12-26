extends SceneTree

const Art = preload("res://scripts/ui/M07LandingShipV1.gd")
const Style = preload("res://scripts/ui/VisualStyle.gd")
const Studio = preload("res://scripts/ui/M07StudioControlsV1.gd")
const BattleTerrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const BattleSession = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Arsenal = preload("res://scripts/core/ModernArsenal.gd")
const Identity = preload("res://scripts/ui/FactionIdentity.gd")
const Board = preload("res://scripts/ui/TouchBoard.gd")
const LiveView = preload("res://scripts/ui/Battle3DMapView.gd")
const AI = preload("res://scripts/core/BasicAI.gd")
const BattleVisibility = preload("res://scripts/core/Visibility.gd")
var failures: int=0
var workload: Array[Dictionary]=[]
var geometry_by_lod: Dictionary={}
var geometry_resources: Dictionary={}
var geometry_instances: int=0

# Read-only integration of the existing tactical role. Do not synthesize
# cargo state, transport rules or a second model factory.
func check_tactical_scene() -> void:
    var sea: Array=[]
    for y in range(8):
        var row: Array=[]
        for x in range(10):
            row.append("plain" if y==0 else "water")
        sea.append(row)
    var fleet: Array=[]
    var health: Array[int]=[14,11,10,7,6,4,3,1,14,1]
    var stages: Array[int]=[0,0,1,1,2,2,3,3,0,3]
    for i in range(10):
        var unit: Dictionary=Roles.make_unit("M07-%d"%i,0,Vector2i(i,2),"landing_ship")
        unit["hp"]=health[i]
        fleet.append(unit)
    fleet.append(Roles.make_unit("M07-enemy",1,Vector2i(9,6),"landing_ship"))
    var state: Dictionary=BattleSession.start(fleet,sea)
    state["visual_factions"]={"0":"dominio_turquesa","1":"confederacion_solar"}
    var dead: Dictionary=Roles.make_unit("M07-dead",1,Vector2i(8,6),"landing_ship")
    dead["hp"]=0
    state["units"].append(dead)
    var before: Dictionary=state.duplicate(true)
    var scene: Node3D=BattleTerrain.build(state,"M07-0",0)
    check(scene!=null,"M07 actual battle map builds")
    if scene==null:
        return
    root.add_child(scene)
    var actions:=scene.get_node_or_null("M07_AccionesBatalla") as BattleTerrain.LandingActions
    check(actions!=null,"M07 live scene FX controller")
    if actions!=null:
        actions.set_process(false)
        check(actions.ambient_count()==5,"M07 registers only five damaged public ships")
        check_ambient_actions(scene,actions)
    var stats: Dictionary=scene.get_meta("render_stats",{}).get("units",{})
    check(int(stats.get("m07_visible",-1))==11 and int(stats.get("m07_lod8",-1))==8,"M07 battle fleet bounded detailed slots")
    check(scene.get_node_or_null("Unidad3D_M07-dead")==null,"M07 dead unit has no live model")
    var hull_resources: Dictionary={}
    for i in range(10):
        var model: Node3D=scene.get_node_or_null("Unidad3D_M07-%d"%i) as Node3D
        check(model!=null and str(model.get_meta("m07_art_revision",""))=="1.5","M07 actual battle model %d"%i)
        if model==null or not model.has_meta("m07_art_revision"):
            continue
        var level: int=8 if i<8 else 6
        check(int(model.get_meta("m07_lod",-1))==level,"M07 fleet keeps authored LOD")
        check(int(model.get_meta("m07_damage",-1))==stages[i],"M07 HP to cosmetic damage")
        check(str(model.get_meta("tarvoka_m07_game_role",""))=="landing_ship","M07 existing role identity")
        check(int(model.get_meta("tarvoka_m07_visual_faction",-1))==Identity.index_for("dominio_turquesa"),"M07 chosen faction identity")
        check(model.get_meta("selected",false)==(i==0),"M07 selection metadata")
        check(str(model.get_meta("visual_layer",""))=="surface" and model.get_meta("cell")==Vector2i(i,2),"M07 existing surface cell")
        check(model.position.is_equal_approx(BattleTerrain.world_at(Vector2i(i,2))+Vector3(0,BattleTerrain.WATER_LEVEL-0.04,0)),"M07 waterline placement")
        check(model.scale.is_equal_approx(Vector3.ONE*0.60),"M07 tactical scale")
        var hull:=model.get_node("Buque/CascoBiselado") as MeshInstance3D
        hull_resources[hull.mesh.get_instance_id()]=true
        check(hull.get_aabb().size.z*model.scale.z<BattleTerrain.CELL and hull.get_aabb().size.x*model.scale.x<BattleTerrain.CELL,"M07 hull fits logical tile")
        var band:=model.get_node("Buque/BandaFaccion_1") as MeshInstance3D
        check((band.material_override as StandardMaterial3D).albedo_color.is_equal_approx(Style.faction_color(Identity.index_for("dominio_turquesa"))),"M07 actual faction pigment")
        check(not (model.get_node("Estela") as Node3D).visible and is_zero_approx(float(model.get_meta("m07_ramp_phase",-1))),"M07 idle battle model has closed ramp")
        check((model.get_node("Buque/Dano/Humo") as Node3D).visible==(stages[i]>=2),"M07 damage smoke reflects HP")
    check(hull_resources.size()==1,"M07 shared hull geometry across tactical LODs")
    var enemy:=scene.get_node_or_null("Unidad3D_M07-enemy") as Node3D
    check(enemy!=null and int(enemy.get_meta("m07_lod",-1))==6 and int(enemy.get_meta("tarvoka_m07_visual_faction",-1))==Identity.index_for("confederacion_solar"),"M07 opposing faction after detailed slots")
    check(state==before,"M07 rendering does not alter authoritative state")
    # Preserve an actual framebuffer from the tactical renderer separately
    # from the fixed 16-frame Studio evidence inventory.
    var battle_view:=SubViewport.new()
    battle_view.size=Vector2i(900,650)
    battle_view.own_world_3d=true
    battle_view.transparent_bg=false
    battle_view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    root.add_child(battle_view)
    scene.reparent(battle_view,false)
    var world:=WorldEnvironment.new()
    var env:=Environment.new()
    env.background_mode=Environment.BG_COLOR
    env.background_color=Color("#263a48")
    env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color=Color("#d6e5ef")
    env.ambient_light_energy=0.75
    world.environment=env
    battle_view.add_child(world)
    var light:=DirectionalLight3D.new()
    light.rotation_degrees=Vector3(-52,-35,0)
    light.light_energy=1.2
    battle_view.add_child(light)
    var camera:=Camera3D.new()
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.size=8.0
    battle_view.add_child(camera)
    var focus: Vector3=BattleTerrain.world_at(Vector2i(5,2))
    camera.position=focus+Vector3(5.0,8.0,6.0)
    camera.look_at(focus)
    camera.current=true
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var frame: Image=battle_view.get_texture().get_image()
    var folder: String=ProjectSettings.globalize_path("res://build/qa/m07-diagnostics")
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"M07 battle capture directory")
    check(frame!=null and not frame.is_empty() and frame.get_size()==Vector2i(900,650),"M07 actual battle framebuffer")
    if frame!=null and not frame.is_empty():
        check(frame.save_png(folder+"/m07-battle-fleet.png")==OK,"M07 battle framebuffer saved")
    check(state==before,"M07 battle framebuffer remains read-only")
    battle_view.free()
    check_ambient_batch(state)
    # Real rules and fog: never expose a hidden enemy by adding an art model.
    var ally: Dictionary=Roles.make_unit("M07-ally",0,Vector2i(1,2),"landing_ship")
    var far: Dictionary=Roles.make_unit("M07-far",1,Vector2i(9,7),"landing_ship")
    var fog_ally: Dictionary=ally.duplicate(true)
    var fog_far: Dictionary=far.duplicate(true)
    fog_ally["hp"]=3
    fog_far["hp"]=1
    var fog: Dictionary=BattleSession.start([fog_ally,fog_far],sea,0,true)
    var fog_before: Dictionary=fog.duplicate(true)
    var fog_scene: Node3D=BattleTerrain.build(fog,"M07-ally",0)
    check(fog_scene!=null,"M07 actual fog scene builds")
    if fog_scene!=null:
        root.add_child(fog_scene)
        check(fog_scene.get_node_or_null("Unidad3D_M07-ally")!=null and fog_scene.get_node_or_null("Unidad3D_M07-far")==null,"M07 fog hides distant opponent")
        var fog_actions:=fog_scene.get_node_or_null("M07_AccionesBatalla") as BattleTerrain.LandingActions
        check(fog_actions!=null,"M07 fog controller")
        if fog_actions!=null:
            fog_actions.set_process(false)
            check(fog_actions.ambient_count()==1,"M07 hidden enemy not registered for FX")
            check(not fog_actions.play_hit("M07-far","explosive"),"M07 hidden enemy hit rejected")
            check(not fog_actions.play_move("M07-far",Vector2i(8,7),Vector3.ZERO),"M07 hidden enemy move rejected")
            fog_actions.advance_ambient(0.125)
        check(fog==fog_before,"M07 fog rendering does not mutate state")
        fog_scene.free()
    var playable: Dictionary=BattleSession.start([ally,far],sea)
    var profile: Dictionary=Arsenal.profile("landing_ship")
    check(int(profile["hp"])==14 and int(profile["move_points"])==3 and int(profile["attack"])==0 and profile["target_domains"].is_empty(),"M07 existing noncombat profile unchanged")
    check(not BattleSession.attack(playable,"M07-ally","M07-far")["valid"],"M07 cannot attack")
    check(not BattleSession.move(playable,"M07-ally",Vector2i(1,0))["valid"],"M07 cannot move on land")
    var moved: Dictionary=BattleSession.move(playable,"M07-ally",Vector2i(2,2))
    check(bool(moved.get("valid",false)),"M07 existing water movement works")
    if bool(moved.get("valid",false)):
        var moved_state: Dictionary=moved["state"]
        var moved_before: Dictionary=moved_state.duplicate(true)
        var moved_scene: Node3D=BattleTerrain.build(moved_state,"M07-ally",0)
        check(moved_scene!=null,"M07 after actual water move builds")
        if moved_scene!=null:
            root.add_child(moved_scene)
            var placed:=moved_scene.get_node_or_null("Unidad3D_M07-ally") as Node3D
            check(placed!=null and placed.get_meta("cell")==Vector2i(2,2) and str(placed.get_meta("m07_art_revision",""))=="1.5","M07 follows authoritative move")
            var moving_actions:=moved_scene.get_node_or_null("M07_AccionesBatalla") as BattleTerrain.LandingActions
            check(moving_actions!=null,"M07 moved scene FX controller")
            if moving_actions!=null and placed!=null:
                moving_actions.set_process(false)
                var destination: Vector3=placed.position
                var rest_yaw: float=placed.rotation.y
                var origin: Vector3=BattleTerrain.world_at(Vector2i(1,2))+Vector3(0,BattleTerrain.WATER_LEVEL-0.04,0)
                var wake:=placed.get_node("Estela") as Node3D
                var rotor:=placed.get_node("Buque/Propulsor_1/Rotor") as Node3D
                check(not moving_actions.play_move("M07-ally",Vector2i(2,2),destination),"M07 zero move rejected")
                check(not moving_actions.play_move("M07-ally",Vector2i(1,2),Vector3(NAN,0,0)),"M07 nonfinite move rejected")
                check(not moving_actions.play_move("M07-far",Vector2i(8,7),Vector3.ZERO),"M07 opposing move rejected")
                check(moving_actions.play_move("M07-ally",Vector2i(1,2),origin),"M07 playback of confirmed adjacent move")
                check(placed.position.is_equal_approx(origin) and wake.visible,"M07 starts at original public water position")
                moving_actions.advance(BattleTerrain.LandingActions.MOVE_TIME*0.5)
                check(placed.position.is_equal_approx(origin.lerp(destination,0.5)) and absf(rotor.rotation.z)>0.01,"M07 halfway translation and rotor animation")
                moving_actions.advance(NAN)
                check(placed.position.is_equal_approx(origin.lerp(destination,0.5)),"M07 ignores nonfinite animation time")
                moving_actions.advance(10.0)
                check(not moving_actions.moving() and placed.position.is_equal_approx(destination) and not wake.visible and is_equal_approx(placed.rotation.y,rest_yaw),"M07 move restores committed destination and rest pose")
                check(not placed.has_meta(BattleTerrain.LandingActions.MOVE_FLAG),"M07 move marker cleared")
                check(moving_actions.play_move("M07-ally",Vector2i(1,2),origin+Vector3(9,0,0)),"M07 invalid origin falls back to local animation")
                check(placed.position.is_equal_approx(destination),"M07 cannot interpolate from an unrelated world position")
                moving_actions.stop_move()
                check(moving_actions.play_move("M07-ally",Vector2i(0,2),BattleTerrain.world_at(Vector2i(0,2))),"M07 long move uses local sailing pose")
                check(placed.position.is_equal_approx(destination),"M07 no interpolation across unknown long routes")
                moving_actions.stop_move()
            check(moved_state==moved_before,"M07 moved render remains read-only")
            moved_scene.free()
    check_confirmed_hit(sea)
    check_defeated_wreck(sea)
    await check_live_orders(sea)
    await check_observed_ai_attack(sea)
    await check_observed_ai_navigation(sea)
    print("M07 BATTLE VISUAL: 11 ships, bounded LODs, HP, factions, fog, real movement, state parity")
    print("M07 BATTLE FX: ambient batch limits, confirmed-move playback API, impact isolation, no state mutation")


func check_ambient_actions(scene: Node3D, actions: BattleTerrain.LandingActions) -> void:
    var damaged:=scene.get_node("Unidad3D_M07-4") as Node3D
    var clean:=scene.get_node("Unidad3D_M07-0") as Node3D
    var plume:=damaged.get_node("Buque/Dano/Humo") as Node3D
    var clean_plume:=clean.get_node("Buque/Dano/Humo") as Node3D
    var rest: Transform3D=plume.transform
    var clean_rest: Transform3D=clean_plume.transform
    var model_rest: Transform3D=damaged.transform
    var mesh_count: int=scene.find_children("*","MeshInstance3D",true,false).size()
    actions.advance_ambient(NAN)
    actions.advance_ambient(-1.0)
    check(plume.transform==rest,"M07 invalid ambient delta has no effect")
    actions.advance_ambient(0.125)
    check(plume.transform!=rest and damaged.transform==model_rest,"M07 ambient smoke animates without moving hull")
    check(clean_plume.transform==clean_rest and not clean_plume.visible,"M07 healthy ship has no ambient damage animation")
    check(not actions.play_hit("M07-4","invalid") and not actions.play_hit("M07-4","bullet",0),"M07 invalid impact input rejected")
    check(actions.play_hit("M07-4","bullet",1),"M07 bullet playback uses existing mesh")
    check(actions.play_hit("M07-5","explosive",-1),"M07 explosive playback uses existing mesh")
    check(not actions.play_hit("M07-6","bullet") and not actions.play_hit("M07-4","bullet"),"M07 impact cap and duplicate guard")
    var flash:=damaged.get_node("Buque/Impactos") as Node3D
    check(flash.visible,"M07 existing impact becomes visible")
    actions.advance(0.1)
    check(flash.visible and actions.hit_count()==2,"M07 impact phase persists")
    actions.advance(1.0)
    check(not flash.visible and actions.hit_count()==0 and not damaged.has_meta(BattleTerrain.LandingActions.HIT_FLAG),"M07 impact cleanup")
    check(scene.find_children("*","MeshInstance3D",true,false).size()==mesh_count,"M07 playback adds no meshes")
    check(int(damaged.get_meta("m07_damage",-1))==2,"M07 FX preserves damage stage")
    actions.set_process(false)

func check_ambient_batch(state: Dictionary) -> void:
    var fleet: Dictionary=state.duplicate(true)
    for unit in fleet["units"]:
        if int(unit.get("hp",0))>0:
            unit["hp"]=3
    var before: Dictionary=fleet.duplicate(true)
    var scene: Node3D=BattleTerrain.build(fleet,"",0)
    check(scene!=null,"M07 ambient stress scene")
    if scene==null:
        return
    root.add_child(scene)
    var actions:=scene.get_node_or_null("M07_AccionesBatalla") as BattleTerrain.LandingActions
    check(actions!=null,"M07 ambient stress controller")
    if actions!=null:
        actions.set_process(false)
        check(actions.ambient_count()==11,"M07 stress registers eleven public damaged ships")
        var plumes: Array[Node3D]=[]
        var initial: Array[Transform3D]=[]
        for child in scene.get_children():
            if child is Node3D and child.has_meta("m07_art_revision"):
                var smoke:=child.get_node("Buque/Dano/Humo") as Node3D
                plumes.append(smoke)
                initial.append(smoke.transform)
        actions.advance_ambient(0.125)
        var animated: int=0
        for i in range(plumes.size()):
            if plumes[i].transform!=initial[i]:
                animated+=1
        check(animated==8,"M07 ambient at most eight ships per interval")
        actions.advance_ambient(0.125)
        animated=0
        for i in range(plumes.size()):
            if plumes[i].transform!=initial[i]:
                animated+=1
        check(animated==11,"M07 round robin reaches every public damaged ship")
        check(fleet==before,"M07 ambient stress preserves authoritative state")
    scene.free()

func check_confirmed_hit(sea: Array) -> void:
    var victim: Dictionary=Roles.make_unit("M07-victim",0,Vector2i(3,3),"landing_ship")
    var attacker: Dictionary=Roles.make_unit("M07-attacker",1,Vector2i(4,3),"patrol")
    var state: Dictionary=BattleSession.start([victim,attacker],sea,1)
    var result: Dictionary=BattleSession.attack(state,"M07-attacker","M07-victim")
    check(bool(result.get("valid",false)),"M07 real engine confirms hostile naval hit")
    if not bool(result.get("valid",false)):
        return
    var after: Dictionary=result["state"]
    var remaining: int=0
    for unit in after["units"]:
        if str(unit.get("id",""))=="M07-victim":
            remaining=int(unit.get("hp",0))
    check(remaining>0 and remaining<14,"M07 confirmed HP loss before cosmetic playback")
    var before: Dictionary=after.duplicate(true)
    var scene: Node3D=BattleTerrain.build(after,"",0)
    check(scene!=null,"M07 hit scene rebuild")
    if scene==null:
        return
    root.add_child(scene)
    var actions:=scene.get_node_or_null("M07_AccionesBatalla") as BattleTerrain.LandingActions
    var model:=scene.get_node_or_null("Unidad3D_M07-victim") as Node3D
    check(actions!=null and model!=null,"M07 actual surviving public model and controller")
    if actions!=null and model!=null:
        actions.set_process(false)
        check(actions.play_hit("M07-victim","explosive"),"M07 confirmed damage playback API")
        actions.advance(0.15)
        check((model.get_node("Buque/Impactos") as Node3D).visible,"M07 confirmed impact visible")
        actions.advance(1.0)
        check(not (model.get_node("Buque/Impactos") as Node3D).visible,"M07 confirmed impact completes")
    check(after==before,"M07 hit cosmetics preserve confirmed state")
    scene.free()

func check_defeated_wreck(sea: Array) -> void:
    # Three real hostile attacks; the engine retains all defeated IDs at HP=0.
    var fleet: Array=[]
    for i in range(3):
        var victim: Dictionary=Roles.make_unit("M07-sunk-%d"%i,0,Vector2i(1+3*i,3),"landing_ship")
        victim["hp"]=1
        fleet.append(victim)
        fleet.append(Roles.make_unit("M07-shooter-%d"%i,1,Vector2i(1+3*i,4),"patrol"))
    var state: Dictionary=BattleSession.start(fleet,sea,1)
    var original: Dictionary=state.duplicate(true)
    var old_scene: Node3D=BattleTerrain.build(state,"M07-sunk-0",0)
    check(old_scene!=null,"M07 defeated public scene builds")
    if old_scene==null:
        return
    root.add_child(old_scene)
    var old_actions:=old_scene.get_node_or_null("M07_AccionesBatalla") as BattleTerrain.LandingActions
    check(old_actions!=null,"M07 defeated source controller")
    if old_actions==null:
        old_scene.free()
        return
    old_actions.set_process(false)
    check(old_actions.take_defeated("M07-sunk-0",state).is_empty(),"M07 living unit cannot become a wreck")
    check(old_actions.take_defeated("missing",state).is_empty(),"M07 missing unit cannot create a wreck")
    var after: Dictionary=state
    for i in range(3):
        var result: Dictionary=BattleSession.attack(after,"M07-shooter-%d"%i,"M07-sunk-%d"%i)
        check(bool(result.get("valid",false)),"M07 actual confirmed lethal attack %d"%i)
        if not bool(result.get("valid",false)):
            old_scene.free()
            return
        after=result["state"]
    var after_before: Dictionary=after.duplicate(true)
    var invalid: Dictionary=after.duplicate(true)
    invalid["units"].append(invalid["units"][0].duplicate(true))
    check(old_actions.take_defeated("M07-sunk-0",invalid).is_empty(),"M07 duplicate defeated records rejected")
    invalid=after.duplicate(true)
    invalid["units"].remove_at(0)
    check(old_actions.take_defeated("M07-sunk-0",invalid).is_empty(),"M07 absent defeated record rejected")
    invalid=after.duplicate(true)
    invalid["units"][0]["pos"]=Vector2i(2,3)
    check(old_actions.take_defeated("M07-sunk-0",invalid).is_empty(),"M07 mismatched defeated cell rejected")
    var source_cells: Dictionary=old_scene.get_meta("public_cells")
    source_cells[Vector2i(1,3)]["visible"]=false
    old_scene.set_meta("public_cells",source_cells)
    check(old_actions.take_defeated("M07-sunk-0",after).is_empty(),"M07 previously hidden model cannot produce wreck")
    source_cells[Vector2i(1,3)]["visible"]=true
    old_scene.set_meta("public_cells",source_cells)
    var old_model:=old_scene.get_node("Unidad3D_M07-sunk-0") as Node3D
    var original_id: int=old_model.get_instance_id()
    var mesh_id: int=(old_model.get_node("Buque/CascoBiselado") as MeshInstance3D).mesh.get_instance_id()
    var detached: Array[Dictionary]=[]
    for i in range(3):
        var entry: Dictionary=old_actions.take_defeated("M07-sunk-%d"%i,after)
        check(not entry.is_empty(),"M07 transfers actual defeated public model %d"%i)
        if not entry.is_empty():
            detached.append(entry)
    check(old_actions.ambient_count()==0,"M07 defeated models leave ambient queue")
    check(old_scene.get_node_or_null("Unidad3D_M07-sunk-0")==null,"M07 defeated actor removed from tactical lookup")
    check(old_actions.take_defeated("M07-sunk-0",after).is_empty(),"M07 defeated actor cannot be transferred twice")
    check(state==original and after==after_before,"M07 transfer is read-only")
    old_scene.free()
    if detached.size()!=3:
        for entry in detached:
            var lost: Node3D=entry["model"] as Node3D
            lost.free()
        return
    var wreck: Node3D=detached[0]["model"] as Node3D
    check(wreck.get_instance_id()==original_id and (wreck.get_node("Buque/CascoBiselado") as MeshInstance3D).mesh.get_instance_id()==mesh_id,"M07 reuses exact node and hull geometry")
    check(not wreck.has_meta("cell") and not wreck.has_meta("selected") and not wreck.has_meta("faction") and not wreck.has_meta("visual_layer"),"M07 wreck has no selectable tactical metadata")
    check(int(wreck.get_meta("m07_damage",-1))==4 and wreck.get_parent()==null,"M07 detached D4 wreck")
    var rebuilt: Node3D=BattleTerrain.build(after,"",0)
    var wrong_view: Node3D=BattleTerrain.build(after,"",1)
    check(rebuilt!=null and wrong_view!=null,"M07 terminal scenes rebuild")
    if rebuilt==null or wrong_view==null:
        if rebuilt!=null:
            rebuilt.free()
        if wrong_view!=null:
            wrong_view.free()
        for entry in detached:
            (entry["model"] as Node3D).free()
        return
    root.add_child(rebuilt)
    root.add_child(wrong_view)
    check(rebuilt.get_node_or_null("M07_AccionesBatalla")==null,"M07 no live landing ship controller after last defeat")
    var actions:=BattleTerrain.ensure_landing_actions(rebuilt)
    var wrong:=BattleTerrain.ensure_landing_actions(wrong_view)
    check(actions!=null and wrong!=null,"M07 wreck-only scene controller")
    if actions==null or wrong==null:
        for entry in detached:
            (entry["model"] as Node3D).free()
        rebuilt.free()
        wrong_view.free()
        return
    check(BattleTerrain.ensure_landing_actions(rebuilt)==actions,"M07 controller installation is idempotent")
    check(not wrong.adopt_wreck(detached[0]),"M07 wreck cannot cross viewer")
    wrong_view.free()
    var cells: Dictionary=rebuilt.get_meta("public_cells")
    var hidden_cell: Vector2i=detached[0]["cell"]
    cells[hidden_cell]["visible"]=false
    rebuilt.set_meta("public_cells",cells)
    check(not actions.adopt_wreck(detached[0]),"M07 hidden water wreck rejected")
    cells[hidden_cell]["visible"]=true
    rebuilt.set_meta("public_cells",cells)
    var tampered: Dictionary=detached[0].duplicate()
    tampered["elapsed"]=0.5
    check(not actions.adopt_wreck(tampered),"M07 inconsistent sink phase rejected")
    tampered["elapsed"]="invalid"
    check(not actions.adopt_wreck(tampered),"M07 malformed elapsed rejected")
    var position_before: Vector3=wreck.position
    wreck.position.x+=BattleTerrain.CELL
    check(not actions.adopt_wreck(detached[0]),"M07 off-cell wreck rejected")
    wreck.position=position_before
    var first_ok: bool=actions.adopt_wreck(detached[0])
    var second_ok: bool=actions.adopt_wreck(detached[1])
    check(first_ok and second_ok,"M07 accepts two original public wrecks")
    if not first_ok or not second_ok:
        for entry in detached:
            var unused: Node3D=entry["model"] as Node3D
            if unused.get_parent()==null:
                unused.free()
        rebuilt.free()
        return
    check(not actions.adopt_wreck(detached[2]),"M07 bounded two-wreck capacity")
    check(not actions.adopt_wreck(detached[0]),"M07 already attached wreck rejected")
    (detached[2]["model"] as Node3D).free()
    actions.set_process(false)
    actions.advance_wrecks(NAN)
    actions.advance_wrecks(-1.0)
    check(is_zero_approx(float(wreck.get_meta("m07_sink_phase",-1))),"M07 invalid sink time ignored")
    actions.advance_wrecks(BattleTerrain.LandingActions.SINK_TIME*0.25)
    check(is_equal_approx(float(wreck.get_meta("m07_sink_phase",-1)),0.25) and (wreck.get_node("Buque") as Node3D).position.y<0.0,"M07 partial sinking actual hull movement")
    var carried: Array[Dictionary]=actions.take_wrecks_for_refresh()
    check(carried.size()==2 and actions.wreck_count()==0 and wreck.get_parent()==null,"M07 refresh detaches owned wrecks")
    rebuilt.free()
    var refreshed: Node3D=BattleTerrain.build(after,"",0)
    check(refreshed!=null,"M07 refresh scene rebuild")
    if refreshed==null:
        for entry in carried:
            (entry["model"] as Node3D).free()
        return
    root.add_child(refreshed)
    var resumed:=BattleTerrain.ensure_landing_actions(refreshed)
    if resumed==null:
        check(false,"M07 refresh controller")
        for entry in carried:
            (entry["model"] as Node3D).free()
        refreshed.free()
        return
    for entry in carried:
        if not resumed.adopt_wreck(entry):
            check(false,"M07 same viewer resume accepts original phase")
            (entry["model"] as Node3D).free()
    check(resumed.wreck_count()==2,"M07 restored two wrecks")
    if resumed.wreck_count()!=2:
        refreshed.free()
        return
    resumed.set_process(false)
    check(is_equal_approx(float(wreck.get_meta("m07_sink_phase",-1)),0.25),"M07 resumes exact sink phase")
    resumed.advance_wrecks(100.0)
    check(is_equal_approx(float(wreck.get_meta("m07_sink_phase",-1)),0.5) and resumed.wreck_count()==2,"M07 delayed frame presents intermediate sink")
    var second: Node3D=detached[1]["model"] as Node3D
    var refreshed_cells: Dictionary=refreshed.get_meta("public_cells")
    refreshed_cells[detached[1]["cell"]]["visible"]=false
    refreshed.set_meta("public_cells",refreshed_cells)
    resumed.advance_wrecks(0.0)
    check(resumed.wreck_count()==1 and second.get_parent()==null and second.is_queued_for_deletion(),"M07 wreck disappears when no longer public")
    resumed.advance_wrecks(BattleTerrain.LandingActions.SINK_TIME)
    check(resumed.wreck_count()==0 and wreck.get_parent()==null and wreck.is_queued_for_deletion(),"M07 completed sink removes and frees original model")
    check(refreshed.find_child("EfectoHundimientoM07_*",false,false)==null,"M07 no ghost wreck after completion")
    check(after==after_before,"M07 wreck lifecycle never changes confirmed state")
    refreshed.free()
    print("M07 WRECK: actual lethal attacks, same-node sink, cap, fog, viewer and refresh lifecycle")

# End-to-end proof: the actual native view prepares and confirms orders
# through TouchBoard. Session produces the independent expected state.
func check_live_orders(sea: Array) -> void:
    var origin:=Vector2i(1,2)
    var destination:=Vector2i(2,2)
    var target:=Vector2i(3,2)
    var distant:=Vector2i(9,7)
    var board: Control=Board.new()
    board.set("autosave_enabled",false)
    board.set("ai_enabled",false)
    root.add_child(board)
    board.set("autosave_enabled",false)
    board.set("ai_enabled",false)
    board.set("require_order_confirmation",true)
    var baseline: Dictionary=BattleSession.start([
        Roles.make_unit("M07-live",0,origin,"landing_ship"),
        Roles.make_unit("M07-enemy",1,target,"patrol"),
        Roles.make_unit("M07-hidden",1,distant,"landing_ship")],sea,0,true)
    var expected: Dictionary=BattleSession.move(baseline,"M07-live",destination)
    check(bool(expected.get("valid",false)),"M07 live move reference")
    if not bool(expected.get("valid",false)):
        board.free()
        return
    board.set("state",baseline.duplicate(true))
    board.set("selected_id","")
    var view: Control=LiveView.new()
    root.add_child(view)
    await process_frame
    if not view.open_from_board(board):
        check(false,"M07 actual live map opens")
        view.free()
        board.free()
        return
    var scene: Node3D=view.get("_scene") as Node3D
    var actions:=scene.get_node_or_null("M07_AccionesBatalla") as BattleTerrain.LandingActions
    var model:=scene.get_node_or_null("Unidad3D_M07-live") as Node3D
    check(actions!=null and model!=null,"M07 actual live visible model")
    if actions==null or model==null:
        view.free()
        board.free()
        return
    var start: Vector3=model.position
    check(not scene.has_node("Unidad3D_M07-hidden"),"M07 hidden opponent never rendered in live view")
    check(view.tap_battle_cell(origin) and view.tap_battle_cell(destination),"M07 live preview via actual map taps")
    check(board.get("state")==baseline and not actions.moving(),"M07 preview does not animate or commit")
    view.call("_cancel_3d_order")
    check(board.get("state")==baseline and not actions.moving(),"M07 cancel has no effect")
    check(view.tap_battle_cell(destination),"M07 stale-preview setup")
    board.set("selected_id","")
    view.call("_confirm_3d_order")
    scene=view.get("_scene") as Node3D
    actions=scene.get_node_or_null("M07_AccionesBatalla") as BattleTerrain.LandingActions
    check(actions!=null and not actions.moving() and board.get("state")==baseline,"M07 stale order cannot start effects")
    check(view.tap_battle_cell(origin) and view.tap_battle_cell(destination) and view.tap_battle_cell(destination),"M07 confirm actual movement through map")
    check(board.get("state")==expected["state"],"M07 confirmed live move exactly equals Session")
    scene=view.get("_scene") as Node3D
    actions=scene.get_node_or_null("M07_AccionesBatalla") as BattleTerrain.LandingActions
    model=scene.get_node_or_null("Unidad3D_M07-live") as Node3D
    check(actions!=null and model!=null and actions.moving(),"M07 confirmed order invokes sailing controller")
    if actions!=null and model!=null:
        actions.set_process(false)
        var end: Vector3=BattleTerrain.world_at(destination)+Vector3(0,BattleTerrain.WATER_LEVEL-0.04,0)
        var wake:=model.get_node("Estela") as Node3D
        check(model.position.is_equal_approx(start) and wake.visible,"M07 live waterline and wake")
        actions.advance(100.0)
        check(actions.moving() and model.position.is_equal_approx(start.lerp(end,0.5)),"M07 live slow frame preserves navigation")
        await capture_m07_live(view,actions,board,"m07-live-move",model.position)
        actions.advance(BattleTerrain.LandingActions.MOVE_TIME)
        check(not actions.moving() and model.position.is_equal_approx(end) and not wake.visible,"M07 live destination and cleanup")
        check(board.get("state")==expected["state"],"M07 sailing cosmetics preserve state")

    # Hostile ship takes confirmed nonlethal damage, then a separate
    # lethal fixture tests real ownership transfer and subsequent refresh.
    view.call("close_view")
    var units: Array=[
        Roles.make_unit("M07-shooter",0,destination,"patrol"),
        Roles.make_unit("M07-target",1,target,"landing_ship"),
        Roles.make_unit("M07-next",0,Vector2i(1,3),"patrol"),
        Roles.make_unit("M07-hidden",1,distant,"landing_ship")]
    var combat: Dictionary=BattleSession.start(units,sea,0,true)
    var attack: Dictionary=BattleSession.attack(combat,"M07-shooter","M07-target")
    check(bool(attack.get("valid",false)),"M07 live attack reference")
    if not bool(attack.get("valid",false)):
        view.free()
        board.free()
        return
    board.set("state",combat.duplicate(true))
    board.set("selected_id","")
    if not view.open_from_board(board):
        check(false,"M07 live combat opens")
        view.free()
        board.free()
        return
    check(view.tap_battle_cell(destination) and view.tap_battle_cell(target),"M07 attack preview")
    check(board.get("state")==combat,"M07 preview leaves hostile ship untouched")
    check(view.tap_battle_cell(target),"M07 confirm actual attack")
    check(board.get("state")==attack["state"],"M07 actual attack equals Session")
    scene=view.get("_scene") as Node3D
    actions=scene.get_node_or_null("M07_AccionesBatalla") as BattleTerrain.LandingActions
    model=scene.get_node_or_null("Unidad3D_M07-target") as Node3D
    check(actions!=null and model!=null and actions.hit_count()==1,"M07 confirmed hit invokes target FX")
    if actions!=null and model!=null:
        actions.set_process(false)
        var impact:=model.get_node("Buque/Impactos") as Node3D
        actions.advance(100.0)
        check(actions.hit_count()==1 and impact.visible,"M07 live slow frame preserves impact")
        await capture_m07_live(view,actions,board,"m07-live-impact",model.position)
        actions.advance(BattleTerrain.LandingActions.HIT_TIME)
        check(actions.hit_count()==0 and not impact.visible,"M07 live impact cleans up")
        check(board.get("state")==attack["state"],"M07 live hit preserves authoritative state")

    view.call("close_view")
    units[1]["hp"]=1
    var lethal: Dictionary=BattleSession.start(units,sea,0,true)
    var expected_lethal: Dictionary=BattleSession.attack(lethal,"M07-shooter","M07-target")
    check(bool(expected_lethal.get("valid",false)),"M07 live lethal reference")
    if not bool(expected_lethal.get("valid",false)):
        view.free()
        board.free()
        return
    board.set("state",lethal.duplicate(true))
    board.set("selected_id","")
    if not view.open_from_board(board):
        check(false,"M07 live lethal scene opens")
        view.free()
        board.free()
        return
    scene=view.get("_scene") as Node3D
    var prior:=scene.get_node_or_null("Unidad3D_M07-target") as Node3D
    check(prior!=null,"M07 previously visible lethal target")
    if prior==null:
        view.free()
        board.free()
        return
    var prior_id: int=prior.get_instance_id()
    check(view.tap_battle_cell(destination) and view.tap_battle_cell(target),"M07 lethal preview")
    check(board.get("state")==lethal and not scene.has_node("EfectoHundimientoM07_M07-target"),"M07 lethal preview creates no wreck")
    check(view.tap_battle_cell(target),"M07 confirm lethal attack")
    check(board.get("state")==expected_lethal["state"],"M07 live lethal state equals Session")
    scene=view.get("_scene") as Node3D
    actions=scene.get_node_or_null("M07_AccionesBatalla") as BattleTerrain.LandingActions
    var wreck:=scene.get_node_or_null("EfectoHundimientoM07_M07-target") as Node3D
    check(actions!=null and wreck!=null and actions.wreck_count()==1,"M07 confirmed live sinking")
    if actions!=null and wreck!=null:
        actions.set_process(false)
        check(wreck.get_instance_id()==prior_id and not scene.has_node("Unidad3D_M07-target"),"M07 live wreck retains exact old node, no unit ghost")
        check(not wreck.has_meta("cell") and not wreck.has_meta("faction") and not wreck.has_meta("selected"),"M07 live wreck is not selectable")
        var inspection_ring: MeshInstance3D=view.get("_cursor") as MeshInstance3D
        check(inspection_ring!=null and not inspection_ring.visible,"M07 inherited inspection ring hidden on sinking cell")
        actions.advance_wrecks(BattleTerrain.LandingActions.SINK_TIME*0.25)
        var phase: float=float(wreck.get_meta("m07_sink_phase",-1))
        await capture_m07_live(view,actions,board,"m07-live-sinking",wreck.position)
        check(view.inspect_cell(target,false),"M07 wreck cell remains inspectable by explicit user action")
        var new_ring: MeshInstance3D=view.get("_cursor") as MeshInstance3D
        check(new_ring!=null and new_ring.visible,"M07 explicit inspection restores ordinary map cursor")
        check(board.get("state")==expected_lethal["state"],"M07 inspecting wreck cell changes no state")
        # Exercise the same-board rebuild used by automatic presentation.
        view.call("_refresh_from_board",true)
        scene=view.get("_scene") as Node3D
        actions=scene.get_node_or_null("M07_AccionesBatalla") as BattleTerrain.LandingActions
        wreck=scene.get_node_or_null("EfectoHundimientoM07_M07-target") as Node3D
        check(actions!=null and wreck!=null and wreck.get_instance_id()==prior_id and is_equal_approx(float(wreck.get_meta("m07_sink_phase",-1)),phase),"M07 generic refresh keeps exact existing sinking node and phase")
        check(board.get("state")==expected_lethal["state"],"M07 generic refresh remains read-only")
        if actions!=null and wreck!=null:
            actions.set_process(false)
        var next: Dictionary=BattleSession.move(expected_lethal["state"],"M07-next",Vector2i(2,3))
        check(bool(next.get("valid",false)),"M07 live followup reference")
        if bool(next.get("valid",false)):
            check(view.tap_battle_cell(Vector2i(1,3)) and view.tap_battle_cell(Vector2i(2,3)) and view.tap_battle_cell(Vector2i(2,3)),"M07 next real order refreshes scene")
            check(board.get("state")==next["state"],"M07 next order equals Session")
            scene=view.get("_scene") as Node3D
            actions=scene.get_node_or_null("M07_AccionesBatalla") as BattleTerrain.LandingActions
            wreck=scene.get_node_or_null("EfectoHundimientoM07_M07-target") as Node3D
            check(actions!=null and wreck!=null and wreck.get_instance_id()==prior_id and is_equal_approx(float(wreck.get_meta("m07_sink_phase",-1)),phase),"M07 live refresh preserves original sink phase")
            if actions!=null and wreck!=null:
                actions.set_process(false)
                actions.advance_wrecks(BattleTerrain.LandingActions.SINK_TIME)
                actions.advance_wrecks(BattleTerrain.LandingActions.SINK_TIME)
                check(actions.wreck_count()==0 and not scene.has_node("EfectoHundimientoM07_M07-target"),"M07 live sink completely clears")
                check(board.get("state")==next["state"],"M07 live sink leaves state unchanged")
    # A new snapshot where the unit has revived must not inherit a wreck.
    # This also guards same-board scenario replacement with reused unit IDs.
    view.call("close_view")
    board.set("state",lethal.duplicate(true))
    board.set("selected_id","")
    if view.open_from_board(board):
        check(view.tap_battle_cell(destination) and view.tap_battle_cell(target) and view.tap_battle_cell(target),"M07 revival fixture confirms a real lethal attack")
        scene=view.get("_scene") as Node3D
        var discarded:=scene.get_node_or_null("EfectoHundimientoM07_M07-target") as Node3D
        check(discarded!=null,"M07 revival fixture has original wreck")
        var revived: Dictionary=lethal.duplicate(true)
        board.set("state",revived)
        view.call("_refresh_from_board",true)
        scene=view.get("_scene") as Node3D
        check(scene.get_node_or_null("EfectoHundimientoM07_M07-target")==null and not is_instance_valid(discarded),"M07 revived unit discards old wreck")
        check(scene.get_node_or_null("Unidad3D_M07-target")!=null and board.get("state")==revived,"M07 revival scene keeps actual live unit and state")
    view.call("close_view")
    view.free()
    board.free()
    print("M07 LIVE ORDERS: actual map preview, cancel, stale, confirmed move, hit, sink and refresh")

func capture_m07_live(view: Control, actions: BattleTerrain.LandingActions, board: Control, label: String, focus: Vector3) -> void:
    var before: Dictionary=board.get("state").duplicate(true)
    actions.set_process(false)
    var viewport: SubViewport=view.get("preview") as SubViewport
    var holder: SubViewportContainer=view.get("holder") as SubViewportContainer
    var camera: Camera3D=view.get("camera") as Camera3D
    var rest_stretch: bool=holder.stretch
    var rest_shrink: int=holder.stretch_shrink
    var rest_viewport: Vector2i=viewport.size
    var rest_update: int=viewport.render_target_update_mode
    var rest_transform: Transform3D=camera.transform
    var rest_size: float=camera.size
    holder.stretch=false
    await process_frame
    await process_frame
    viewport.size=Vector2i(900,650)
    viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    camera.size=6.0
    camera.position=focus+Vector3(4.0,5.8,4.0)
    camera.look_at(focus)
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var image: Image=viewport.get_texture().get_image()
    var folder: String=ProjectSettings.globalize_path("res://build/qa/m07-diagnostics")
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"M07 live capture directory")
    check(image!=null and not image.is_empty() and image.get_size()==Vector2i(900,650),"M07 actual live framebuffer "+label)
    if image!=null and not image.is_empty():
        check(image.save_png(folder+"/"+label+".png")==OK,"M07 actual live capture "+label)
    camera.transform=rest_transform
    camera.size=rest_size
    viewport.render_target_update_mode=rest_update
    holder.stretch_shrink=rest_shrink
    holder.stretch=rest_stretch
    if rest_stretch:
        view.call_deferred("_sync_viewport_size")
    else:
        viewport.size=rest_viewport
    check(board.get("state")==before,"M07 framebuffer capture is read-only "+label)

# The real board advances one AI action and emits its committed receipt.
# Presentation must not invent impacts from a later replacement snapshot.
func check_observed_ai_attack(sea: Array) -> void:
    for mode in ["hit","sink","hidden_sink","replaced","first","fast","fast_sink","disabled_receipt","switch","mutated_hit","mutated_defeat","hidden_sync","unchanged_sync","mutated_role","mutated_faction","mutated_cell","mutated_type","mutated_missing","mutated_duplicate"]:
        var victim: Dictionary=Roles.make_unit("M07-ai-target",0,Vector2i(2,3),"landing_ship")
        if mode in ["sink","hidden_sink","fast_sink"]:
            victim["hp"]=1
        var enemy: Dictionary=Roles.make_unit("M07-ai-patrol",1,Vector2i(3,3),"patrol")
        # Visible defeat needs independent friendly sight after HP reaches 0.
        # The distant reserve intentionally leaves the destroyed cell hidden.
        var reserve_cell:=Vector2i(2,5) if mode in ["sink","fast_sink","mutated_defeat"] else Vector2i(9,7)
        var reserve: Dictionary=Roles.make_unit("M07-ai-reserve",0,reserve_cell,"patrol")
        var before: Dictionary=BattleSession.start([victim,enemy,reserve],sea,0 if mode=="first" else 1,true)
        var ai_before: Dictionary=before
        if mode=="first":
            var turn: Dictionary=BattleSession.end_turn(before)
            check(turn.get("valid",false),"M07 first AI attack reference end turn")
            if not turn.get("valid",false):
                continue
            ai_before=turn["state"]
        var expected: Dictionary=AI.step(ai_before)
        check(expected.get("valid",false) and expected.get("action")=="attack" and expected.get("defender_id")=="M07-ai-target","M07 deterministic actual AI attack fixture "+mode)
        if not expected.get("valid",false) or expected.get("action")!="attack" or expected.get("defender_id")!="M07-ai-target":
            continue
        var public_after: Dictionary=BattleVisibility.visible_cells(expected["state"],0)
        check(public_after.has(Vector2i(2,3))!=(mode=="hidden_sink"),"M07 AI postcombat visibility fixture "+mode)
        var board: Control=Board.new()
        board.set("autosave_enabled",false)
        root.add_child(board)
        board.set_process(false)
        board.set("autosave_enabled",false)
        board.set("ai_enabled",true)
        board.set("ai_detailed",mode not in ["fast","fast_sink"])
        board.set("state",before.duplicate(true))
        board.set("selected_id","")
        var view: Control=LiveView.new()
        root.add_child(view)
        if not view.open_from_board(board):
            check(false,"M07 AI live view opens "+mode)
            view.free()
            board.free()
            continue
        var scene: Node3D=view.get("_scene") as Node3D
        var prior: Node3D=scene.get_node_or_null("Unidad3D_M07-ai-target") as Node3D
        check(prior!=null,"M07 AI prior public target "+mode)
        if prior==null:
            view.free()
            board.free()
            continue
        var original_id: int=prior.get_instance_id()
        if mode=="first":
            board.set("ai_detailed",true)
            board.call("finish_turn")
            check(bool(board.get("_ai_running")) and board.get("state")==ai_before,"M07 actual turn change starts AI before scene refresh")
            check(int((view.get("_state_snapshot") as Dictionary)["faction"])==0,"M07 first attack starts from older human-turn presentation")
        else:
            check(bool(board.call("_begin_ai_turn")),"M07 starts actual board AI "+mode)
        check(bool(board.call("_advance_ai_action")),"M07 commits actual AI attack "+mode)
        check(board.get("state")==expected["state"],"M07 AI authoritative state matches independent engine "+mode)
        check((view.get("_m07_ai_receipt") as Dictionary).is_empty()==(mode in ["fast","fast_sink"]),"M07 only detailed AI records an observed receipt "+mode)
        var presented_state: Dictionary=expected["state"]
        if mode=="disabled_receipt":
            # Isolate consumption guard while the exact same action state remains.
            # The separate switch case exercises the actual mode-change method.
            board.set("ai_detailed",false)
        elif mode=="switch":
            # Independent reference for the rest of this classic AI turn.
            for action_index in range((before["units"] as Array).size()*2-1):
                if int(presented_state.get("winner",-1))!=-1:
                    break
                var next: Dictionary=AI.step(presented_state)
                if not next.get("valid",false):
                    break
                presented_state=next["state"]
            if int(presented_state.get("winner",-1))==-1:
                var ended: Dictionary=BattleSession.end_turn(presented_state)
                check(ended.get("valid",false),"M07 switch reference end turn")
                if ended.get("valid",false):
                    presented_state=ended["state"]
            board.call("set_ai_detailed",false)
            check(not bool(board.get("_ai_running")) and not bool(board.get("ai_detailed")),"M07 actual switch drains the AI phase")
            check(board.get("state")==presented_state,"M07 switch matches independent authoritative turn")
        if mode=="replaced":
            # Equality is insufficient: a replaced snapshot must not
            # impersonate the exact action event.
            board.set("state",expected["state"].duplicate(true))
        if mode in ["mutated_role","mutated_faction","mutated_cell","mutated_type","mutated_missing","mutated_duplicate"]:
            # Exercise the structural guard on the exact event before
            # handing any malformed fixture to the real scene renderer.
            var live: Dictionary=board.get("state")
            var receipt: Dictionary=view.get("_m07_ai_receipt")
            check(is_same(live,receipt.get("after")),"M07 structural mutation retains committed identity "+mode)
            var units: Array=live["units"]
            for index in range(units.size()):
                var unit: Dictionary=units[index]
                if unit.get("id")!="M07-ai-target":
                    continue
                match mode:
                    "mutated_role": unit["role"]="patrol"
                    "mutated_faction": unit["faction"]=1
                    "mutated_cell": unit["pos"]=Vector2i(1,3)
                    "mutated_type": unit["hp"]=str(unit["hp"])
                    "mutated_missing": units.remove_at(index)
                    "mutated_duplicate": units.append(unit.duplicate(true))
                break
            var invalid: Dictionary=live.duplicate(true)
            check(invalid!=expected["state"],"M07 structural fixture differs from confirmed action "+mode)
            var rejected: Dictionary=view.call("_consume_m07_ai_attack",live)
            check(rejected.is_empty() and (view.get("_m07_ai_receipt") as Dictionary).is_empty(),"M07 structural mutation retires receipt "+mode)
            check(live==invalid,"M07 structural rejection is read-only "+mode)
            # Restore the legal result independently; no invalid state is
            # ever supplied to the renderer or used as gameplay evidence.
            board.set("state",expected["state"].duplicate(true))
        if mode in ["hidden_sync","unchanged_sync"]:
            # A suppressed sync must retire its receipt even when the board
            # later returns to the exact committed Dictionary identity.
            var committed: Dictionary=board.get("state")
            if mode=="hidden_sync":
                board.set("_ai_last_action_observable",false)
            else:
                board.set("state",(view.get("_state_snapshot") as Dictionary).duplicate(true))
            view.sync_live_battle(100)
            check((view.get("_m07_ai_receipt") as Dictionary).is_empty(),"M07 skipped sync retires pending receipt "+mode)
            board.set("state",committed)
            board.set("_ai_last_action_observable",true)
        if mode in ["mutated_hit","mutated_defeat"]:
            # Deliberately corrupt only the fixture after the real committed
            # event. The board retains the exact Dictionary identity.
            var live: Dictionary=board.get("state")
            var receipt: Dictionary=view.get("_m07_ai_receipt")
            check(is_same(live,receipt.get("after")),"M07 mutation uses exact committed identity "+mode)
            for unit in live["units"]:
                if unit.get("id")=="M07-ai-target":
                    check(int(unit["hp"])>1,"M07 mutation starts from nonlethal confirmed hit "+mode)
                    unit["hp"]=0 if mode=="mutated_defeat" else maxi(1,int(unit["hp"])-1)
            presented_state=live.duplicate(true)
            check(presented_state!=expected["state"],"M07 fixture differs from confirmed result "+mode)
        view.sync_live_battle(101)
        scene=view.get("_scene") as Node3D
        var actions:=scene.get_node_or_null("M07_AccionesBatalla") as BattleTerrain.LandingActions
        if mode in ["hidden_sink","fast_sink","mutated_defeat"]:
            check(scene.get_node_or_null("EfectoHundimientoM07_M07-ai-target")==null and not is_instance_valid(prior),"M07 non-replayed defeat removes model without exposing wreck "+mode)
            check(scene.get_node_or_null("Unidad3D_M07-ai-target")==null,"M07 non-replayed defeat no live ghost "+mode)
            check(actions==null or actions.wreck_count()==0,"M07 non-replayed defeat creates no active wreck "+mode)
        else:
            check(actions!=null,"M07 AI playback controller "+mode)
        if actions!=null:
            actions.set_process(false)
            if mode=="sink":
                var wreck: Node3D=scene.get_node_or_null("EfectoHundimientoM07_M07-ai-target") as Node3D
                check(wreck!=null and wreck.get_instance_id()==original_id and actions.wreck_count()==1,"M07 actual AI defeat reuses prior public node")
                check(scene.get_node_or_null("Unidad3D_M07-ai-target")==null,"M07 AI defeat no live ghost")
                actions.advance_wrecks(BattleTerrain.LandingActions.SINK_TIME*0.25)
                if wreck!=null:
                    await capture_m07_live(view,actions,board,"m07-ai-sinking",wreck.position)
                actions.advance_wrecks(BattleTerrain.LandingActions.SINK_TIME)
                actions.advance_wrecks(BattleTerrain.LandingActions.SINK_TIME)
                check(actions.wreck_count()==0,"M07 AI sink completes")
            elif mode in ["hit","first"]:
                var model: Node3D=scene.get_node_or_null("Unidad3D_M07-ai-target") as Node3D
                check(actions.hit_count()==1 and model!=null,"M07 actual AI hit playback")
                if model!=null:
                    actions.advance(0.10)
                    check((model.get_node("Buque/Impactos") as Node3D).visible,"M07 actual AI impact visible")
                    await capture_m07_live(view,actions,board,"m07-ai-first-impact" if mode=="first" else "m07-ai-impact",model.position)
                actions.advance(1.0)
                check(actions.hit_count()==0,"M07 AI impact completes")
            else:
                check(actions.hit_count()==0 and actions.wreck_count()==0,"M07 suppressed AI action cannot replay stale receipt "+mode)
        check((view.get("_m07_ai_receipt") as Dictionary).is_empty(),"M07 AI receipt consumed once "+mode)
        view.sync_live_battle(102)
        check(board.get("state")==presented_state,"M07 AI presentation never mutates state "+mode)
        view.call("close_view")
        check(not board.is_connected("tactical_action_committed",Callable(view,"_record_m07_ai_attack")),"M07 AI observer disconnected on close "+mode)
        view.free()
        board.free()
    print("M07 AI ATTACKS: observed hit/sink, hidden defeat, first-turn attack, exact receipt and disconnect; fast mode and real mode switch suppress replay")
    print("M07 AI RECEIPT INTEGRITY: two HP mutations, six structural mutations, two suppressed syncs")

# Real AI chooses its own legal destination. The small movement budget
# is a test fixture only, not an alteration of the commercial M07 profile.
func check_observed_ai_navigation(sea: Array) -> void:
    for mode in ["adjacent","arrival","long","fast","disabled_receipt","mutated"]:
        var origin:=Vector2i(5,3)
        var observer: Dictionary=Roles.make_unit("M07-watch",0,Vector2i(2,3),"patrol")
        observer["vision"]=2 if mode=="arrival" else 5
        var ship: Dictionary=Roles.make_unit("M07-ai-sail",1,origin,"landing_ship")
        ship["move_points"]=3 if mode=="long" else 1
        ship["vision"]=5
        var initial: Dictionary=BattleSession.start([observer,ship],sea,1,true)
        var expected: Dictionary=AI.step(initial)
        check(expected.get("valid",false) and expected.get("action")=="move" and expected.get("unit_id")=="M07-ai-sail" and expected.get("destination") is Vector2i,"M07 actual AI navigation fixture "+mode)
        if not expected.get("valid",false) or expected.get("action")!="move" or expected.get("unit_id")!="M07-ai-sail" or not expected.get("destination") is Vector2i:
            continue
        var target: Vector2i=expected["destination"]
        var steps: int=absi(target.x-origin.x)+absi(target.y-origin.y)
        check(steps>1 if mode=="long" else steps==1,"M07 actual movement distance fixture "+mode)
        var board: Control=Board.new()
        board.set("autosave_enabled",false)
        root.add_child(board)
        board.set_process(false)
        board.set("autosave_enabled",false)
        board.set("ai_enabled",true)
        board.set("ai_detailed",mode!="fast")
        board.set("state",initial.duplicate(true))
        board.set("selected_id","")
        var view: Control=LiveView.new()
        root.add_child(view)
        if not view.open_from_board(board):
            check(false,"M07 AI navigation opens "+mode)
            view.free()
            board.free()
            continue
        var scene: Node3D=view.get("_scene") as Node3D
        var old: Node3D=scene.get_node_or_null("Unidad3D_M07-ai-sail") as Node3D
        check((old==null)==(mode=="arrival"),"M07 AI prior public contact "+mode)
        var world: Vector3=BattleTerrain.world_at(origin)+Vector3(0,BattleTerrain.WATER_LEVEL-0.04,0)
        check(bool(board.call("_begin_ai_turn")) and bool(board.call("_advance_ai_action")),"M07 real AI commits navigation "+mode)
        check(board.get("state")==expected["state"],"M07 AI navigation matches independent engine "+mode)
        var receipt: Dictionary=view.get("_m07_ai_receipt")
        check(receipt.is_empty()!=(mode in ["adjacent","disabled_receipt","mutated"]),"M07 records only detailed previously public adjacent navigation "+mode)
        if mode=="disabled_receipt":
            board.set("ai_detailed",false)
        var presented_state: Dictionary=expected["state"]
        if mode=="mutated":
            var live: Dictionary=board.get("state")
            check(is_same(live,receipt.get("after")),"M07 movement mutation retains exact identity")
            for unit in live["units"]:
                if unit.get("id")=="M07-ai-sail":
                    unit["hp"]=int(unit["hp"])-1
            presented_state=live.duplicate(true)
            check(presented_state!=expected["state"],"M07 movement fixture differs from confirmed result")
        view.sync_live_battle(201)
        scene=view.get("_scene") as Node3D
        var actions:=scene.get_node_or_null("M07_AccionesBatalla") as BattleTerrain.LandingActions
        var model:=scene.get_node_or_null("Unidad3D_M07-ai-sail") as Node3D
        check(actions!=null and model!=null,"M07 public destination rendered "+mode)
        if actions!=null and model!=null:
            actions.set_process(false)
            var end: Vector3=BattleTerrain.world_at(target)+Vector3(0,BattleTerrain.WATER_LEVEL-0.04,0)
            var wake:=model.get_node("Estela") as Node3D
            if mode=="adjacent":
                check(actions.moving() and model.position.is_equal_approx(world) and wake.visible,"M07 actual public AI sailing starts")
                check(not actions.play_observed_move("M07-ai-sail",origin,world),"M07 duplicate active observed move rejected")
                check(not actions.play_move("M07-ai-sail",origin,world),"M07 own-only API still rejects enemy move")
                actions.advance(BattleTerrain.LandingActions.MOVE_TIME*0.5)
                check(model.position.is_equal_approx(world.lerp(end,0.5)),"M07 actual AI halfway frame")
                await capture_m07_live(view,actions,board,"m07-ai-navigation",model.position)
                actions.advance(BattleTerrain.LandingActions.MOVE_TIME)
                check(not actions.moving() and model.position.is_equal_approx(end) and not wake.visible,"M07 AI sailing cleans up")
                check(not actions.play_observed_move("M07-ai-sail",origin,world+Vector3(1,0,0)),"M07 wrong observed origin rejected")
                var cells: Dictionary=scene.get_meta("public_cells")
                cells[origin]["visible"]=false
                scene.set_meta("public_cells",cells)
                check(not actions.play_observed_move("M07-ai-sail",origin,world),"M07 observed move rejects now-hidden origin")
            else:
                check(not actions.moving() and model.position.is_equal_approx(end) and not wake.visible,"M07 no replay for hidden, long or fast movement "+mode)
        check((view.get("_m07_ai_receipt") as Dictionary).is_empty(),"M07 navigation receipt consumed once "+mode)
        check(board.get("state")==presented_state,"M07 AI navigation is read-only "+mode)
        view.call("close_view")
        view.free()
        board.free()
    print("M07 AI NAVIGATION: real observed adjacent movement, hidden arrival and unknown long-route rejection; fast mode suppresses wake")
    print("M07 AI MOVE INTEGRITY: mutated confirmed HP rejected")

func _initialize() -> void:
    preload("res://tests/reduced_models.gd").units()
    call_deferred("_run")

func check(value: bool, label: String) -> void:
    if not value:
        failures+=1
        push_error("M07: "+label)

func _key(v: Vector3) -> String:
    return "%d,%d,%d"%[roundi(v.x*100000.0),roundi(v.y*100000.0),roundi(v.z*100000.0)]

func check_closed(part: MeshInstance3D, expected_triangles: int, min_volume: float) -> void:
    var faces: PackedVector3Array=part.mesh.get_faces()
    check(faces.size()==expected_triangles*3,"Expected triangles: "+str(part.name))
    var edges: Dictionary={}
    var volume: float=0.0
    for i in range(0,faces.size(),3):
        var a: Vector3=faces[i]
        var b: Vector3=faces[i+1]
        var c: Vector3=faces[i+2]
        check((b-a).cross(c-a).length()>0.00001,"Nondegenerate facet")
        volume+=a.dot(b.cross(c))/6.0
        for pair in [[a,b],[b,c],[c,a]]:
            var u: String=_key(pair[0])
            var v: String=_key(pair[1])
            var key: String=u+"|"+v if u<v else v+"|"+u
            var orientation: int=1 if u<v else -1
            var counts: Vector2i=edges.get(key,Vector2i.ZERO)
            edges[key]=counts+Vector2i(1,orientation)
    for counts in edges.values():
        check(counts==Vector2i(2,0),"Closed consistently oriented "+str(part.name))
    check(volume < -min_volume,"Outward clockwise volume: "+str(part.name))

func check_hull(model: Node3D) -> void:
    var part := model.get_node("Buque/CascoBiselado") as MeshInstance3D
    check(part!=null and part.mesh!=null and part.mesh.get_surface_count()==1,"Hull surface exists before reading attributes")
    if part==null or part.mesh==null or part.mesh.get_surface_count()!=1:
        return
    check_closed(part,92,1.0)
    var colors: PackedColorArray=part.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
    var hull_mat: StandardMaterial3D=part.material_override as StandardMaterial3D
    check(colors.size()==part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size(),"Hull color per vertex")
    check(hull_mat.vertex_color_use_as_albedo,"Hull lower finish enabled")
    var dark_seen: bool=false
    var steel_seen: bool=false
    for color in colors:
        dark_seen=dark_seen or color.is_equal_approx(Art.HULL_LOWER)
        steel_seen=steel_seen or color.is_equal_approx(Art.STEEL)
    check(dark_seen and steel_seen,"Hull lower and upper color zones")
    check(part.get_aabb().size.z>3.0 and part.get_aabb().size.x>1.8,"Broad transport footprint")
    for label in ["BloquePopa","Puente","TechoPuente"]:
        check_closed(model.get_node("Buque/"+label) as MeshInstance3D,28,0.01)
    var bridge := model.get_node("Buque/Puente") as MeshInstance3D
    var limits: AABB=bridge.get_aabb()
    for n in range(3):
        var pane := model.get_node("Buque/CristalFrontal_%d"%n) as MeshInstance3D
        var bounds: AABB=pane.get_aabb()
        check(absf(pane.position.x-bridge.position.x)+bounds.size.x*0.5<=limits.size.x*0.5-0.045,"Glass fits unchamfered front")
        check(pane.position.z+bounds.end.z>=bridge.position.z+limits.position.z,"Front glazing contacts bridge")
    for side in [-1,1]:
        var wall := model.get_node("Buque/Borda_%d"%side) as MeshInstance3D
        var shoulder := model.get_node("Buque/HombroProa_%d"%side) as MeshInstance3D
        check(wall.position.y+wall.get_aabb().position.y<0.46,"Sidewall grounded on hull")
        check(shoulder.position.y+shoulder.get_aabb().position.y<0.46,"Bow shoulder grounded")
        check_closed(wall,36,0.10)
        var band:=model.get_node("Buque/BandaFaccion_%d"%side) as MeshInstance3D
        check_closed(band,36,0.003)
        _check_side_contact(wall,side,0.0,0.18)
        _check_side_contact(band,side,0.010,0.018)
        var aft:=model.get_node("Buque/CristalPopa_%d"%side) as MeshInstance3D
        check(aft.position.z+aft.get_aabb().position.z<=bridge.position.z+limits.end.z,"Aft glazing contacts bridge")
        check(absf(aft.position.x-bridge.position.x)+aft.get_aabb().size.x*0.5<=limits.size.x*0.5-0.045,"Aft glazing inside flat face")
        if model.has_node("Buque/RemateBorda_%d"%side):
            var cap:=model.get_node("Buque/RemateBorda_%d"%side) as MeshInstance3D
            check_closed(cap,36,0.006)
            _check_side_contact(cap,side,-0.010,0.16)
            check(cap.position.y+cap.get_aabb().position.y<wall.position.y+wall.get_aabb().end.y,"Top trim embedded")
        for n in range(5):
            if not model.has_node("Buque/Registro_%d_%d"%[side,n]):
                continue
            var hatch:=model.get_node("Buque/Registro_%d_%d"%[side,n]) as MeshInstance3D
            var z_min: float=hatch.get_aabb().position.z
            var z_max: float=hatch.get_aabb().end.z
            var expected_center: float=Art.HATCH_CENTERS[n*2 if not model.has_node("Buque/RemateBorda_%d"%side) else n]
            check(is_equal_approx(z_min,expected_center-Art.HATCH_HALF_WIDTH) and is_equal_approx(z_max,expected_center+Art.HATCH_HALF_WIDTH),"Hatch occupies its assigned planar section")
            for station in Art.SIDE_Z:
                check(float(station)<z_min-0.001 or float(station)>z_max+0.001,"Hatch stays away from hull chine")
            check_closed(hatch,12,0.0002)
            _check_side_contact(hatch,side,0.004,0.018)

func _check_side_contact(part: MeshInstance3D, side: int, offset: float, thickness: float) -> void:
    # Godot 4.3 Mesh.get_faces() goes through TriangleMesh::create(),
    # which snaps each coordinate to 0.0001. Measure the actual rendered
    # surface arrays instead; the original 1e-5 contact gate stays intact.
    # Keep get_faces() for topology checks and a separate collision audit.
    check(part.mesh.get_surface_count()==1,"Side contact requires one actual render surface")
    if part.mesh.get_surface_count()!=1:
        return
    var arrays: Array=part.mesh.surface_get_arrays(0)
    var vertices: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
    check(vertices.size()>=3,"Side contact requires original vertices")
    for local in vertices:
        var vertex: Vector3=part.transform*local
        var outer: float=Art.side_outer(vertex.z)+offset
        var signed_x: float=vertex.x*float(side)
        var error: float=minf(absf(signed_x-outer),absf(signed_x-(outer-thickness)))
        check(error<=0.00001,"Exact render surface contact: %s z=%.9f x=%.9f outer=%.9f error=%.9f"%[part.name,vertex.z,signed_x,outer,error])
    # Quantization can shift both x and z by at most 0.00005 each.
    # Account for the steepest actual side-profile slope, plus the render
    # tolerance. This does not replace or weaken the exact render check.
    var max_slope: float=0.0
    for i in range(1,Art.SIDE_Z.size()):
        max_slope=maxf(max_slope,absf((Art.SIDE_X[i]-Art.SIDE_X[i-1])/(Art.SIDE_Z[i]-Art.SIDE_Z[i-1])))
    var quantized_limit: float=0.00005*(1.0+max_slope)+0.00001
    for local in part.mesh.get_faces():
        var vertex: Vector3=part.transform*local
        var outer: float=Art.side_outer(vertex.z)+offset
        var signed_x: float=vertex.x*float(side)
        var error: float=minf(absf(signed_x-outer),absf(signed_x-(outer-thickness)))
        check(error<=quantized_limit,"Quantized collision surface contact: %s error=%.9f limit=%.9f"%[part.name,error,quantized_limit])

func check_variant(faction: int, lod: int) -> int:
    var model: Node3D=Art.build(faction,lod)
    check_hull(model)
    var paint := model.get_node("Buque/BandaFaccion_1") as MeshInstance3D
    var mat := paint.material_override as StandardMaterial3D
    check(mat.albedo_color.is_equal_approx(Style.faction_color(faction) if faction>=0 else Art.STEEL),"Faction paint")
    var ramp := model.get_node("Buque/Rampa") as Node3D
    var badge:=ramp.get_node("IdentidadProa") as MeshInstance3D
    var badge_mat:=badge.material_override as StandardMaterial3D
    check(badge_mat.albedo_color.is_equal_approx(mat.albedo_color),"Bow identity matches side faction")
    var plate_for_badge:=ramp.get_node("Plataforma") as MeshInstance3D
    check(badge.position.y+badge.get_aabb().end.y>plate_for_badge.position.y+plate_for_badge.get_aabb().position.y,"Bow identity grounded on underside")
    check(is_equal_approx(ramp.rotation.x,PI*0.5),"Closed ramp")
    check(Art.pose(model,"deploy",0.5),"Ramp midpoint")
    check(is_equal_approx(ramp.rotation.x,PI*0.25),"Midpoint rotation")
    check(Art.pose(model,"deploy",1.0) and is_zero_approx(ramp.rotation.x),"Open ramp")
    check((ramp.transform*Vector3(0,0,-0.68)).z < -2.2,"Ramp extends forward")
    check(not Art.pose(model,"deploy",NAN) and is_zero_approx(ramp.rotation.x),"Invalid phase unchanged")
    check(Art.pose(model,"recover",1.0) and is_equal_approx(ramp.rotation.x,PI*0.5),"Recover ramp")
    check(Art.pose(model,"move",0.25),"Move pose")
    var wake:=model.get_node("Estela") as Node3D
    check(wake.visible and wake.scale.z>1.0,"Visible flowing wake during motion")
    for phase in [0.0,1.0]:
        check(Art.pose(model,"move",phase) and wake.visible and wake.scale.is_equal_approx(Vector3.ONE),"Wake remains visible at loop seam")
    Art.pose(model,"move",0.25)
    var wake_shape:=wake.get_node("Espuma_1") as MeshInstance3D
    check(wake_shape.mesh.get_faces().size()==24,"Curved wake geometry")
    var support := model.get_node("Buque/Propulsor_1") as Node3D
    var prop := support.get_node("Rotor") as Node3D
    check(support.rotation==Vector3.ZERO,"Fixed propulsion support")
    check(is_equal_approx(prop.rotation.z,PI*0.5),"Propulsion pose")
    Art.pose(model,"idle",0.0)
    check(not wake.visible and wake.scale==Vector3.ONE and is_zero_approx(prop.rotation.z),"Idle reset")
    var deck := model.get_node("Buque/CubiertaCarga") as MeshInstance3D
    var plate := ramp.get_node("Plataforma") as MeshInstance3D
    for side in [-1,1]:
        var guide:=model.get_node("Buque/GuiaCarga_%d"%side) as MeshInstance3D
        check(guide.position.y+guide.get_aabb().position.y<deck.position.y+deck.get_aabb().end.y,"Cargo guide seated on deck")
    if lod>=8:
        var stern:=model.get_node("Buque/BloquePopa") as MeshInstance3D
        for i in range(2):
            var vent:=model.get_node("Buque/Ventilacion_%d"%i) as MeshInstance3D
            check(vent.position.y+vent.get_aabb().position.y<stern.position.y+stern.get_aabb().end.y,"Vent seated on stern superstructure")
    var deck_mat := deck.material_override as StandardMaterial3D
    var plate_mat := plate.material_override as StandardMaterial3D
    if lod>=8:
        check(deck_mat.albedo_texture!=null and deck_mat.albedo_texture==plate_mat.albedo_texture,"Shared anti-slip texture")
        check(deck_mat.albedo_texture.get_width()==64 and deck_mat.albedo_texture.get_height()==64,"Compact texture")
        check(deck_mat.uv1_triplanar and plate_mat.uv1_triplanar,"Projected finish")
    else:
        check(deck_mat.albedo_texture==null and plate_mat.albedo_texture==null,"Tactical untextured finish")
    Art.pose(model,"deploy",1.0)
    var deck_bounds: AABB=deck.get_aabb()
    var plate_bounds: AABB=plate.get_aabb()
    check(is_equal_approx(deck.position.y+deck_bounds.end.y,ramp.position.y+plate.position.y+plate_bounds.end.y),"Ramp tread flush with deck")
    check(is_equal_approx(deck.position.z+deck_bounds.position.z,ramp.position.z+plate.position.z+plate_bounds.end.z),"Ramp meets deck with no gap")
    var hull := model.get_node("Buque") as Node3D
    var fx := hull.get_node("Dano") as Node3D
    var fire := fx.get_node("Fuego") as Node3D
    var smoke := fx.get_node("Humo") as Node3D
    var debris := fx.get_node("Restos") as Node3D
    var plume := smoke.get_node("NubeContinua") as MeshInstance3D
    check_closed(plume,192 if lod>=13 else 128,0.01)
    check(smoke.get_child_count()==1,"One continuous smoke volume")
    var plume_arrays: Array=plume.mesh.surface_get_arrays(0)
    var plume_colors: PackedColorArray=plume_arrays[Mesh.ARRAY_COLOR]
    var plume_vertices: PackedVector3Array=plume_arrays[Mesh.ARRAY_VERTEX]
    check(plume_colors.size()==plume_vertices.size(),"Smoke gradient per vertex")
    var smoke_material:=plume.material_override as StandardMaterial3D
    check(smoke_material!=null and smoke_material.vertex_color_use_as_albedo,"Smoke gradient enabled")
    var low: float=1.0
    var high: float=0.0
    for color in plume_colors:
        check(is_equal_approx(color.a,1.0),"Smoke remains opaque")
        low=minf(low,color.get_luminance())
        high=maxf(high,color.get_luminance())
    check(high-low>0.15,"Visible charcoal to ash variation")
    check(plume.get_aabb().size.y<=1.051 and plume.get_aabb().size.z<0.60,"Smoke height and drift envelope")
    var flame := fire.get_node("Llama_0") as MeshInstance3D
    var plume_origin: Vector3=smoke.position
    var flame_origin: Vector3=fire.position+flame.position
    check(plume_origin.y>=flame_origin.y-0.12 and plume_origin.y<=flame_origin.y+0.12,"Plume base meets flame elevation")
    var impacts := hull.get_node("Impactos") as Node3D
    var spark := impacts.get_node("Destello") as Node3D
    var burst := impacts.get_node("Explosion") as Node3D
    var core := impacts.get_node("Nucleo") as Node3D
    var allocated: int=model.find_children("*","MeshInstance3D",true,false).size()
    check(Art.pose_impact(model,"bullet",0.1,-1) and impacts.visible and spark.visible and not core.visible and not burst.visible,"Bullet impact visual")
    check(impacts.position.x<0.0,"Port impact")
    check(Art.pose_impact(model,"bullet",0.35,-1) and not impacts.visible,"Short impact fully deactivated")
    check(Art.pose_impact(model,"explosive",0.15,1) and impacts.visible and core.visible and burst.visible,"Explosive impact visual")
    check(impacts.position.x>0.0,"Starboard impact")
    check(not Art.pose_impact(model,"unknown",0.1) and not Art.pose_impact(model,"bullet",NAN),"Invalid impacts rejected")
    check(Art.pose_impact(model,"explosive",1.0) and not impacts.visible,"Impact completes")
    check(Art.pose_impact(model,"bullet",0.1) and model.find_children("*","MeshInstance3D",true,false).size()==allocated,"Impact reuses allocation")
    check(Art.set_damage(model,0) and not fire.visible and not smoke.visible and not debris.visible and not impacts.visible,"Healthy visual reset")
    check(Art.set_damage(model,1) and not fire.visible and (fx.get_node("Marca_1") as Node3D).visible,"Light damage")
    check(Art.set_damage(model,2) and fire.visible and smoke.visible and not debris.visible,"Medium damage")
    var flame_foot: Vector3=flame.transform*Vector3(0,-0.125,0)
    check(Art.animate_damage(model,0.25),"Ambient damage")
    var animated: Vector3=fire.scale
    var flame_scale: Vector3=flame.scale
    var plume_scale: Vector3=smoke.scale
    var plume_rotation: Vector3=smoke.rotation
    var other_flame:=fire.get_node("Llama_1") as MeshInstance3D
    check(not flame_scale.is_equal_approx(other_flame.scale),"Staggered flame flicker")
    check((flame.transform*Vector3(0,-0.125,0)).is_equal_approx(flame_foot),"Flicker keeps rotated flame foot anchored")
    check(Art.animate_damage(model,1.25) and animated.is_equal_approx(fire.scale) and flame_scale.is_equal_approx(flame.scale) and plume_scale.is_equal_approx(smoke.scale) and plume_rotation.is_equal_approx(smoke.rotation),"Periodic damage loop")
    check(not Art.animate_damage(model,NAN) and animated.is_equal_approx(fire.scale) and flame_scale.is_equal_approx(flame.scale) and plume_rotation.is_equal_approx(smoke.rotation),"Reject invalid FX phase")
    check(Art.set_damage(model,3) and debris.visible and fire.scale.y>1.0,"Critical damage")
    check(flame.scale==Vector3.ONE and is_equal_approx(flame.position.y,0.10) and smoke.rotation==Vector3.ZERO,"Damage change resets staggered FX")
    check(not Art.set_damage(model,5) and int(model.get_meta("m07_damage"))==3,"Reject invalid damage")
    Art.pose(model,"move",0.25)
    check(Art.set_damage(model,4,0.5) and hull.visible and hull.position.y<0.0,"Partial sinking")
    check(not wake.visible and wake.scale==Vector3.ONE,"Sinking clears navigation wake")
    check(not Art.pose(model,"move",0.5) and not Art.animate_damage(model,0.5) and not Art.pose_impact(model,"bullet",0.1),"Sinking disables ambient, motion and impacts")
    check(Art.set_damage(model,4,1.0) and not hull.visible,"Complete sinking")
    check(Art.set_damage(model,0) and hull.visible and hull.position==Vector3.ZERO and hull.rotation==Vector3.ZERO and not fire.visible and not smoke.visible and not debris.visible,"Repair resets sinking")
    var triangles: int=0
    var variant_resources: Array[int]=[]
    for item in model.find_children("*","MeshInstance3D",true,false):
        var part := item as MeshInstance3D
        var surface := part.material_override as StandardMaterial3D
        check(part.mesh!=null and part.mesh.get_surface_count()>0 and not part.mesh.get_faces().is_empty(),"Every allocated mesh has actual geometry: "+str(part.name))
        check(surface!=null and surface.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"Opaque material")
        triangles+=int(part.mesh.get_faces().size()/3)
        var mesh_id: int=part.mesh.get_instance_id()
        variant_resources.append(mesh_id)
        geometry_resources[mesh_id]=true
        geometry_instances+=1
    if faction==-1:
        geometry_by_lod[lod]=variant_resources
    else:
        check(geometry_by_lod[lod]==variant_resources,"Every faction reuses identical LOD geometry resources")
    _record_workload(model,faction,lod,triangles)
    model.free()
    return triangles

func _local_visible(part: Node3D, model: Node3D) -> bool:
    var ancestor: Node=part
    while ancestor!=null:
        if ancestor is Node3D and not (ancestor as Node3D).visible:
            return false
        if ancestor==model:
            return true
        ancestor=ancestor.get_parent()
    return false

func _record_workload(model: Node3D,faction: int,lod: int,total: int) -> void:
    var parts: Array[Node]=model.find_children("*","MeshInstance3D",true,false)
    var counts: Dictionary={}
    for item in parts:
        var part:=item as MeshInstance3D
        counts[part]=int(part.mesh.get_faces().size()/3)
    var previous: int=0
    for stage in range(5):
        Art.set_damage(model,stage,0.5 if stage==4 else 0.0)
        var visible_meshes: int=0
        var visible_triangles: int=0
        for item in parts:
            var part:=item as MeshInstance3D
            if _local_visible(part,model):
                visible_meshes+=1
                visible_triangles+=int(counts[part])
        check(visible_triangles>0 and visible_triangles<=total,"Visible budget within allocation")
        if stage in [1,2,3]:
            check(visible_triangles>previous,"Damage adds visible geometry")
        workload.append({"faction":faction,"lod":lod,"damage":stage,
            "allocated_meshes":parts.size(),"allocated_triangles":total,
            "visible_meshes":visible_meshes,"visible_triangles":visible_triangles})
        previous=visible_triangles
    Art.set_damage(model,4,1.0)
    for item in parts:
        check(not _local_visible(item as MeshInstance3D,model),"Complete sinking hides every mesh")
    Art.set_damage(model,0)

# Independent instances must not share animation state or visibility.
func check_instance_isolation() -> void:
    var first: Node3D=Art.build(0,13)
    var second: Node3D=Art.build(1,13)
    Art.set_damage(first,3)
    Art.animate_damage(first,0.25)
    Art.pose_impact(first,"explosive",0.15)
    check(int(second.get_meta("m07_damage"))==0 and not (second.get_node("Buque/Dano/Humo") as Node3D).visible and not (second.get_node("Buque/Impactos") as Node3D).visible,"Instance FX isolation")
    first.free()
    second.free()

func changed_pixels(before: Image, after: Image) -> int:
    if before==null or after==null or before.is_empty() or after.is_empty() or before.get_size()!=after.get_size():
        return 0
    var changed: int=0
    for y in range(0,before.get_height(),2):
        for x in range(0,before.get_width(),2):
            var a: Color=before.get_pixel(x,y)
            var b: Color=after.get_pixel(x,y)
            if absf(a.r-b.r)+absf(a.g-b.g)+absf(a.b-b.b)>0.05:
                changed+=1
    return changed

func check_studio_controls() -> void:
    var panel:=Studio.new()
    root.add_child(panel)
    check(panel.faction_picker.item_count==9 and panel.lod_picker.item_count==3 and panel.damage_picker.item_count==5,"Studio selector inventory")
    for item in panel.find_children("*","BaseButton",true,false):
        check((item as BaseButton).custom_minimum_size.y>=44.0,"Mobile touch target")
    var requests: Array[Vector2i]=[]
    panel.rebuild_requested.connect(func(faction: int,lod: int): requests.append(Vector2i(faction,lod)))
    panel.faction_picker.select(2)
    panel.faction_picker.item_selected.emit(2)
    check(requests.size()==1 and requests[0]==Vector2i(1,13),"Studio selector signal")
    panel.lod_picker.select(-1)
    panel.call("_selector_changed",-1)
    check(requests.size()==1,"Deselected LOD cannot emit rebuild")
    panel.lod_picker.select(2)
    var first: Node3D=Art.build(0,13)
    var second: Node3D=Art.build(1,8)
    check(panel.attach_model(first),"Attach initial model")
    panel.select_damage(3)
    panel.play_action("deploy")
    panel.hide()
    panel._process(0.5)
    panel.show()
    var deployed: float=float(first.get_meta("m07_ramp_phase"))
    check(deployed>0.0 and deployed<1.0,"Animation continues during camera tab")
    var smoke_scale: Vector3=(first.get_node("Buque/Dano/Humo") as Node3D).scale
    panel.stop()
    check(panel.attach_model(second),"Attach replacement model")
    check(is_equal_approx(float(second.get_meta("m07_ramp_phase")),deployed),"Ramp continuity after faction/LOD switch")
    check(int(second.get_meta("m07_damage"))==3 and (second.get_node("Buque/Dano/Humo") as Node3D).scale.is_equal_approx(smoke_scale),"Damage phase continuity after rebuild")
    panel.play_action("recover")
    check(is_equal_approx(float(second.get_meta("m07_ramp_phase")),deployed),"Reverse ramp without jump")
    panel._process(2.0)
    check(is_equal_approx(float(second.get_meta("m07_ramp_phase")),deployed*0.5),"Delayed reverse frame bisects remaining ramp travel")
    panel._process(2.0)
    check(is_zero_approx(float(second.get_meta("m07_ramp_phase"))),"Recover completes")
    panel.play_action("deploy")
    panel._process(2.0)
    check(bool(panel.get("_playing")) and is_equal_approx(float(second.get_meta("m07_ramp_phase")),0.5),"Delayed first deploy frame presents halfway ramp")
    check(panel.attach_model(first) and is_equal_approx(float(first.get_meta("m07_ramp_phase")),0.5),"Delayed ramp phase survives model rebuild")
    panel._process(2.0)
    check(not bool(panel.get("_playing")) and is_equal_approx(float(first.get_meta("m07_ramp_phase")),1.0),"Delayed second deploy frame completes")
    check(panel.attach_model(second),"Restore second preview model")
    panel.play_action("move")
    check(is_equal_approx(float(second.get_meta("m07_ramp_phase")),1.0) and not (second.get_node("Estela") as Node3D).visible,"Navigation first closes deployed ramp")
    panel._process(2.0)
    check(is_equal_approx(float(second.get_meta("m07_ramp_phase")),0.5) and str(panel.get("_queued_action"))=="move" and not (second.get_node("Estela") as Node3D).visible,"Delayed navigation still presents ramp closure before wake")
    panel._process(2.0)
    check(is_zero_approx(float(second.get_meta("m07_ramp_phase"))),"Navigation gate closed")
    panel._process(0.25)
    check((second.get_node("Estela") as Node3D).visible,"Navigation follows closed gate")
    panel.play_impact("bullet")
    panel._process(0.05)
    panel.stop()
    check(not (second.get_node("Estela") as Node3D).visible and not (second.get_node("Buque/Impactos") as Node3D).visible,"Stop clears wake and transient impact")
    panel.play_action("deploy")
    panel._process(5.0)
    panel.play_action("move")
    panel._process(5.0)
    check(is_equal_approx(float(second.get_meta("m07_ramp_phase")),0.25),"Delayed queued closure preserves partly deployed ramp")
    panel.stop()
    panel._process(5.0)
    check(is_equal_approx(float(second.get_meta("m07_ramp_phase")),0.25) and str(panel.get("_queued_action")).is_empty() and not (second.get_node("Estela") as Node3D).visible,"Stop cancels queued navigation without ramp jump")
    panel.play_action("recover")
    panel._process(5.0)
    check(is_equal_approx(float(second.get_meta("m07_ramp_phase")),0.125),"Resumed delayed closure has independent first-frame gate")
    panel._process(5.0)
    check(is_zero_approx(float(second.get_meta("m07_ramp_phase"))),"Resumed closure completes")
    panel.play_impact("bullet")
    panel._process(0.20)
    check(str(panel.get("_impact_kind"))=="bullet" and (second.get_node("Buque/Impactos") as Node3D).visible,"Slow first studio frame still presents bullet impact")
    panel._process(0.20)
    check(str(panel.get("_impact_kind")).is_empty() and not (second.get_node("Buque/Impactos") as Node3D).visible,"Expired short impact releases update state")
    panel.play_impact("explosive")
    panel._process(5.0)
    check(str(panel.get("_impact_kind"))=="explosive" and (second.get_node("Buque/Impactos") as Node3D).visible,"Slow first studio frame still presents explosion")
    panel._process(5.0)
    check(str(panel.get("_impact_kind")).is_empty() and not (second.get_node("Buque/Impactos") as Node3D).visible,"Slow explosion releases transient effects")
    panel.play_impact("bullet")
    panel._process(0.05)
    panel.play_impact("explosive")
    panel._process(5.0)
    check(str(panel.get("_impact_kind"))=="explosive" and (second.get_node("Buque/Impactos") as Node3D).visible,"Replacing impact resets first-frame gate")
    panel.stop()
    check(str(panel.get("_impact_kind")).is_empty() and not (second.get_node("Buque/Impactos") as Node3D).visible,"Stop cancels retained slow-frame impact")
    panel.play_impact("explosive")
    panel._process(0.15)
    check((second.get_node("Buque/Impactos") as Node3D).visible,"Studio impact")
    var retained_phase: float=float(panel.get("_impact_phase"))
    panel._process(-1.0)
    panel._process(INF)
    check(is_equal_approx(float(panel.get("_impact_phase")),retained_phase),"Invalid delta cannot advance impact")
    check(panel.attach_model(first) and (first.get_node("Buque/Impactos") as Node3D).visible,"Live impact survives faction/LOD replacement")
    check(is_equal_approx(float(panel.get("_impact_phase")),retained_phase),"Replacement preserves exact impact phase")
    panel.select_damage(2)
    check(str(panel.get("_impact_kind")).is_empty() and not (first.get_node("Buque/Impactos") as Node3D).visible,"Damage change clears transient impact")
    panel.play_impact("explosive")
    panel._process(0.10)
    panel.detach_model()
    check(panel.attach_model(second) and str(panel.get("_impact_kind")).is_empty() and not (second.get_node("Buque/Impactos") as Node3D).visible,"Detached impact cannot leak into next model")
    panel.play_action("sink")
    panel._process(1.0)
    var sink_phase: float=float(second.get_meta("m07_sink_phase"))
    check(sink_phase>0.0 and sink_phase<1.0,"Studio progressive sink")
    panel.stop()
    check(panel.attach_model(first) and is_equal_approx(float(first.get_meta("m07_sink_phase")),sink_phase),"Sink continuity after rebuild")
    panel.select_damage(0)
    check(int(first.get_meta("m07_damage"))==0 and (first.get_node("Buque") as Node3D).visible,"Studio repair")
    panel.play_action("sink")
    panel._process(5.0)
    check(bool(panel.get("_playing")) and is_equal_approx(float(first.get_meta("m07_sink_phase")),0.5) and (first.get_node("Buque") as Node3D).visible,"Delayed first sinking frame retains intermediate hull")
    check((first.get_node("Buque") as Node3D).position.y<0.0 and not (first.get_node("Estela") as Node3D).visible,"Delayed sinking frame is lowered without wake")
    check(panel.attach_model(second) and is_equal_approx(float(second.get_meta("m07_sink_phase")),0.5) and (second.get_node("Buque") as Node3D).visible,"Delayed sinking phase survives model replacement")
    panel.play_action("move")
    panel.play_action("deploy")
    check(bool(panel.get("_action_started")) and str(panel.get("_action"))=="sink" and is_equal_approx(float(second.get_meta("m07_sink_phase")),0.5),"Rejected actions cannot restart delayed sinking gate")
    panel._process(5.0)
    check(not bool(panel.get("_playing")) and is_equal_approx(float(second.get_meta("m07_sink_phase")),1.0) and not (second.get_node("Buque") as Node3D).visible,"Second delayed sinking frame completes")
    panel.play_action("sink")
    panel._process(5.0)
    panel.stop()
    panel._process(5.0)
    check(is_equal_approx(float(second.get_meta("m07_sink_phase")),0.5) and (second.get_node("Buque") as Node3D).visible,"Stopped intermediate sinking does not advance")
    panel.select_damage(0)
    check(int(second.get_meta("m07_damage"))==0 and (second.get_node("Buque") as Node3D).position.is_equal_approx(Vector3.ZERO),"Repair restores delayed sinking geometry")
    panel.detach_model()
    first.free()
    second.free()
    panel.free()

func check_mesh_cache_isolation() -> void:
    var first: Node3D=Art.build(0,13)
    var second: Node3D=Art.build(1,13)
    var first_parts: Array[Node]=first.find_children("*","MeshInstance3D",true,false)
    var second_parts: Array[Node]=second.find_children("*","MeshInstance3D",true,false)
    check(first_parts.size()==second_parts.size(),"Cache preserves model inventory")
    for i in range(mini(first_parts.size(),second_parts.size())):
        var a:=first_parts[i] as MeshInstance3D
        var b:=second_parts[i] as MeshInstance3D
        check(a.name==b.name and a.mesh==b.mesh and a!=b,"Only mesh resources shared between instances")
        check(a.material_override!=b.material_override,"Instance material overrides stay independent")
    var a_paint:=first.get_node("Buque/BandaFaccion_1") as MeshInstance3D
    var b_paint:=second.get_node("Buque/BandaFaccion_1") as MeshInstance3D
    var color: Color=(b_paint.material_override as StandardMaterial3D).albedo_color
    (a_paint.material_override as StandardMaterial3D).albedo_color=Color.MAGENTA
    check((b_paint.material_override as StandardMaterial3D).albedo_color==color,"Changing one faction material cannot change another")
    Art.set_damage(first,4,1.0)
    check((second.get_node("Buque") as Node3D).visible,"Shared geometry cannot propagate sinking")
    first.free()
    second.free()

func _run() -> void:
    var invalid_faction: Node3D=Art.build(999,6)
    var initial_hull:=invalid_faction.get_node("Buque/CascoBiselado") as MeshInstance3D
    check(initial_hull!=null and initial_hull.mesh!=null and initial_hull.mesh.get_surface_count()==1 and initial_hull.mesh.get_faces().size()==276,"First cold-cache hull has all 92 faces")
    var fallback:=invalid_faction.get_node("Buque/BandaFaccion_1") as MeshInstance3D
    check((fallback.material_override as StandardMaterial3D).albedo_color.is_equal_approx(Art.STEEL),"Invalid faction uses neutral safely")
    invalid_faction.free()
    check_instance_isolation()
    check_mesh_cache_isolation()
    check_studio_controls()
    for faction in range(-1,8):
        var low: int=check_variant(faction,6)
        var medium: int=check_variant(faction,8)
        var inspection: int=check_variant(faction,13)
        check(low<medium and medium<inspection and inspection<4500,"Ordered bounded triangle budgets")
    check(geometry_resources.size()>0 and geometry_resources.size()*3<geometry_instances,"Meaningful geometry resource reuse across 27 variants")
    print("M07 GEOMETRY CACHE: ",geometry_resources.size()," unique resources for ",geometry_instances," mesh instances")
    var view := SubViewport.new()
    view.size=Vector2i(900,650)
    view.own_world_3d=true
    view.transparent_bg=false
    view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    root.add_child(view)
    var world := WorldEnvironment.new()
    var env := Environment.new()
    env.background_mode=Environment.BG_COLOR
    env.background_color=Color("#263a48")
    env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color=Color("#d6e5ef")
    env.ambient_light_energy=0.75
    world.environment=env
    view.add_child(world)
    var light := DirectionalLight3D.new()
    light.rotation_degrees=Vector3(-52,-35,0)
    light.light_energy=1.2
    view.add_child(light)
    var camera := Camera3D.new()
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.size=4.1
    view.add_child(camera)
    camera.current=true
    var model: Node3D=Art.build(0,13)
    view.add_child(model)
    var folder: String=ProjectSettings.globalize_path("res://build/qa/m07-v1")
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"Capture directory")
    var budget_file:=FileAccess.open(folder+"/workload.json",FileAccess.WRITE)
    check(budget_file!=null,"Write workload evidence")
    if budget_file!=null:
        budget_file.store_string(JSON.stringify({"schema":1,"revision":str(model.get_meta("m07_art_revision")),"states":workload,
            "geometry_cache":{"unique_resources":geometry_resources.size(),"mesh_instances":geometry_instances}}, "  "))
        budget_file.close()
    for angle in range(4):
        var yaw: float=PI*0.25+TAU*float(angle)/4.0
        camera.position=Vector3(sin(yaw)*5.0,3.2,cos(yaw)*5.0)
        camera.look_at(Vector3(0,0.65,0))
        Art.pose(model,"idle",0.0)
        await process_frame
        await process_frame
        await RenderingServer.frame_post_draw
        var image: Image=view.get_texture().get_image()
        check(image!=null and not image.is_empty(),"Rendered inspection view")
        if image!=null and not image.is_empty():
            check(image.save_png(folder+"/m07_view_%d.png"%angle)==OK,"Saved view")
    # Failed CI frames proved D3 plume crossed the top edge at size 4.1.
    # Keep the same camera for all comparison states, including partial sink.
    camera.position=Vector3(3.7,3.2,-5.0)
    camera.size=4.8
    camera.look_at(Vector3(0,0.80,-0.2))
    Art.set_damage(model,0)
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var clean: Image=view.get_texture().get_image()
    check(clean!=null and not clean.is_empty(),"Rendered reference")
    if clean!=null and not clean.is_empty():
        check(clean.save_png(folder+"/m07_clean.png")==OK,"Saved reference")
    Art.pose(model,"move",0.25)
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var moving: Image=view.get_texture().get_image()
    check(changed_pixels(clean,moving)>8,"Actual navigation framebuffer changes")
    if moving!=null and not moving.is_empty():
        check(moving.save_png(folder+"/m07_move.png")==OK,"Saved navigation")
    for phase in [0.5,1.0]:
        Art.pose(model,"deploy",phase)
        await process_frame
        await process_frame
        await RenderingServer.frame_post_draw
        var image: Image=view.get_texture().get_image()
        check(image!=null and not image.is_empty(),"Rendered ramp")
        if image!=null and not image.is_empty():
            check(changed_pixels(clean,image)>8,"Actual ramp framebuffer changes")
            check(image.save_png(folder+"/m07_ramp_%d.png"%roundi(phase*100.0))==OK,"Saved ramp")
    for stage in [1,2,3,4]:
        Art.set_damage(model,stage,0.5 if stage==4 else 0.0)
        if stage in [2,3]:
            Art.animate_damage(model,0.25)
        await process_frame
        await process_frame
        await RenderingServer.frame_post_draw
        var image: Image=view.get_texture().get_image()
        check(image!=null and not image.is_empty(),"Rendered damage")
        if image!=null and not image.is_empty():
            check(changed_pixels(clean,image)>8,"Actual damage framebuffer changes")
            check(image.save_png(folder+"/m07_damage_%d.png"%stage)==OK,"Saved damage")
    Art.set_damage(model,4,1.0)
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var sunk: Image=view.get_texture().get_image()
    check(changed_pixels(clean,sunk)>100,"Actual complete sinking framebuffer changes")
    if sunk!=null and not sunk.is_empty():
        check(sunk.save_png(folder+"/m07_sunk.png")==OK,"Saved complete sinking")
    Art.set_damage(model,0)
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var repaired: Image=view.get_texture().get_image()
    check(repaired!=null and not repaired.is_empty() and changed_pixels(clean,repaired)<=8,"Repair restores actual reference pixels")
    if repaired!=null and not repaired.is_empty():
        check(repaired.save_png(folder+"/m07_repaired.png")==OK,"Saved repair")
    for kind in ["bullet","explosive"]:
        Art.pose_impact(model,kind,0.15,1)
        await process_frame
        await process_frame
        await RenderingServer.frame_post_draw
        var image: Image=view.get_texture().get_image()
        check(image!=null and not image.is_empty(),"Rendered impact")
        if image!=null and not image.is_empty():
            check(changed_pixels(clean,image)>8,"Actual framebuffer changes for "+kind)
            check(image.save_png(folder+"/m07_impact_%s.png"%kind)==OK,"Saved impact")
    view.queue_free()
    await check_tactical_scene()
    if failures==0:
        print("PASS M07 V1.5: 27 variants, 135 budget states and sixteen rendered views")
    quit(0 if failures==0 else 1)
