extends SceneTree

# The actual production TouchBoard, confirmation bridge and modal 3D scene.
# No simulated board, mock order engine or separate preview actor.
const Board=preload("res://scripts/ui/TouchBoard.gd")
const View=preload("res://scripts/ui/Battle3DMapView.gd")
const Terrain=preload("res://scripts/ui/BattleTerrain3D.gd")
const Orders=preload("res://scripts/ui/Battle3DOrders.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Session=preload("res://scripts/core/BattleSession.gd")
const Models=preload("res://scripts/ui/UnitModels3D.gd")
const OUT="res://build/qa/a07-v3"
const FLASH_OUT="res://build/qa/a07-live-flash"
var failures: int=0

func check(ok: bool,message: String) -> void:
    if not ok:
        failures+=1
        push_error("A07 live orders: "+message)

func _initialize() -> void:
    call_deferred("_run")

func _state(air_duel: bool=false) -> Dictionary:
    var tiles: Array=[]
    for y in range(8):
        var row: Array=[]
        for x in range(10):
            row.append("plain")
        tiles.append(row)
    var units: Array=[
        Roles.make_unit("A07-M",0,Vector2i(2,2),"fighter"),
        Roles.make_unit("A07-A",0,Vector2i(5,4),"fighter"),
        Roles.make_unit("A08-E",1,Vector2i(6,4),"bomber"),
        Roles.make_unit("G01-E",1,Vector2i(9,7),"line")]
    if air_duel:
        var enemy: Dictionary=Roles.make_unit("A07-E",1,Vector2i(6,4),"fighter")
        # Synthetic QA fixture only: preserve both actors for visible hit and counterfire.
        enemy["defense"]=3
        enemy["attack"]=3
        units[2]=enemy
    return Session.start(units,tiles,0,false,false,false,false,false)

func _unit(state: Dictionary,id: String) -> Dictionary:
    for unit in state.get("units",[]):
        if str(unit.get("id",""))==id:
            return unit
    return {}

func _actions(view: Control) -> Node:
    var scene:=view.get("_scene") as Node3D
    return scene.get_node_or_null("A07_AccionesBatalla") if scene!=null else null

func _model(view: Control,id: String) -> Node3D:
    var scene:=view.get("_scene") as Node3D
    return scene.get_node_or_null("Unidad3D_"+id) as Node3D if scene!=null else null

func _prepare(view: Control,board: Control,id: String,target: Vector2i,kind: String) -> bool:
    if not Orders.select(board,id) or not bool(view.call("open_from_board",board)):
        return false
    var intent: Dictionary=Orders.legal_intent(board.get("state"),id,target)
    return str(intent.get("kind",""))==kind and bool(view.call("_preview_3d_intent",intent))

func _capture(filename: String) -> void:
    if DisplayServer.get_name()=="headless":
        return
    await process_frame
    await process_frame
    await process_frame
    DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
    var shot: Image=root.get_texture().get_image()
    check(shot!=null and not shot.is_empty(),"real battle viewport screenshot")
    if shot!=null and not shot.is_empty():
        check(shot.save_png(OUT+"/"+filename+".png")==OK,"archive "+filename)

# Compare the actual reduced-resolution 3D viewport at an identical pose.
# Root HUD, minimap and touch indicators are excluded from the measurement.
func _check_live_flash(view: Control,flash: MeshInstance3D,label: String) -> void:
    if not is_instance_valid(flash) or flash.mesh==null or not flash.is_visible_in_tree():
        check(false,"missing visible native "+label+" flash")
        return
    if DisplayServer.get_name()=="headless":
        return
    var target:=view.get("preview") as SubViewport
    var camera:=view.get("camera") as Camera3D
    if target==null or camera==null:
        check(false,"missing real 3D viewport and camera")
        return
    var bounds: AABB=flash.mesh.get_aabb()
    var low:=Vector2(INF,INF)
    var high:=Vector2(-INF,-INF)
    for i in range(8):
        var corner: Vector3=bounds.position+bounds.size*Vector3(float(i&1),float((i>>1)&1),float((i>>2)&1))
        var world: Vector3=flash.to_global(corner)
        if camera.is_position_behind(world):
            check(false,"live flash behind real camera")
            return
        var pixel: Vector2=camera.unproject_position(world)
        low=Vector2(minf(low.x,pixel.x),minf(low.y,pixel.y))
        high=Vector2(maxf(high.x,pixel.x),maxf(high.y,pixel.y))
    await process_frame
    await process_frame
    await process_frame
    var on: Image=target.get_texture().get_image()
    flash.hide()
    await process_frame
    await process_frame
    await process_frame
    var off: Image=target.get_texture().get_image()
    flash.show()
    if on==null or off==null or on.is_empty() or off.is_empty() or on.get_size()!=off.get_size():
        check(false,"invalid same-pose flash viewport capture")
        return
    var x0: int=maxi(0,floori(low.x)-2)
    var y0: int=maxi(0,floori(low.y)-2)
    var x1: int=mini(on.get_width(),ceili(high.x)+3)
    var y1: int=mini(on.get_height(),ceili(high.y)+3)
    if x0>=x1 or y0>=y1:
        check(false,"flash region outside actual viewport")
        return
    var changed: int=0
    for y in range(y0,y1):
        for x in range(x0,x1):
            var a: Color=on.get_pixel(x,y)
            var b: Color=off.get_pixel(x,y)
            if maxf(absf(a.r-b.r),maxf(absf(a.g-b.g),absf(a.b-b.b)))>0.04:
                changed+=1
    print("A07 live %s raw viewport %dx%d flash ROI %dx%d: %d changed pixels"%[
        label,on.get_width(),on.get_height(),x1-x0,y1-y0,changed])
    check(changed>0,"confirmed "+label+" flash contributes actual tactical pixels")
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(FLASH_OUT))==OK,
        "live flash proof directory")
    check(on.save_png(FLASH_OUT+"/"+label+"-on.png")==OK,"archive visible "+label)
    check(off.save_png(FLASH_OUT+"/"+label+"-off.png")==OK,"archive hidden "+label)

