extends SceneTree

const Threat = preload("res://scripts/ui/ThreatAwarenessData.gd")
const Painter = preload("res://scripts/ui/ThreatAwarenessPainter.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Hints = preload("res://scripts/core/TacticalHints.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Terrain = preload("res://scripts/core/TerrainTactics.gd")

func _initialize() -> void:
    call_deferred("_run")

func _plain() -> Array:
    var rows: Array = []
    for y in range(8):
        var row: Array = []
        for x in range(10):
            row.append("plain")
        rows.append(row)
    rows[3][4] = "forest" # Defense +1 and path cost 2.
    rows[2][3] = "mountain" # Defense +2 and expensive ascent.
    return rows

func _run() -> void:
    var own: Dictionary = Roles.make_unit("A",0,Vector2i(3,3),"line")
    var foe: Dictionary = Roles.make_unit("X",1,Vector2i(5,3),"tank")
    foe["move_points"] = 0 # Inspects only the enemy's static legal range.
    var unseen: Dictionary = Roles.make_unit("Y",1,Vector2i(9,7),"tank")
    unseen["move_points"] = 0
    var terrain: Array = _plain()
    _check_threat_authority(terrain)
    _check_threat_action_flags(terrain)
    _check_batched_threat_projection()
    var match_state: Dictionary = Session.start([own,foe,unseen],terrain,0,false,false,false,false)
    var city: Vector2i = Vector2i(2,3)
    match_state["economy"] = {"sites":[{"pos":city,"kind":"city","owner":0}],"credits":[0,0]}
    var original: Dictionary = match_state.duplicate(true)
    var data: Dictionary = Threat.preview(match_state,"A",0,false)
    assert(data["valid"] and data["unit_id"] == "A")
    assert(data["danger"] > 0)
    assert(data["cover"] > 0)
    assert(data["contacts"] >= 1)
    assert(data["cells"].has(Vector2i(3,3)))
    assert(data["cells"][Vector2i(3,3)]["current"])
    assert(data["cells"][Vector2i(4,3)]["threats"] == 1)
    assert(data["cells"][Vector2i(4,3)]["cover"] == 1)
    assert(data["cells"][Vector2i(3,2)]["cover"] == 2)
    assert(data["cells"][city]["cover"] == 1) # City not every base.
    assert(data["cells"][Vector2i(3,3)]["cover"] == 0)
    assert(match_state == original)
    assert(not Threat.preview(match_state,"Y",0)["valid"])
    assert(not Threat.preview(match_state,"A",8)["valid"])

    # Theoretical reach MUST NOT be changed by enemy supply, "acted" status
    # or already used moves: these facts are private to the enemy.
    var untrusted: Dictionary = original.duplicate(true)
    for unit in untrusted["units"]:
        if str(unit["id"]) == "X":
            unit["ammo"] = 0
            unit["fuel"] = 0
            unit["acted"] = true
            unit["moved"] = true
    assert(Threat.preview(untrusted,"A",0)["cells"] == data["cells"])
    var aircraft: Dictionary = Roles.make_unit("F",0,Vector2i(3,3),"fighter")
    var plane_state: Dictionary = Session.start([aircraft,foe],terrain,0,false,false,false,true)
    var plane_result: Dictionary = Threat.preview(plane_state,"F",0)
    assert(plane_result["valid"])
    assert(plane_result["danger"] == 0) # Ground-only tank cannot attack air.
    assert(plane_result["cover"] == 0) # Aircraft never inherits forest/mountain cover.

    # Fog: only current contacts are used, never last-known positions or
    # enemy supply, and only CURRENTLY VISIBLE tiles may receive glyphs.
    var fog_state: Dictionary = Session.start([own,foe,unseen],terrain,0,true,false,false,false)
    fog_state["economy"] = original["economy"].duplicate(true)
    var masked: Dictionary = Threat.preview(fog_state,"A",0)
    assert(masked["valid"] and masked["fog"])
    assert(masked["danger"] > 0)
    var visible: Dictionary = Visibility.visible_cells(fog_state,0)
    assert(not visible.has(Vector2i(9,7)))
    for cell in masked["cells"]:
        assert(visible.has(cell))
    var fog_changed: Dictionary = fog_state.duplicate(true)
    for unit in fog_changed["units"]:
        if str(unit["id"]) == "Y":
            unit["hp"] = 1
            unit["ammo"] = 0
            unit["fuel"] = 0
            unit["attack_range"] = 8
            unit["move_points"] = 10
    assert(Threat.preview(fog_changed,"A",0) == masked)

    var inactive: Dictionary = original.duplicate(true)
    inactive["faction"] = 1
    assert(not Threat.preview(inactive,"A",0,true)["valid"])
    var red: Dictionary = Threat.preview(inactive,"X",1,false)
    assert(red["valid"])
    assert(not Threat.preview(inactive,"A",1,false)["valid"])
    inactive["winner"] = 0
    assert(not Threat.preview(inactive,"X",1)["valid"])

    # Rendering is visual-only and never changes a match, pending order or
    # selection. All three surfaces reuse the same already redacted preview.
    var main: Control = load("res://scenes/Main.tscn").instantiate()
    root.add_child(main)
    await process_frame
    main.board.autosave_enabled = false
    main.board.ai_enabled = false
    main.board.state = original.duplicate(true)
    main.board.selected_id = "A"
    main.board.pending_order.clear()
    main._set_compact_hud(true)
    main._process(0.0)
    assert(main.compact_threat_button.visible)
    assert(not main.board.threat_preview_enabled)
    assert(main.board.threat_preview().get("valid",false) == false)
    var before: Dictionary = main.board.state.duplicate(true)
    main.compact_threat_button.emit_signal("pressed")
    assert(main.board.threat_preview_enabled)
    assert(main.board.threat_preview()["cells"] == data["cells"])
    assert(main.board.state == before)
    assert(main.compact_threat_button.text.contains("Riesgo"))
    assert(main.compact_threat_button.text.contains(str(data["danger"])))
    assert(not main.sidebar_threat_button.disabled)
    main.board.queue_redraw()
    await process_frame
    main.board.set_isometric(true)
    main._minimap_preference = true
    main._apply_minimap_visibility()
    main.battle_minimap.queue_redraw()
    await process_frame
    assert(main.battle_minimap.visible)
    assert(main.board.threat_preview()["cells"] == data["cells"])
    assert(main.board.state == before)
    assert(main.board.selected_id == "A")

    # Pending attack/move is NEVER cleared when showing/hiding risk marks.
    main.board.pending_order = {"kind":"move","unit_id":"A","cell":Vector2i(4,3)}
    var staged: Dictionary = main.board.pending_order.duplicate(true)
    main.expanded_threat_button.emit_signal("pressed")
    assert(not main.board.threat_preview_enabled)
    assert(main.board.pending_order == staged)
    main.sidebar_threat_button.emit_signal("pressed")
    assert(main.board.threat_preview_enabled)
    assert(main.board.pending_order == staged)
    assert(main.board.state == before)
    main.board.pending_order.clear()

    main.board.state = fog_state.duplicate(true)
    main._process(0.0)
    assert(main.board.threat_preview()["fog"])
    assert(main.board.state == fog_state)
    main.board.state = inactive.duplicate(true)
    main.board.ai_enabled = true
    main._process(0.0)
    assert(not main.board.threat_preview()["valid"])
    main.queue_free()
    print("PASS threat awareness: real legal destinations, visible enemy potential, city/mountain cover, air domains, 3 map surfaces, fog and no mutations")
    quit(0)


func _check_threat_authority(terrain: Array) -> void:
    var phase_denied: int=0
    var actor_denied: int=0
    var recoveries: int=0
    for side in [0,1]:
        for fog in [false,true]:
            var base: Dictionary=Session.start([
                Roles.make_unit("A",0,Vector2i(3,3),"line"),
                Roles.make_unit("X",1,Vector2i(6,3),"line")
            ],terrain,side,fog)
            var uid: String="A" if side==0 else "X"
            var expected: Dictionary=Threat.preview(base,uid,side)
            assert(expected["valid"] and expected["fog"]==fog)
            for field in ["winner","faction"]:
                for bad in [null,false,"0",2,-2,"missing"]:
                    var state: Dictionary=base.duplicate(true)
                    if bad is String and bad=="missing":
                        state.erase(field)
                    else:
                        state[field]=bad
                    var frozen: Dictionary=state.duplicate(true)
                    var denied: Dictionary=Threat.preview(state,uid,side)
                    assert(not denied["valid"] and denied["cells"].is_empty() and denied["contacts"]==0)
                    assert(state==frozen)
                    phase_denied+=1
            for field in ["id","hp","faction","pos"]:
                var state: Dictionary=base.duplicate(true)
                for unit in state["units"]:
                    if unit["id"]==uid:
                        unit[field]={"id":7,"hp":"10","faction":str(side),"pos":"3,3"}[field]
                var frozen: Dictionary=state.duplicate(true)
                var denied: Dictionary=Threat.preview(state,uid,side)
                assert(not denied["valid"] and denied["cells"].is_empty() and state==frozen)
                actor_denied+=1
            assert(Threat.preview(base,uid,side)==expected)
            recoveries+=1
    assert(phase_denied==48 and actor_denied==16 and recoveries==4)
    print("PASS threat public authority: 48 invalid phases, 16 invalid actors, 4 exact recoveries, no mutation")

# Risk remains a read-only advisor, but cannot claim an active actor when
# persisted order flags are malformed. Moved=true retains current-cell risk
# because an attack may still be legal; missing moved is valid legacy.
func _check_threat_action_flags(terrain: Array) -> void:
    var rejected: int=0
    var legal: int=0
    for side in [0,1]:
        for fog in [false,true]:
            var base: Dictionary=Session.start([
                Roles.make_unit("A",side,Vector2i(3,3),"line"),
                Roles.make_unit("X",1-side,Vector2i(5,3),"line")
            ],terrain,side,fog)
            var original: Dictionary=base.duplicate(true)
            var expected: Dictionary=Threat.preview(base,"A",side)
            assert(expected["valid"] and expected["destinations"]>0)
            for field in ["acted","moved"]:
                for index in range(8):
                    var state: Dictionary=base.duplicate(true)
                    if index==7:
                        state["units"][0].erase(field)
                    else:
                        state["units"][0][field]=[null,0,1,"false","",{},[]][index]
                    var frozen: Dictionary=state.duplicate(true)
                    var preview: Dictionary=Threat.preview(state,"A",side)
                    if field=="moved" and index==7:
                        assert(preview==expected)
                        legal+=1
                    else:
                        assert(not preview["valid"] and preview["cells"].is_empty() and preview["contacts"]==0)
                        rejected+=1
                    assert(state==frozen)
            for moved in [false,true]:
                var state: Dictionary=base.duplicate(true)
                state["units"][0]["moved"]=moved
                state["units"][0]["acted"]=false
                var frozen: Dictionary=state.duplicate(true)
                var preview: Dictionary=Threat.preview(state,"A",side)
                assert(preview["valid"] and preview["cells"].has(Vector2i(3,3)))
                if moved:
                    assert(preview["destinations"]==0)
                else:
                    assert(preview==expected)
                assert(state==frozen)
                legal+=1
                state["units"][0]["acted"]=true
                frozen=state.duplicate(true)
                assert(not Threat.preview(state,"A",side)["valid"] and state==frozen)
                rejected+=1
            assert(base==original)
    assert(rejected==68 and legal==12)
    print("PASS threat action flags: 68 denied actor states, 12 legal and legacy projections, immutable battle")

# Frozen risk path from cbced429: repeated per-enemy observations and
# complete friendly combat hints, before batch reuse.
static func _legacy_preview(state: Dictionary, selected_id: String, viewer: int,
        vs_ai: bool, required: Array, quote: Dictionary) -> Dictionary:
    quote.clear()
    var empty := {"valid":false,"unit_id":"","cells":{},"danger":0,
        "cover":0,"destinations":0,"contacts":0,"fog":false}
    if selected_id.is_empty() or viewer not in [0,1] or not state.get("terrain") is Array or not Rules.valid_terrain(state["terrain"]) or not state.get("units") is Array:
        return empty
    if not Threat.active_view(state,viewer,vs_ai):
        return empty
    var friend: Dictionary = {}
    for unit in state["units"]:
        if unit is Dictionary and unit.get("id") is String and unit["id"] == selected_id and unit.get("faction") is int and unit["faction"] == viewer and unit.get("hp") is int and unit["hp"] > 0:
            friend = unit
            break
    # Match turn readout/navigation semantics. Missing moved is legacy;
    # explicit malformed flags must not reach coercing turn helpers.
    if friend.is_empty() or not friend.get("acted") is bool or not friend.get("moved",false) is bool or not Turns.can_act(friend,viewer):
        return empty
    var terrain: Array = state["terrain"]
    var origin = friend.get("pos",null)
    if not origin is Vector2i or not Rules.inside(origin,terrain):
        return empty
    var hints: Dictionary = Hints.for_unit(state,selected_id)
    var destinations: Dictionary = hints.get("moves",{})
    if required.size()>3:
        return empty
    var requested: Dictionary={}
    for cell in required:
        if not cell is Vector2i or cell==origin or not Rules.inside(cell,terrain) or requested.has(cell) or not destinations.has(cell):
            return empty
        requested[cell]=destinations[cell]
    var positions: Array[Vector2i] = [origin]
    for destination in destinations:
        if destination is Vector2i and Rules.inside(destination,terrain):
            positions.append(destination)
    var fog: bool = Visibility.enabled(state)
    var visible: Dictionary = Visibility.visible_cells(state,viewer) if fog else {}
    if fog:
        for cell in requested:
            if not visible.has(cell):
                return empty
        if not required.is_empty() and not visible.has(origin):
            return empty
    var dangerous: Dictionary = {}
    var contacts := 0
    var selected_domain: String = Domains.domain(friend)
    # Prioritize information the player can actually observe. The enemy
    # inspector deliberately ignores unknown enemy ammo/fuel and actions.
    for enemy in state["units"]:
        if not enemy is Dictionary or int(enemy.get("faction",-1)) == viewer or int(enemy.get("hp",0)) <= 0:
            continue
        var enemy_pos = enemy.get("pos",null)
        if not enemy_pos is Vector2i or (fog and not visible.has(enemy_pos)):
            continue
        if selected_domain not in Domains.targets(enemy):
            continue
        var intel: Dictionary = Hints.inspect_enemy(state,str(enemy.get("id","")),viewer)
        if not bool(intel.get("valid",false)) or intel.get("attacks",{}).is_empty():
            continue
        contacts += 1
        var reach: Dictionary = intel["attacks"]
        for destination in positions:
            if reach.has(destination):
                dangerous[destination] = int(dangerous.get(destination,0))+1
    var cells: Dictionary = {}
    var threatened := 0
    var protected := 0
    for position in positions:
        if fog and not visible.has(position):
            continue
        var type: String = Terrain.tile_at(terrain,position)
        var cover := 0
        # Air and naval units do not benefit from LAND terrain coverage.
        if selected_domain == Domains.GROUND:
            cover = int(Terrain.COVER.get(type,0))
            if Terrain.city_at(state.get("economy",{}),position):
                cover += Terrain.CITY_COVER
        var threats: int = int(dangerous.get(position,0))
        if threats > 0:
            threatened += 1
        if cover > 0:
            protected += 1
        cells[position] = {
            "threats":threats,"cover":cover,
            "current":position == origin
        }
    if not required.is_empty():
        quote["source"]=origin
        quote["moves"]=requested
        quote["visible"]=visible
    return {
        "valid":true,"unit_id":selected_id,
        "cells":cells,"danger":threatened,"cover":protected,
        "destinations":maxi(0,cells.size()-1),
        "contacts":contacts,"fog":fog
    }

func _check_batched_threat_projection() -> void:
    var comparisons: int=0
    var receipts: int=0
    var pairs: int=0
    var sight_checks:int=0
    var sight_pairs:int=0
    var cleared:int=0
    for dims in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        var terrain:Array=[]
        for y in range(dims.y):
            var row:Array=[]
            for x in range(dims.x):
                row.append("forest" if (x+y)%7==0 else "plain")
            terrain.append(row)
        for side in [0,1]:
            var own:Dictionary=Roles.make_unit("OWN",side,Vector2i(3,3),"line")
            own["vision"]=8
            var army:Array=[own]
            var ids:Array[String]=[]
            for index in range(8):
                var cell:=Vector2i(5+index%4,1+index/4)
                var foe:Dictionary=Roles.make_unit("FOE%d"%index,1-side,cell,"tank" if index%2==0 else "line")
                army.append(foe)
                ids.append(foe["id"])
            var remote:Dictionary=Roles.make_unit("REMOTE",1-side,Vector2i(dims.x-1,dims.y-1),"tank")
            army.append(remote)
            ids.append("REMOTE")
            ids.append("OWN")
            ids.append("MISSING")
            ids.append("FOE0")
            for fog in [false,true]:
                var state:Dictionary=Session.start(army,terrain,side,fog,false,false,false)
                var frozen:Dictionary=state.duplicate(true)
                # Freeze the previous independent sight+observation path.
                var old_visible:Dictionary=Visibility.visible_cells(state,side) if fog else {}
                var old_observed:Dictionary=Visibility.observed_state(state,side)
                var shared:Dictionary={"stale":true}
                var new_observed:Dictionary=Visibility.observed_state(state,side,shared)
                assert(old_observed==new_observed and shared.get("visible",{})==old_visible and not shared.has("stale"))
                if fog:
                    shared["visible"].clear()
                    assert(new_observed==old_observed and Visibility.visible_cells(state,side)==old_visible)
                new_observed["units"].clear()
                assert(state==frozen and Visibility.observed_state(state,side)==old_observed)
                sight_checks+=1
                var old_samples:Array[float]=[]
                var new_samples:Array[float]=[]
                for repeat in range(2):
                    var old_time:int=0
                    var new_time:int=0
                    for arm in ([0,1,1,0] if repeat==0 else [1,0,0,1]):
                        var started:int=Time.get_ticks_usec()
                        var visible:Dictionary={}
                        var projected:Dictionary={}
                        if arm==0:
                            visible=Visibility.visible_cells(state,side) if fog else {}
                            projected=Visibility.observed_state(state,side)
                            old_time+=Time.get_ticks_usec()-started
                        else:
                            var out:Dictionary={}
                            projected=Visibility.observed_state(state,side,out)
                            visible=out.get("visible",{})
                            new_time+=Time.get_ticks_usec()-started
                        assert(projected==old_observed and visible==old_visible)
                    old_samples.append(old_time/2.0)
                    new_samples.append(new_time/2.0)
                    sight_pairs+=1
                print("SHARED_OBSERVATION_AB "+JSON.stringify({"map":str(dims),"side":side,"fog":fog,"old_us":old_samples,"new_us":new_samples}))
                var batch:Dictionary=Hints.inspect_enemies(state,ids,side)
                assert(batch.size()==11 and not batch["OWN"]["valid"] and not batch["MISSING"]["valid"])
                if fog:
                    assert(not batch["REMOTE"]["valid"])
                for uid in ids:
                    assert(batch[uid]==Hints.inspect_enemy(state,uid,side))
                    receipts+=1
                assert(batch["FOE0"]["valid"])
                batch["FOE0"]["attacks"].clear()
                assert(Hints.inspect_enemies(state,ids,side)["FOE0"]==Hints.inspect_enemy(state,"FOE0",side))
                var expected:Dictionary=_legacy_preview(state,"OWN",side,false,[],{})
                assert(expected["valid"] and expected["contacts"]>=4)
                assert(Threat.preview(state,"OWN",side)==expected)
                comparisons+=1
                var move:Dictionary=Hints.for_unit(state,"OWN")["moves"]
                assert(Hints.movement_for_units(state,["OWN"])["OWN"]==move)
                var eligible:Array=[]
                for cell in move:
                    if expected["cells"].has(cell):
                        eligible.append(cell)
                        if eligible.size()==3:
                            break
                assert(not eligible.is_empty())
                var old_quote:Dictionary={}
                var new_quote:Dictionary={}
                assert(_legacy_preview(state,"OWN",side,false,eligible,old_quote)==Threat.preview_with_routes(state,"OWN",side,false,eligible,new_quote))
                assert(old_quote==new_quote)
                comparisons+=1
                var prior:Array[float]=[]
                var current:Array[float]=[]
                for repeat in range(2):
                    var before:int=0
                    var after:int=0
                    for arm in ([0,1,1,0] if repeat==0 else [1,0,0,1]):
                        var start:int=Time.get_ticks_usec()
                        var answer:Dictionary=_legacy_preview(state,"OWN",side,false,[],{}) if arm==0 else Threat.preview(state,"OWN",side)
                        var elapsed:int=Time.get_ticks_usec()-start
                        assert(answer==expected)
                        if arm==0:
                            before+=elapsed
                        else:
                            after+=elapsed
                    prior.append(before/2.0)
                    current.append(after/2.0)
                    pairs+=1
                print("BATCH_THREAT_AB "+JSON.stringify({"map":str(dims),"side":side,"fog":fog,"contacts":expected["contacts"],"old_us":prior,"new_us":current}))
                assert(state==frozen)
                for invalid in [null,{},false]:
                    var bad:Dictionary=state.duplicate(true)
                    bad["units"]=invalid
                    var bad_frozen:Dictionary=bad.duplicate(true)
                    var stale:Dictionary={"visible":old_visible.duplicate(),"stale":true}
                    assert(Visibility.observed_state(bad,side,stale).is_empty() and stale.is_empty() and bad==bad_frozen)
                    cleared+=1
    assert(sight_checks==12 and sight_pairs==24 and cleared==36)
    print("PASS shared enemy observation sight: 12 exact detached projections, 24 paired samples, 36 stale masks cleared")
    assert(comparisons==24 and receipts==144 and pairs==24)
    print("PASS batched threat observation: 24 exact risk projections, 144 enemy receipts, 24 paired samples, detached results and immutable states")
