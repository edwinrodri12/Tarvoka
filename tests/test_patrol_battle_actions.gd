extends SceneTree

# End-to-end native 3D order confirmation for M01. The real engine
# independently produces expected states; the renderer only plays them.
const Board = preload("res://scripts/ui/TouchBoard.gd")
const View = preload("res://scripts/ui/Battle3DMapView.gd")
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const Actions = preload("res://scripts/ui/PatrolBattleActionsV1.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Models = preload("res://scripts/ui/UnitModels3D.gd")
var failures: int=0
const LIVE_OUTPUT := "res://build/qa/patrol-live-v116"
const LIVE_SIZE := Vector2i(900,650)
var captures: Dictionary={}

# Read back the ACTUAL live map viewport after confirmed orders, not a
# separate model factory or Studio preview. Freeze only the test clock.
func capture_live(view: Control, actions: Actions, board: Control, label: String, focus: Vector3, camera_span: float=7.0) -> void:
    var before: Dictionary=board.get("state").duplicate(true)
    actions.set_process(false)
    var viewport: SubViewport=view.get("preview") as SubViewport
    var holder: SubViewportContainer=view.get("holder") as SubViewportContainer
    var camera: Camera3D=view.get("camera") as Camera3D
    var rest_stretch: bool=holder.stretch
    var rest_shrink: int=holder.stretch_shrink
    var rest_viewport_size: Vector2i=viewport.size
    var rest_update_mode: int=viewport.render_target_update_mode
    holder.stretch=false
    # Let pending Control layout and the previous stretch allocation settle.
    await process_frame
    await process_frame
    viewport.size=LIVE_SIZE
    viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    var rest_transform: Transform3D=camera.transform
    var rest_size: float=camera.size
    camera.size=camera_span
    camera.position=focus+Vector3(4.0,5.8,4.0)
    camera.look_at(focus,Vector3.UP)
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var image: Image=viewport.get_texture().get_image()
    var filename: String=label+".png"
    check(image!=null and not image.is_empty(),"Actual battle framebuffer "+label)
    if image!=null and not image.is_empty():
        check(image.get_size()==LIVE_SIZE,"Fixed live capture dimensions %s: got %s, expected %s" % [label,image.get_size(),LIVE_SIZE])
        var output: String=ProjectSettings.globalize_path(LIVE_OUTPUT)
        check(image.save_png(output+"/"+filename)==OK,"Save live capture "+label)
        captures[filename]=FileAccess.get_sha256(output+"/"+filename)
    camera.transform=rest_transform
    camera.size=rest_size
    viewport.render_target_update_mode=rest_update_mode
    holder.stretch_shrink=rest_shrink
    holder.stretch=rest_stretch
    if rest_stretch:
        view.call_deferred("_sync_viewport_size")
    else:
        viewport.size=rest_viewport_size
    check(holder.stretch==rest_stretch and holder.stretch_shrink==rest_shrink,"Capture restores viewport policy "+label)
    check(board.get("state")==before,"Capture does not mutate authoritative state "+label)

func check(ok: bool,label: String) -> void:
    if not ok:
        failures+=1
        push_error("M01 live battle: "+label)

func _initialize() -> void:
    preload("res://tests/reduced_models.gd").units()
    call_deferred("_run")

func finish() -> void:
    if failures>0:
        quit(1)
    else:
        print("PASS M01 LIVE BATTLE: confirmed move/attack, cancel, fog and exact state parity")
        quit(0)

# More than two full ambient batches, using the same real tactical factory.
# No artificial mesh/FX placeholders and no extra graphics allocations during ticks.
func check_ambient_fleet(terrain: Array) -> void:
    var fleet: Array=[]
    for i in range(17):
        var unit: Dictionary=Roles.make_unit("M01-fleet-%d"%i,0,Vector2i(i%9,1+int(i/9.0)),"patrol")
        unit["hp"]=4
        fleet.append(unit)
    fleet.append(Roles.make_unit("M01-fleet-enemy",1,Vector2i(9,7),"patrol"))
    # Visible opponent exercises sharing across faction pigments.
    fleet.append(Roles.make_unit("M01-fleet-visible-enemy",1,Vector2i(8,3),"patrol"))
    var state: Dictionary=Session.start(fleet,terrain,0,true)
    var baseline: Dictionary=state.duplicate(true)
    var scene: Node3D=Terrain.build(state,"",0)
    check(scene!=null,"Real fleet scene")
    if scene==null:
        return
    root.add_child(scene)
    var controller: Actions=scene.get_node_or_null("M01_AccionesBatalla") as Actions
    check(controller!=null,"Real fleet controller")
    if controller==null:
        scene.free()
        return
    controller.set_process(false)
    var models: Array[Node3D]=[]
    var effects: Array[Node3D]=[]
    var rests: Array[Transform3D]=[]
    var lod_counts: Dictionary={6:0,8:0}
    var primitive_ids: Dictionary={}
    var material_ids: Dictionary={}
    var array_mesh_ids: Dictionary={}
    var eligible: int=0
    var references: Dictionary={}
    for i in range(17):
        var model: Node3D=scene.get_node_or_null("Unidad3D_M01-fleet-%d"%i) as Node3D
        check(model!=null and model.has_meta("patrol_art_revision"),"Real fleet patrol %d"%i)
        if model==null:
            scene.free()
            return
        var smoke: Node3D=model.get_node("DanoPatrulla/Humo") as Node3D
        models.append(model)
        effects.append(smoke)
        rests.append(model.transform)
        var lod: int=int(model.get_meta("patrol_lod",0))
        var pieces: Array[Node]=model.find_children("*","MeshInstance3D",true,false)
        if not references.has(lod):
            references[lod]=Models.build("patrol",int(model.get_meta("tarvoka_patrol_visual_faction",0)),true,lod)
        var reference: Node3D=references[lod] as Node3D
        var original_pieces: Array[Node]=reference.find_children("*","MeshInstance3D",true,false)
        check(pieces.size()==original_pieces.size(),"Primitive reuse leaves mesh inventory unchanged")
        for j in range(mini(pieces.size(),original_pieces.size())):
            var part: MeshInstance3D=pieces[j] as MeshInstance3D
            var original: MeshInstance3D=original_pieces[j] as MeshInstance3D
            var key: String=Terrain._patrol_primitive_key(part.mesh)
            if not key.is_empty():
                eligible+=1
                primitive_ids[part.mesh.get_instance_id()]=true
                check(part.mesh.get_aabb()==original.mesh.get_aabb() and part.mesh.surface_get_arrays(0)==original.mesh.surface_get_arrays(0),"Shared primitive preserves actual vertex/index/UV arrays")
                var mat: StandardMaterial3D=part.material_override as StandardMaterial3D
                var original_mat: StandardMaterial3D=original.material_override as StandardMaterial3D
                check(mat!=null and original_mat!=null and mat!=original_mat and mat.albedo_color==original_mat.albedo_color,"Independent unchanged material")
                var mid: int=part.material_override.get_instance_id()
                check(not material_ids.has(mid),"Every part owns its material")
                material_ids[mid]=true
            elif part.mesh is ArrayMesh:
                var aid: int=part.mesh.get_instance_id()
                check(not array_mesh_ids.has(aid),"Authored ArrayMesh is never pooled")
                array_mesh_ids[aid]=true
        check(lod in [6,8],"Fleet tactical LOD")
        if lod_counts.has(lod):
            lod_counts[lod]+=1
    for reference in references.values():
        (reference as Node3D).free()
    check(lod_counts[6]>0 and lod_counts[8]>0,"Fleet exercises both tactical LODs")
    check(eligible>0 and primitive_ids.size()*2<eligible,"Fewer than half as many unique primitive resources as instances")
    var enemy: Node3D=scene.get_node_or_null("Unidad3D_M01-fleet-visible-enemy") as Node3D
    check(enemy!=null,"Visible opposing patrol for faction isolation")
    if enemy!=null:
        for node in enemy.find_children("*","MeshInstance3D",true,false):
            var part: MeshInstance3D=node as MeshInstance3D
            if not Terrain._patrol_primitive_key(part.mesh).is_empty():
                eligible+=1
                primitive_ids[part.mesh.get_instance_id()]=true
                var mid: int=part.material_override.get_instance_id()
                check(not material_ids.has(mid),"Opposing unit owns independent material")
                material_ids[mid]=true
            elif part.mesh is ArrayMesh:
                check(not array_mesh_ids.has(part.mesh.get_instance_id()),"Opposing authored geometry is never pooled")
                array_mesh_ids[part.mesh.get_instance_id()]=true
        var ally_panel: MeshInstance3D=models[16].get_node("FaccionBandaCubierta_-1") as MeshInstance3D
        var enemy_panel: MeshInstance3D=enemy.get_node("FaccionBandaCubierta_-1") as MeshInstance3D
        var ally_mat: StandardMaterial3D=ally_panel.material_override as StandardMaterial3D
        var enemy_mat: StandardMaterial3D=enemy_panel.material_override as StandardMaterial3D
        check(ally_panel.mesh==enemy_panel.mesh and ally_mat!=enemy_mat and ally_mat.albedo_color!=enemy_mat.albedo_color,"Same geometry, distinct opposing faction pigment")
        var enemy_color: Color=enemy_mat.albedo_color
        var enemy_transform: Transform3D=enemy_panel.transform
        Models.set_patrol_damage(models[16],3)
        check(enemy_mat.albedo_color==enemy_color and enemy_panel.transform==enemy_transform and int(enemy.get_meta("patrol_damage",-1))==0,"Damage on ally cannot change opposing unit")
        Models.set_patrol_damage(models[16],2)
    var stats: Dictionary=scene.get_meta("render_stats",{}).get("units",{})
    var total: int=int(stats.get("patrol_primitive_instances",0))
    var unique: int=int(stats.get("patrol_primitive_unique",0))
    var reused: int=int(stats.get("patrol_primitive_reused",0))
    check(total==unique+reused and unique>0 and unique==primitive_ids.size(),"Exact scene pool accounting")
    check(total==eligible and reused>0,"Scene shares real patrol resources")
    print("M01_PRIMITIVE_POOL instances=%d unique=%d reused=%d"%[total,unique,reused])
    check(controller.ambient_count()==17,"All damaged friendly patrols registered")
    var meshes: int=scene.find_children("*","MeshInstance3D",true,false).size()
    var covered: Dictionary={}
    for tick in range(3):
        var before: Array[Transform3D]=[]
        for effect in effects:
            before.append(effect.transform)
        controller.advance_ambient(Actions.AMBIENT_INTERVAL)
        var changed: int=0
        for i in range(effects.size()):
            if not effects[i].transform.is_equal_approx(before[i]):
                changed+=1
                covered[i]=true
            check(models[i].transform==rests[i],"Ambient leaves fleet root fixed")
        check(changed==Actions.AMBIENT_BATCH,"Exact bounded animation batch")
    check(covered.size()==17,"Round robin visits every patrol within three ticks")
    check(scene.find_children("*","MeshInstance3D",true,false).size()==meshes,"Fleet ticks allocate no meshes")
    check(state==baseline,"Fleet animation leaves source state unchanged")
    # Keys must distinguish exact tessellation and custom options.
    var box_a:=BoxMesh.new()
    var box_b:=BoxMesh.new()
    check(Terrain._patrol_primitive_key(box_a)==Terrain._patrol_primitive_key(box_b),"Identical default boxes share")
    box_b.subdivide_width=1
    check(Terrain._patrol_primitive_key(box_a)!=Terrain._patrol_primitive_key(box_b),"Different subdivisions never share")
    box_b.subdivide_width=0
    box_b.flip_faces=true
    check(Terrain._patrol_primitive_key(box_b).is_empty(),"Custom face orientation excluded")
    var sphere_a:=SphereMesh.new()
    var sphere_b:=SphereMesh.new()
    sphere_b.radial_segments=8
    check(Terrain._patrol_primitive_key(sphere_a)!=Terrain._patrol_primitive_key(sphere_b),"Distinct sphere LODs never share")
    var cylinder_a:=CylinderMesh.new()
    var cylinder_b:=CylinderMesh.new()
    cylinder_b.cap_bottom=false
    check(Terrain._patrol_primitive_key(cylinder_a)!=Terrain._patrol_primitive_key(cylinder_b),"Distinct cylinder caps never share")
    var snapshot: Array[Transform3D]=[]
    for effect in effects:
        snapshot.append(effect.transform)
    controller.advance_ambient(-1.0)
    controller.advance_ambient(0.0)
    controller.advance_ambient(INF)
    controller.advance_ambient(NAN)
    for i in range(effects.size()):
        check(effects[i].transform==snapshot[i],"Invalid ambient clock leaves fleet unchanged")
    # A repaired model is removed from the ambient roster on its next visit.
    Models.set_patrol_damage(models[0],0)
    for tick in range(3):
        controller.advance_ambient(Actions.AMBIENT_INTERVAL)
    check(controller.ambient_count()==16 and not effects[0].visible,"Repaired model leaves ambient roster")
    scene.free()

func _run() -> void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(LIVE_OUTPUT))==OK,"Create live evidence directory")
    var terrain: Array=[]
    for y in range(8):
        var row: Array=[]
        for x in range(10):
            row.append("plain" if y==0 else "water")
        terrain.append(row)
    check_ambient_fleet(terrain)
    var origin:=Vector2i(1,2)
    var landing:=Vector2i(2,2)
    var target:=Vector2i(3,2)
    var hidden:=Vector2i(9,7)
    var units: Array=[
        Roles.make_unit("M01-H",0,origin,"patrol"),
        Roles.make_unit("M01-E",1,target,"patrol"),
        Roles.make_unit("M01-hidden",1,hidden,"patrol")]
    var baseline: Dictionary=Session.start(units,terrain,0,true)
    var expected_move: Dictionary=Session.move(baseline,"M01-H",landing)
    check(bool(expected_move.get("valid",false)),"Real naval move fixture")
    if not bool(expected_move.get("valid",false)):
        finish()
        return
    var expected_attack: Dictionary=Session.attack(expected_move["state"],"M01-H","M01-E")
    check(bool(expected_attack.get("valid",false)),"Real naval attack fixture")
    if not bool(expected_attack.get("valid",false)):
        finish()
        return

    var board: Control=Board.new()
    board.set("autosave_enabled",false)
    board.set("ai_enabled",false)
    root.add_child(board)
    board.set("autosave_enabled",false)
    board.set("ai_enabled",false)
    board.set("require_order_confirmation",true)
    board.set("state",baseline.duplicate(true))
    board.set("selected_id","")
    var view: Control=View.new()
    root.add_child(view)
    await process_frame
    check(view.open_from_board(board),"Actual immersive battle view")
    var scene: Node3D=view.get("_scene") as Node3D
    var actions: Actions=scene.find_child("M01_AccionesBatalla",false,false) as Actions
    var model: Node3D=scene.find_child("Unidad3D_M01-H",false,false) as Node3D
    check(actions!=null and model!=null,"Real visible patrol/controller")
    if actions==null or model==null:
        finish()
        return
    var cells: Dictionary=scene.get_meta("public_cells")
    check(Actions.can_interpolate(cells,origin,landing),"Adjacent known water may interpolate")
    check(not Actions.can_interpolate(cells,origin,target),"Longer move has no authoritative route")
    check(not Actions.can_interpolate(cells,Vector2i(1,1),Vector2i(1,0)),"Never interpolate onto land")
    check(not Actions.can_interpolate(cells,Vector2i(8,7),hidden),"Never interpolate through fog")
    check(not scene.has_node("Unidad3D_M01-hidden"),"Hidden enemy absent")
    check(actions.ambient_count()==0 and not actions.is_processing(),"Healthy fleet has no idle processing")
    check(not actions.play("M01-hidden","attack",model.position),"No hidden model created")
    check(not actions.play("M01-E","attack",model.position),"Cannot animate opposing unit as friendly")
    var start_world: Vector3=model.position
    check(view.tap_battle_cell(origin),"Select actual patrol")
    check(view.tap_battle_cell(landing),"Preview order")
    check(board.get("state")==baseline and not actions.active(),"Preview is not execution")
    view.call("_cancel_3d_order")
    check(board.get("state")==baseline and not actions.active(),"Cancel no side effects")
    check(view.tap_battle_cell(landing) and view.tap_battle_cell(landing),"Confirm via two real map taps")
    check(board.get("state")==expected_move["state"],"Authoritative move exactly matches Session")
    scene=view.get("_scene") as Node3D
    actions=scene.find_child("M01_AccionesBatalla",false,false) as Actions
    model=scene.find_child("Unidad3D_M01-H",false,false) as Node3D
    check(actions!=null and model!=null and actions.active(),"Committed order invokes actual controller")
    if actions==null or model==null:
        finish()
        return
    actions.set_process(false)
    var destination: Vector3=Terrain.world_at(landing)+Vector3(0,Terrain.height_at(scene.get_meta("public_cells"),landing)-0.07,0)
    check(model.position.is_equal_approx(start_world),"Waterline start (no elevation jump)")
    actions.advance(Actions.MOVE_TIME*0.45)
    check(model.position.distance_to(start_world)>0.1 and model.position.distance_to(destination)>0.1,"Interpolates visible one-cell movement")
    var wake: Node3D=model.get_node("EstelaPatrulla/Espuma_0") as Node3D
    check(wake.visible,"Real native sailing wake")
    await capture_live(view,actions,board,"move",model.position)
    actions.advance(Actions.MOVE_TIME)
    check(not actions.active() and not wake.visible and model.position.is_equal_approx(destination),"Restores exact destination and clears wake")
    check(board.get("state")==expected_move["state"],"Playback cannot mutate turn/fuel/state")
    check(view.tap_battle_cell(target) and view.tap_battle_cell(target),"Confirm actual adjacent naval attack")
    check(board.get("state")==expected_attack["state"],"Authoritative attack exactly matches Session")
    scene=view.get("_scene") as Node3D
    actions=scene.find_child("M01_AccionesBatalla",false,false) as Actions
    model=scene.find_child("Unidad3D_M01-H",false,false) as Node3D
    check(actions!=null and model!=null and actions.active(),"Committed attack invokes native model")
    if actions!=null and model!=null:
        actions.set_process(false)
        actions.advance(Actions.ATTACK_TIME*0.10)
        var flash: Node3D=model.get_node("ModuloVisualPatrulla/DestelloVisual") as Node3D
        check(flash.visible,"Native action flash")
        var defender: Node3D=scene.get_node_or_null("Unidad3D_M01-E") as Node3D
        check(defender!=null and actions.hit_count()>0,"Confirmed damage schedules visible impact")
        if defender!=null:
            var defender_effect: Node3D=defender.get_node("DanoPatrulla/ImpactoVisualPatrulla") as Node3D
            actions.advance_hits(0.20)
            check(defender_effect.visible and flash.visible,"Defender impact does not override actor flash")
            await capture_live(view,actions,board,"attack_impact",(model.position+defender.position)*0.5)
            check(not actions.play_hit("M01-E"),"Duplicate hit rejected")
            check(not actions.play_hit("M01-hidden"),"Hidden hit rejected")
            var defender_damage: int=int(defender.get_meta("patrol_damage",-1))
            actions.advance_hits(Actions.HIT_TIME)
            check(not defender_effect.visible and int(defender.get_meta("patrol_damage",-2))==defender_damage,"Impact clears and preserves damage")
            check(actions.play_hit("M01-E",0.16),"Repeat impact after previous cleanup")
            actions.advance_hits(2.0)
            check(defender_effect.visible,"Slow frame cannot skip entire impact")
            await capture_live(view,actions,board,"slow_impact",defender.position)
            actions.advance_hits(Actions.HIT_TIME)
            check(not defender_effect.visible and not defender.has_meta(Actions.HIT_FLAG),"Slow-frame impact cleaned")
        var damage: int=int(model.get_meta("patrol_damage",-1))
        actions.advance(Actions.ATTACK_TIME)
        check(not actions.active() and not flash.visible and int(model.get_meta("patrol_damage",-2))==damage,"Attack cleanup preserves damage")
        if model.has_meta(Actions.HIT_FLAG):
            actions.advance_hits(0.06)
            check((model.get_node("DanoPatrulla/ImpactoVisualPatrulla") as Node3D).visible,"Counter-hit waits until firing ends")
        actions.advance_hits(Actions.HIT_TIME)
        check(actions.hit_count()==0 and not model.has_meta(Actions.HIT_FLAG),"All impact feedback cleaned")
        check(board.get("state")==expected_attack["state"],"Playback cannot mutate authoritative combat")
        check(actions.play("M01-H","move",destination-Vector3(0,0,2*Terrain.CELL),Vector2i(0,1),false),"Unrecorded route still gets cosmetic movement")
        actions.set_process(false)
        actions.advance(Actions.MOVE_TIME*0.5)
        check(model.position.is_equal_approx(destination),"No invented long-route interpolation")
        actions.stop()
        check(board.get("state")==expected_attack["state"],"Stop does not mutate gameplay")
        # Replay the visual controller only: a long render frame cannot
        # suppress the first flash or steal time from deferred self-impact.
        check(actions.play("M01-H","attack",destination),"Slow-frame action fixture")
        check(actions.play_hit("M01-H",0.20),"Deferred self-hit fixture")
        actions.set_process(false)
        var self_effect: Node3D=model.get_node("DanoPatrulla/ImpactoVisualPatrulla") as Node3D
        actions.call("_process",2.0)
        check(actions.active() and flash.visible and not self_effect.visible,"Slow-frame flash precedes self-hit")
        actions.call("_process",Actions.ATTACK_TIME*0.95)
        check(not actions.active() and not flash.visible and not self_effect.visible and actions.hit_count()==1,"Only residual frame time reaches deferred hit")
        actions.call("_process",0.20)
        check(self_effect.visible,"Deferred impact starts after primary action")
        actions.call("_process",Actions.HIT_TIME)
        check(not self_effect.visible and actions.hit_count()==0 and not model.has_meta(Actions.HIT_FLAG),"Slow-frame sequence cleans up")
        check(board.get("state")==expected_attack["state"],"Slow-frame playback preserves exact combat state")
    # Confirm a genuinely lethal order in the same native board. Reuse
    # the exact previous visible mesh, then remove it after bounded D4.
    view.call("close_view")
    var doomed: Array=[
        Roles.make_unit("M01-H",0,landing,"patrol"),
        Roles.make_unit("M01-E",1,target,"patrol"),
        Roles.make_unit("M01-hidden",1,hidden,"patrol"),
        Roles.make_unit("M01-next",0,Vector2i(1,3),"patrol")]
    doomed[1]["hp"]=1
    var lethal: Dictionary=Session.start(doomed,terrain,0,true)
    var expected_lethal: Dictionary=Session.attack(lethal,"M01-H","M01-E")
    var defeated_hp: int=-1
    for unit in expected_lethal.get("state",{}).get("units",[]):
        if str(unit.get("id",""))=="M01-E":
            defeated_hp=int(unit.get("hp",-1))
    check(bool(expected_lethal.get("valid",false)) and defeated_hp==0,"Lethal fixture")
    board.set("state",lethal.duplicate(true))
    board.set("selected_id","")
    check(view.open_from_board(board),"Reopen lethal battle")
    scene=view.get("_scene") as Node3D
    var original_enemy: Node3D=scene.get_node_or_null("Unidad3D_M01-E") as Node3D
    check(original_enemy!=null,"Previously visible defeated model")
    var original_enemy_id: int=original_enemy.get_instance_id() if original_enemy!=null else 0
    check(view.tap_battle_cell(landing) and view.tap_battle_cell(target),"Preview lethal attack")
    check(board.get("state")==lethal and scene.get_node_or_null("EfectoHundimientoM01_M01-E")==null,"Preview creates no wreck")
    check(view.tap_battle_cell(target),"Confirm lethal attack")
    check(board.get("state")==expected_lethal.get("state",{}),"Lethal state exactly authoritative")
    scene=view.get("_scene") as Node3D
    actions=scene.get_node_or_null("M01_AccionesBatalla") as Actions
    var wreck: Node3D=scene.get_node_or_null("EfectoHundimientoM01_M01-E") as Node3D
    check(actions!=null and wreck!=null,"Actual defeated patrol sinks")
    if actions!=null and wreck!=null:
        actions.set_process(false)
        check(wreck.get_instance_id()==original_enemy_id,"Same rendered model, no duplicate mesh")
        check(actions.wreck_count()==1 and not scene.has_node("Unidad3D_M01-E") and not scene.has_node("Unidad3D_M01-hidden"),"No dead or hidden tactical unit")
        check(not wreck.has_meta("cell") and not wreck.has_meta("faction") and bool(wreck.get_meta(Actions.WRECK_FLAG,false)),"Wreck is visual only")
        check(not actions.play("M01-E","move",Vector3.ZERO),"Wreck cannot receive orders")
        var hull: Node3D=wreck.get_node("CascoNaval") as Node3D
        var above: float=hull.position.y
        var wreck_focus: Vector3=wreck.position
        await capture_live(view,actions,board,"sink_start",wreck_focus)
        actions.advance_wrecks(Actions.SINK_TIME*2.0)
        check(hull.position.y<above-0.5 and is_equal_approx(float(wreck.get_meta("patrol_sink_phase",-1.0)),0.5),"Native partial sinking survives a delayed frame")
        check(board.get("state")==expected_lethal["state"],"Sinking cannot alter combat")
        await capture_live(view,actions,board,"sink_mid",wreck_focus)
        var mid_transform: Transform3D=hull.transform
        var next_from:=Vector2i(1,3)
        var next_to:=Vector2i(2,3)
        var next_result: Dictionary=Session.move(expected_lethal["state"],"M01-next",next_to)
        check(bool(next_result.get("valid",false)),"Independent second order fixture")
        check(view.tap_battle_cell(next_from) and view.tap_battle_cell(next_to),"Preview next order while sinking")
        check(is_instance_valid(wreck) and hull.transform==mid_transform,"Preview does not restart sink")
        check(view.tap_battle_cell(next_to),"Confirm next order during sink")
        check(board.get("state")==next_result.get("state",{}),"Second confirmed order exact state")
        scene=view.get("_scene") as Node3D
        actions=scene.get_node_or_null("M01_AccionesBatalla") as Actions
        var resumed: Node3D=scene.get_node_or_null("EfectoHundimientoM01_M01-E") as Node3D
        check(resumed!=null and resumed.get_instance_id()==original_enemy_id,"Same sinking node survives visual rebuild")
        check(actions!=null and actions.wreck_count()==1,"One bounded transferred wreck")
        if resumed!=null and actions!=null:
            actions.set_process(false)
            check((resumed.get_node("CascoNaval") as Node3D).transform==mid_transform and is_equal_approx(float(resumed.get_meta("patrol_sink_phase",-1.0)),0.5),"Sink phase and transform preserved")
            # Capture the resumed sink after half of its remaining time.
            actions.advance_wrecks(Actions.SINK_TIME*0.25)
            check(is_equal_approx(float(resumed.get_meta("patrol_sink_phase",-1.0)),0.75),"Resumes from previous elapsed time")
            actions.advance_wrecks(Actions.SINK_TIME*0.25)
            check(actions.wreck_count()==0 and not scene.has_node("EfectoHundimientoM01_M01-E"),"Wreck removed at original deadline")
            check(board.get("state")==next_result["state"],"Cleanup preserves second authoritative state")
        else:
            finish()
            return
        await capture_live(view,actions,board,"sink_end",wreck_focus)
        # An orphan from a non-visible cell must be rejected, not added.
        var private_model: Node3D=preload("res://scripts/ui/UnitModels3D.gd").build("patrol",1,true,6)
        private_model.name="Unidad3D_M01-test-hidden"
        private_model.set_meta("cell",hidden)
        check(not actions.play_wreck(private_model) and private_model.get_parent()==null,"Reject hidden-cell visual")
        private_model.free()
        # Detached controller-owned visuals may only resume on the same
        # public viewer and cell. No private tactical metadata is restored.
        var transfer: Node3D=Models.build("patrol",1,true,6)
        transfer.name="Unidad3D_M01-transfer-probe"
        transfer.set_meta("cell",target)
        check(actions.play_wreck(transfer),"Public transfer probe")
        actions.advance_wrecks(Actions.SINK_TIME*0.2)
        var carried: Array[Dictionary]=actions.take_wrecks_for_refresh()
        check(carried.size()==1 and actions.wreck_count()==0 and transfer.get_parent()==null,"Single detached visual ownership")
        if carried.size()==1:
            var wrong_view: Dictionary=carried[0].duplicate()
            wrong_view["viewer"]=1-int(scene.get_meta("viewer",0))
            check(not actions.resume_wreck(wrong_view),"Reject transfer across viewers")
            var hidden_cell: Dictionary=carried[0].duplicate()
            hidden_cell["cell"]=hidden
            check(not actions.resume_wreck(hidden_cell),"Reject transfer into fog")
            var expired: Dictionary=carried[0].duplicate()
            expired["elapsed"]=Actions.SINK_TIME
            check(not actions.resume_wreck(expired),"Reject expired transfer")
            check(actions.resume_wreck(carried[0]) and actions.wreck_count()==1,"Resume valid public transfer")
            check(not actions.resume_wreck(carried[0]),"Cannot adopt same model twice")
            actions.advance_wrecks(Actions.SINK_TIME)
        if is_instance_valid(transfer) and transfer.get_parent()==null and not transfer.is_queued_for_deletion():
            transfer.free()
    # Counterattack defeat is also a confirmed public event. A nearby
    # allied scout keeps the cell visible after the attacker is destroyed.
    view.call("close_view")
    var counter_units: Array=[
        Roles.make_unit("M01-H",0,landing,"patrol"),
        Roles.make_unit("M01-E",1,target,"patrol"),
        Roles.make_unit("M01-ally",0,Vector2i(1,2),"patrol")]
    counter_units[0]["hp"]=1
    var counter_state: Dictionary=Session.start(counter_units,terrain,0,true)
    var counter_result: Dictionary=Session.attack(counter_state,"M01-H","M01-E")
    var attacker_hp: int=-1
    for unit in counter_result.get("state",{}).get("units",[]):
        if str(unit.get("id",""))=="M01-H":
            attacker_hp=int(unit.get("hp",-1))
    check(bool(counter_result.get("valid",false)) and attacker_hp==0,"Counterattack lethal fixture")
    board.set("state",counter_state.duplicate(true))
    board.set("selected_id","")
    check(view.open_from_board(board),"Open counterattack fixture")
    check(view.tap_battle_cell(landing) and view.tap_battle_cell(target) and view.tap_battle_cell(target),"Confirm counterattack defeat")
    check(board.get("state")==counter_result.get("state",{}),"Counterattack state parity")
    scene=view.get("_scene") as Node3D
    var counter_wreck: Node3D=scene.get_node_or_null("EfectoHundimientoM01_M01-H") as Node3D
    check(counter_wreck!=null and not scene.has_node("Unidad3D_M01-H"),"Defeated attacker becomes visual wreck only")
    var counter_wreck_id: int=counter_wreck.get_instance_id() if counter_wreck!=null else 0
    var counter_actions: Actions=scene.get_node_or_null("M01_AccionesBatalla") as Actions
    if counter_wreck!=null and counter_actions!=null:
        counter_actions.set_process(false)
        counter_actions.advance_wrecks(Actions.SINK_TIME*0.35)
        await capture_live(view,counter_actions,board,"counter_sink",counter_wreck.position)
    view.call("close_view")
    await process_frame
    await process_frame
    check(counter_wreck_id!=0 and not is_instance_id_valid(counter_wreck_id),"Closing view destroys active sinking effect")
    # Damage persists while idle, without requiring orders or exposing fog.
    var idle_units: Array=[
        Roles.make_unit("M01-idle-d2",0,landing,"patrol"),
        Roles.make_unit("M01-idle-d3",1,target,"patrol"),
        Roles.make_unit("M01-idle-clean",0,origin,"patrol"),
        Roles.make_unit("M01-idle-hidden",1,hidden,"patrol")]
    idle_units[0]["hp"]=4
    idle_units[1]["hp"]=2
    idle_units[3]["hp"]=2
    var idle_state: Dictionary=Session.start(idle_units,terrain,0,true)
    board.set("state",idle_state.duplicate(true))
    board.set("selected_id","")
    check(view.open_from_board(board),"Open public idle-damage fixture")
    scene=view.get("_scene") as Node3D
    actions=scene.get_node_or_null("M01_AccionesBatalla") as Actions
    var d2: Node3D=scene.get_node_or_null("Unidad3D_M01-idle-d2") as Node3D
    var d3: Node3D=scene.get_node_or_null("Unidad3D_M01-idle-d3") as Node3D
    var healthy: Node3D=scene.get_node_or_null("Unidad3D_M01-idle-clean") as Node3D
    check(actions!=null and d2!=null and d3!=null and healthy!=null,"Real public damaged and healthy models")
    if actions!=null and d2!=null and d3!=null and healthy!=null:
        check(actions.ambient_count()==2 and actions.is_processing(),"Only two public damaged units animate")
        check(not scene.has_node("Unidad3D_M01-idle-hidden"),"No hidden smoke or fire model")
        actions.set_process(false)
        var smoke: Node3D=d2.get_node("DanoPatrulla/Humo") as Node3D
        var fire: Node3D=d3.get_node("DanoPatrulla/Fuego") as Node3D
        var clean_fx: Node3D=healthy.get_node("DanoPatrulla/Humo") as Node3D
        var smoke_before: Transform3D=smoke.transform
        var fire_before: Transform3D=fire.transform
        var clean_before: Transform3D=clean_fx.transform
        var d2_before: Transform3D=d2.transform
        var d3_before: Transform3D=d3.transform
        var meshes_before: int=scene.find_children("*","MeshInstance3D",true,false).size()
        actions.advance_ambient(Actions.AMBIENT_INTERVAL*0.5)
        check(smoke.transform==smoke_before and fire.transform==fire_before,"Ambient updates throttled")
        actions.advance_ambient(Actions.AMBIENT_INTERVAL*0.5)
        check(not smoke.transform.is_equal_approx(smoke_before) and not fire.transform.is_equal_approx(fire_before),"Idle D2 smoke and D3 flame move")
        check(d2.transform==d2_before and d3.transform==d3_before and clean_fx.transform==clean_before,"No movement or healthy FX drift")
        check(smoke.visible and fire.visible and not clean_fx.visible,"Damage visibility unchanged")
        check(scene.find_children("*","MeshInstance3D",true,false).size()==meshes_before and board.get("state")==idle_state,"No extra meshes or gameplay mutation")
        # Capture two genuine frames with identical camera and tactical state.
        # The only intentional change is the bounded idle FX clock.
        var ambient_focus: Vector3=(d2.position+d3.position)*0.5+Vector3(0,0.40,0)
        await capture_live(view,actions,board,"ambient_a",ambient_focus,4.5)
        actions.advance_ambient(Actions.AMBIENT_PERIOD*0.25)
        await capture_live(view,actions,board,"ambient_b",ambient_focus,4.5)
        check(captures.get("ambient_a.png","")=="" or captures.get("ambient_a.png","")!=captures.get("ambient_b.png",""),"Idle FX frames differ")
        check(actions.play_hit("M01-idle-d3",0.2),"Confirmed hit controller can reserve a damaged model")
        actions.set_process(false)
        var reserved: Transform3D=fire.transform
        actions.advance_ambient(Actions.AMBIENT_INTERVAL)
        check(fire.transform==reserved,"Ambient does not override pending hit")
        actions.advance_hits(Actions.HIT_TIME+0.2)
        actions.advance_hits(Actions.HIT_TIME)
        check(actions.hit_count()==0,"Hit reservation released")
        var released: Transform3D=fire.transform
        actions.advance_ambient(Actions.AMBIENT_INTERVAL)
        check(not fire.transform.is_equal_approx(released),"Ambient resumes after hit cleanup")
        # Simulate visibility invalidation on the visual copy only.
        var public_cells: Dictionary=scene.get_meta("public_cells").duplicate(true)
        public_cells[target]["visible"]=false
        scene.set_meta("public_cells",public_cells)
        var obscured: Transform3D=fire.transform
        actions.advance_ambient(Actions.AMBIENT_INTERVAL)
        check(actions.ambient_count()==1 and fire.transform==obscured,"No ambient updates for obscured cells")
        d2.queue_free()
        actions.advance_ambient(Actions.AMBIENT_INTERVAL)
        check(actions.ambient_count()==0 and not actions.is_processing(),"Deleted last damaged model disables idle processing")
        check(board.get("state")==idle_state,"Ambient never changes authoritative state")
    view.call("close_view")
    view.queue_free()
    board.queue_free()
    await process_frame
    var expected_names: Array=["move.png","attack_impact.png","slow_impact.png","sink_start.png","sink_mid.png","sink_end.png","counter_sink.png","ambient_a.png","ambient_b.png"]
    check(captures.size()==expected_names.size(),"Nine actual battle captures")
    for name in expected_names:
        check(captures.has(name) and str(captures.get(name,"")).length()==64,"Evidence hash "+name)
    var manifest: FileAccess=FileAccess.open(LIVE_OUTPUT+"/evidence.json",FileAccess.WRITE)
    check(manifest!=null,"Open live evidence manifest")
    if manifest!=null:
        manifest.store_string(JSON.stringify(captures,"  "))
        manifest.close()
    finish()