# A separate native scene isolates clock edge cases without inventing
# additional orders or changing the authoritative board fixture.
func _clock_aircraft(host: Node3D,id: String,stage: int=0) -> Node3D:
    var aircraft:=Models.build("fighter",0,true,6)
    if aircraft==null:
        return null
    aircraft.name="Unidad3D_"+id
    aircraft.set_meta("visual_layer","air")
    Models.set_fighter_damage(aircraft,stage)
    host.add_child(aircraft)
    return aircraft

func _test_clock_edges() -> void:
    var host:=Node3D.new()
    root.add_child(host)
    var actor:=_clock_aircraft(host,"CLOCK-A")
    var target:=_clock_aircraft(host,"CLOCK-T",2)
    var driver:=Terrain.FighterActions.new()
    host.add_child(driver)
    driver.set_process(false)
    if actor==null or target==null:
        check(false,"clock fixture creates native models")
        host.free()
        return
    check(driver.play("CLOCK-A","attack",actor.position),"clock starts real native attack")
    check(driver.queue_impact("CLOCK-A",true,0.25),"deferred own impact queued")
    check(driver.queue_impact("CLOCK-T",false,0.25),"parallel target impact queued")
    check(not driver.queue_impact("CLOCK-A",false,0.0),"duplicate queued impact rejected")
    driver.set_process(false)
    driver.advance(0.9)
    driver.set_process(false)
    check(driver.active() and not actor.has_meta("tarvoka_a07_live_hit"),
        "own hit waits while attack is running")
    check(not target.has_meta("tarvoka_a07_live_hit"),"parallel target interval already completed")
    # Only 0.2s of this 0.4s frame remains after the primary finishes.
    # The 0.25s own-hit delay must not be exhausted by the full frame.
    driver.advance(0.4)
    driver.set_process(false)
    check(not driver.active() and driver.impact_active() and not actor.has_meta("tarvoka_a07_live_hit"),
        "hitch cannot consume deferred hit delay prematurely")
    driver.advance(0.10)
    driver.set_process(false)
    check(actor.has_meta("tarvoka_a07_live_hit"),"deferred reaction starts on correct residual clock")
    driver.advance(0.42)
    driver.set_process(false)
    check(driver.impact_active() and actor.has_meta("tarvoka_a07_live_hit"),"reaction remains until its own duration ends")
    driver.advance(0.02)
    driver.set_process(false)
    check(not driver.impact_active() and not actor.has_meta("tarvoka_a07_live_hit"),
        "reaction ends and restores clean pose")
    check(driver.play("CLOCK-A","attack",actor.position),"start second attack for invalid delta")
    driver.set_process(false)
    driver.advance(NAN)
    driver.advance(INF)
    driver.advance(-1.0)
    check(driver.active() and is_zero_approx(float(driver.get("_elapsed"))),
        "invalid or negative delta cannot corrupt clock")
    check(not driver.queue_impact("CLOCK-T",false,NAN),"invalid impact delay rejected")
    check(driver.queue_impact("CLOCK-T",false,0.25),"queue impact on soon removed target")
    target.free()
    driver.advance(0.15)
    driver.advance_ambient(0.15)
    driver.set_process(false)
    check(not driver.impact_active() and driver.ambient_count()==0,"freed target removed from impact and ambient lists")
    actor.free()
    driver.advance(0.10)
    check(not driver.active() and not driver.is_processing() and str(driver.get("_kind")).is_empty(),
        "freed active actor releases driver and stops idle processing")
    host.free()

func _test_crash_clock_edges() -> void:
    var host:=Node3D.new()
    root.add_child(host)
    var wrecks:=Terrain.FighterWrecks.new()
    host.add_child(wrecks)
    var aircraft:=Models.build("fighter",0,true,6)
    if aircraft==null:
        check(false,"crash fixture creates native aircraft")
        host.free()
        return
    var origin:=Vector3(0,2.7,0)
    check(not wrecks.adopt(aircraft,origin,0.2,INF),"invalid crash delay rejected without taking ownership")
    check(aircraft.get_parent()==null,"rejected adoption leaves caller ownership")
    if not wrecks.adopt(aircraft,origin,0.2,0.25):
        check(false,"valid crash fixture adopted")
        aircraft.free()
        host.free()
        return
    wrecks.set_process(false)
    wrecks.advance(NAN)
    wrecks.advance(INF)
    wrecks.advance(-0.25)
    check(wrecks.count()==1 and not aircraft.visible and aircraft.position.is_equal_approx(origin),
        "invalid crash deltas cannot consume delay or change pose")
    wrecks.advance(0.20)
    check(not aircraft.visible,"crash remains hidden before scheduled start")
    wrecks.advance(0.15)
    check(aircraft.visible and aircraft.position.y<origin.y,"crash advances after valid delay")
    aircraft.free()
    wrecks.advance(0.10)
    check(wrecks.count()==0 and not wrecks.is_processing() and wrecks.is_queued_for_deletion(),
        "externally retired wreck releases its driver")
    host.free()

func _run() -> void:
    root.size=Vector2i(1152,648)
    _test_clock_edges()
    _test_crash_clock_edges()
    var board:=Board.new()
    board.ai_enabled=false
    board.autosave_enabled=false
    root.add_child(board)
    board.state=_state()
    board.require_order_confirmation=true
    var view:=View.new()
    root.add_child(view)
    view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    await process_frame
    var before: Dictionary=board.state.duplicate(true)
    var dest:=Vector2i(3,2)
    check(_prepare(view,board,"A07-M",dest,"move"),"real move preview")
    var actions:=_actions(view)
    check(actions!=null and not bool(actions.call("active")) and board.state==before,
        "preview never changes state or plays a flight")
    check(actions!=null and not actions.is_processing(),"healthy idle fleet has no per-frame animation driver")
    var old_position: Vector3=Terrain.world_at(Vector2i(2,2))+Vector3(
        0,Terrain.height_at(view.get("_cells"),Vector2i(2,2))+2.45,0)
    var expected: Dictionary=Session.move(before,"A07-M",dest)
    check(bool(expected.get("valid",false)),"reference engine move legal")
    view.call("_confirm_3d_order")
    actions=_actions(view)
    var model:=_model(view,"A07-M")
    check(actions!=null and model!=null and bool(actions.call("active")),
        "confirmed move starts native playback on rebuilt authoritative aircraft")
    check(board.state==expected.get("state",{}),"one authoritative move, no duplicate state writes")
    if actions!=null and model!=null and bool(actions.call("active")):
        actions.set_process(false)
        var final_position: Vector3=Terrain.world_at(dest)+Vector3(
            0,Terrain.height_at(view.get("_cells"),dest)+2.45,0)
        check(model.position.is_equal_approx(old_position),"starts at old air altitude")
        check(not bool(actions.call("play","missing","move",old_position)),"missing/hidden model rejected")
        actions.call("advance",0.425)
        actions.set_process(false)
        check(model.position.distance_to(final_position)>0.2 and model.position.y>2.0,
            "actual interpolated flight at air altitude")
        await _capture("a07-battle-flight")
        actions.call("advance",0.5)
        check(not bool(actions.call("active")) and model.position.is_equal_approx(final_position),
            "flight settles at authoritative destination")
        check(not model.has_meta("tarvoka_a07_live_action"),"flight marker cleared")
    var after_move: Dictionary=board.state.duplicate(true)
    var target:=Vector2i(6,4)
    check(_prepare(view,board,"A07-A",target,"attack"),"real attack preview")
    actions=_actions(view)
    check(actions!=null and not bool(actions.call("active")) and board.state==after_move,
        "attack preview leaves HP and action untouched")
    var expected_attack: Dictionary=Session.attack(after_move,"A07-A","A08-E")
    check(bool(expected_attack.get("valid",false)),"reference engine attack legal")
    view.call("_confirm_3d_order")
    actions=_actions(view)
    model=_model(view,"A07-A")
    check(board.state==expected_attack.get("state",{}),"only engine resolves damage/turn/stock")
    check(actions!=null and model!=null and bool(actions.call("active")),"confirmed attack starts native playback")
    if actions!=null and model!=null and bool(actions.call("active")):
        actions.set_process(false)
        var position_before: Vector3=model.position
        var rig:=model.get_node_or_null("FighterAirframe") as Node3D
        var flash:=rig.get_node_or_null("FighterAttackFlash") as MeshInstance3D if rig!=null else null
        actions.call("advance",0.22)
        actions.set_process(false)
        check(flash!=null and flash.visible and flash.scale.is_equal_approx(Vector3(0.30,0.30,0.44)),
            "actual confirmed attack flash at boosted tactical scale")
        await _check_live_flash(view,flash,"attack")
        await _capture("a07-battle-attack")
        actions.call("advance",1.0)
        check(not bool(actions.call("active")) and model.position.is_equal_approx(position_before),
            "attack ends at original cell")
        check(flash!=null and not flash.visible and flash.scale.is_equal_approx(Vector3(0.15,0.15,0.22)),"attack flash clears and restores inspection scale")
    # Both participants in a real air duel survive; their visual loss is
    # taken from the engine's confirmed exchange, not a second damage roll.
    board.state=_state(true)
    var duel_before: Dictionary=board.state.duplicate(true)
    check(_prepare(view,board,"A07-A",target,"attack"),"air duel preview")
    var duel: Dictionary=Session.attack(duel_before,"A07-A","A07-E")
    check(bool(duel.get("valid",false)) and bool(duel.get("counter_spent",false)) and
        int(duel.get("counter_damage",0))>0,"air duel fixture MUST produce authoritative counterfire")
    view.call("_confirm_3d_order")
    actions=_actions(view)
    model=_model(view,"A07-A")
    var enemy:=_model(view,"A07-E")
    check(board.state==duel.get("state",{}),"exact confirmed air exchange")
    check(actions!=null and model!=null and enemy!=null and bool(actions.call("impact_active")),
        "visible surviving aircraft queued for impact")
    if actions!=null and model!=null and enemy!=null:
        actions.set_process(false)
        var enemy_hp: int=int(_unit(board.state,"A07-E").get("hp",0))
        check(enemy_hp>0 and enemy_hp<9,"fixture enemy survives actual HP loss")
        var enemy_pos: Vector3=enemy.position
        var own_pos: Vector3=model.position
        actions.call("advance",0.35)
        actions.set_process(false)
        check(enemy.has_meta("tarvoka_a07_live_hit"),"defender reacts during attack")
        check(not model.has_meta("tarvoka_a07_live_hit"),"counterfire waits for attacker pose")
        var hit_flash:=enemy.find_child("FighterImpactFlash",true,false) as MeshInstance3D
        check(hit_flash!=null and hit_flash.visible,"defender flash visible during confirmed hit window")
        await _check_live_flash(view,hit_flash,"impact")
        await _capture("a07-battle-impact")
        actions.call("advance",0.74)
        actions.set_process(false)
        check(bool(actions.call("active")) and not model.has_meta("tarvoka_a07_live_hit"),
            "no counterfire while primary attack is still active")
        actions.call("advance",0.02)
        actions.set_process(false)
        check(not bool(actions.call("active")),"primary attack finishes before its own impact")
        actions.call("advance",0.35)
        actions.set_process(false)
        check(model.has_meta("tarvoka_a07_live_hit"),"counterfire reaction actually starts after attack")
        # Completing the timeline never changes HP, position or ownership.
        actions.call("advance",1.0)
        actions.set_process(false)
        check(not bool(actions.call("active")) and not bool(actions.call("impact_active")) and
            enemy.position.is_equal_approx(enemy_pos) and model.position.is_equal_approx(own_pos),
            "air duel restores both authoritative cells")
        check(not enemy.has_meta("tarvoka_a07_live_hit") and not model.has_meta("tarvoka_a07_live_hit"),
            "all impact markers cleared")
        check(board.state==duel.get("state",{}),"animation never changes confirmed state")
        if Models.fighter_damage_stage(enemy)>=2:
            check(int(actions.call("ambient_count"))>=1,"damaged public aircraft registered")
            var smoke:=enemy.find_child("FighterDamageSmoke",true,false) as Node3D
            if smoke!=null:
                var resting: Transform3D=smoke.transform
                actions.call("advance_ambient",0.15)
                actions.set_process(false)
                check(not smoke.transform.is_equal_approx(resting),"real 8Hz smoke moves in battle")
        check(not bool(actions.call("queue_impact","missing",true,0.0)),"missing/hidden impact rejected")
    # A defeated aircraft is absent from the new tactical scene, but the
    # exact old public mesh may survive briefly as an isolated crash effect.
    board.state=_state(true)
    for unit in board.state["units"]:
        if str(unit.get("id",""))=="A07-E":
            unit["hp"]=2
    var kill_before: Dictionary=board.state.duplicate(true)
    check(_prepare(view,board,"A07-A",target,"attack"),"confirmed defeat setup")
    var old_enemy:=_model(view,"A07-E")
    var old_instance: int=old_enemy.get_instance_id() if old_enemy!=null else 0
    var kill: Dictionary=Session.attack(kill_before,"A07-A","A07-E")
    check(bool(kill.get("valid",false)) and int(_unit(kill.get("state",{}),"A07-E").get("hp",0))==0,
        "reference engine confirms defeat")
    view.call("_confirm_3d_order")
    var battle:=view.get("_scene") as Node3D
    var wrecks:=battle.get_node_or_null("A07_CrashEffects") as Node3D if battle!=null else null
    check(board.state==kill.get("state",{}),"only the engine confirms destruction")
    check(_model(view,"A07-E")==null,"defeated actor absent from normal tactical scene")
    check(wrecks!=null and int(wrecks.call("count"))==1,"one transient public wreck")
    if wrecks!=null and wrecks.get_child_count()==1:
        wrecks.set_process(false)
        var wreck:=wrecks.get_child(0) as Node3D
        check(wreck!=null and wreck.get_instance_id()==old_instance and
            not str(wreck.name).begins_with("Unidad3D_") and
            not wreck.has_meta("cell") and not wreck.has_meta("faction") and
            not wreck.has_meta("selected") and bool(wreck.get_meta("tarvoka_a07_crash_visual_only",false)),
            "actual old model adopted, no selectable unit or duplicate actor")
        check(Models.fighter_damage_stage(wreck)==4 and not wreck.visible,"D4 scheduled behind confirmed shot")
        var altitude: float=wreck.position.y
        wrecks.call("advance",0.70)
        check(wreck.visible and wreck.position.y<altitude,"real damaged model falls toward terrain")
        await _capture("a07-battle-crash")
        wrecks.call("advance",2.0)
        await process_frame
        await process_frame
        check(not is_instance_valid(wreck) and not is_instance_valid(wrecks),
            "crash mesh and its driver released after bounded lifetime")
        check(_model(view,"A07-E")==null and board.state==kill.get("state",{}),
            "no persistent wreck actor or state mutation")
    # Stale quote: mutate the board outside the quote, then confirm. No VFX.
    board.state=_state()
    check(_prepare(view,board,"A07-M",dest,"move"),"stale quote setup")
    board.state["a07_test_nonce"]=1
    var stale: Dictionary=board.state.duplicate(true)
    view.call("_confirm_3d_order")
    actions=_actions(view)
    check(board.state==stale and actions!=null and not bool(actions.call("active")),
        "stale confirmation is rejected and cannot animate")
    if actions!=null:
        check(not bool(actions.call("play","G01-E","attack",Vector3.ZERO)),
            "unrelated ground model cannot enter A07 playback")
        check(not bool(actions.call("impact_active")),"stale order has no impact playback")
    var stale_scene:=view.get("_scene") as Node3D
    check(stale_scene!=null and not stale_scene.has_node("A07_CrashEffects"),"rejected order creates no wreck")
    view.queue_free()
    board.queue_free()
    await process_frame
    await process_frame
    if failures==0:
        print("PASS A07 real confirmed battle orders")
    quit(0 if failures==0 else 1)
