extends SceneTree

const Storage = preload("res://tests/helpers/ExternalQaProfile.gd")

const Board=preload("res://scripts/ui/TouchBoard.gd")
const Radar=preload("res://scripts/ui/BattleMinimap.gd")
const Overlay=preload("res://scripts/ui/CampMapOverlay.gd")
const Session=preload("res://scripts/core/BattleSession.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Scenarios=preload("res://scripts/core/Scenarios.gd")
const Visibility=preload("res://scripts/core/Visibility.gd")
const Camps=preload("res://scripts/core/CampTactics.gd")
const Iso=preload("res://scripts/ui/IsoProjection.gd")
const Codec=preload("res://scripts/core/SaveCodec.gd")
const VFX=preload("res://scripts/ui/BattleVFX.gd")
const Report=preload("res://scripts/ui/BattleReport.gd")

func _initialize()->void:
    call_deferred("_run")

func _camp(kind:String,cell:Vector2i,side:int)->Dictionary:
    return {"kind":kind,"pos":cell,"owner":side,"hp":5,"max_hp":5,"vision":2 if kind=="reconocimiento" else 0}

func _positions(markers:Array)->Dictionary:
    var found:Dictionary={}
    for marker in markers:
        assert(marker.size()==3)
        assert(not marker.has("hp") and not marker.has("vision"))
        found[marker["pos"]]=marker["owner"]
    return found

func _capture(view:SubViewport)->Image:
    for _frame in range(4):
        await process_frame
    await RenderingServer.frame_post_draw
    return view.get_texture().get_image()

func _changed_pixels(before:Image,after:Image,center:Vector2,radius:int)->int:
    var changed:int=0
    for y in range(maxi(0,int(center.y)-radius),mini(before.get_height(),int(center.y)+radius+1)):
        for x in range(maxi(0,int(center.x)-radius),mini(before.get_width(),int(center.x)+radius+1)):
            var a:Color=before.get_pixel(x,y)
            var b:Color=after.get_pixel(x,y)
            if absf(a.r-b.r)+absf(a.g-b.g)+absf(a.b-b.b)>0.15:
                changed+=1
    return changed

func _marker_center(board:Control,cell:Vector2i,is_iso:bool)->Vector2:
    if is_iso:
        var half:float=Iso.half_width(board.size,board.iso_zoom,Vector2i(10,8))
        return Iso.center(cell,board.size,board.iso_zoom,board.iso_pan,Vector2i(10,8))+Vector2(half*0.62,0)
    return board._board_origin()+(Vector2(cell)+Vector2(0.8,0.8))*board._cell_size()

# Exercise the real radar cache across legal movement, turn handoff,
# structural destruction and save restoration. Explored cells must never
# turn the cached live camp marker into a stale enemy contact.
func _check_radar_lifecycle(board:Control,radar:Control,view:SubViewport,map:Array)->void:
    var cell:=Vector2i(4,2)
    var state:Dictionary=Session.start([
        Roles.make_unit("scout_blue",0,Vector2i(3,2),"line"),
        Roles.make_unit("guard_red",1,Vector2i(8,6),"line")
    ],map,0,true)
    state["camps"]=[_camp("defensivo",cell,1)]
    state=Visibility.update_exploration(state)
    assert(Camps.valid(state))
    var initial:Dictionary=state.duplicate(true)
    var save_text:String=Codec.encode(state)
    assert(not save_text.is_empty())
    board.ai_enabled=false
    board.set_isometric(false)
    board.state=state
    board.queue_redraw()
    radar.queue_redraw()
    await _capture(view)
    assert(_positions(radar.cached_snapshot["camps"]).has(cell))
    var built:int=radar.cache_rebuild_count
    var reused:int=radar.cache_reuse_count
    radar.queue_redraw()
    await _capture(view)
    assert(radar.cache_rebuild_count==built and radar.cache_reuse_count>reused)
    # Move exactly three tiles; the enemy camp remains explored, but
    # is now outside the living scout's radius.
    var moved:Dictionary=Session.move(state,"scout_blue",Vector2i(0,2))
    assert(moved["valid"])
    var hidden_state:Dictionary=moved["state"]
    assert(not Visibility.visible_cells(hidden_state,0).has(cell))
    assert(Visibility.explored_cells(hidden_state,0).has(cell))
    board.state=hidden_state
    board.queue_redraw()
    radar.queue_redraw()
    await _capture(view)
    assert(radar.cache_rebuild_count>built and radar.cached_snapshot["camps"].is_empty())
    built=radar.cache_rebuild_count
    # Hand off to Red. Its own structure must appear even without a unit
    # nearby, then disappear again for Blue, with the same radar instance.
    var red:Dictionary=Session.end_turn(hidden_state)
    assert(red["valid"] and red["state"]["faction"]==1)
    board.state=red["state"]
    board.queue_redraw()
    radar.queue_redraw()
    await _capture(view)
    assert(radar.cache_rebuild_count>built and _positions(radar.cached_snapshot["camps"]).has(cell))
    built=radar.cache_rebuild_count
    var blue:Dictionary=Session.end_turn(red["state"])
    assert(blue["valid"] and blue["state"]["faction"]==0)
    board.state=blue["state"]
    board.queue_redraw()
    radar.queue_redraw()
    await _capture(view)
    assert(radar.cache_rebuild_count>built and radar.cached_snapshot["camps"].is_empty())
    var returned:Dictionary=Session.move(blue["state"],"scout_blue",Vector2i(3,2))
    assert(returned["valid"])
    board.state=returned["state"]
    board.queue_redraw()
    radar.queue_redraw()
    await _capture(view)
    assert(_positions(radar.cached_snapshot["camps"]).has(cell))
    var shot:Dictionary=Session.attack_camp(returned["state"],"scout_blue",cell)
    assert(shot["valid"] and shot["destroyed"])
    built=radar.cache_rebuild_count
    board.state=shot["state"]
    board.queue_redraw()
    radar.queue_redraw()
    await _capture(view)
    assert(radar.cache_rebuild_count>built and radar.cached_snapshot["camps"].is_empty())
    # Loading the earlier save restores the actual marker instead of
    # reusing the destroyed state. No mutation of the saved source.
    var restored:Dictionary=Codec.decode(save_text)
    assert(restored==initial and state==initial)
    built=radar.cache_rebuild_count
    board.state=restored
    board.queue_redraw()
    radar.queue_redraw()
    await _capture(view)
    assert(radar.cache_rebuild_count>built and _positions(radar.cached_snapshot["camps"]).has(cell))
    assert(board.state==initial)
    print("PASS camp radar lifecycle: cache reuse, movement fog, hotseat, destruction and save restoration")

# Rendering snapshots must not turn malformed ownership/HP into an
# apparently friendly camp, even when the caller already has sight.
# Preserve the other valid markers and never modify the input.
func _check_marker_integrity(state:Dictionary)->void:
    var expected:Dictionary=state.duplicate(true)
    expected["camps"].remove_at(0)
    for viewer in [0,1]:
        var remaining:Array=Overlay.snapshots(expected,viewer)
        for reason in ["owner_string","owner_array","kind_int","hp_string","hp_array",
            "hp_zero","hp_over_max","max_hp_missing","max_hp_excessive","pos_type",
            "pos_outside","blocked_tile","short_row"]:
            var bad:Dictionary=state.duplicate(true)
            var camp:Dictionary=bad["camps"][0]
            var cell:Vector2i=camp["pos"]
            match reason:
                "owner_string":
                    camp["owner"]=str(viewer)
                "owner_array":
                    camp["owner"]=[viewer]
                "kind_int":
                    camp["kind"]=0
                "hp_string":
                    camp["hp"]="5"
                "hp_array":
                    camp["hp"]=[5]
                "hp_zero":
                    camp["hp"]=0
                "hp_over_max":
                    camp["hp"]=6
                "max_hp_missing":
                    camp.erase("max_hp")
                "max_hp_excessive":
                    camp["max_hp"]=10001
                "pos_type":
                    camp["pos"]=Vector2(cell)
                "pos_outside":
                    camp["pos"]=Vector2i(-1,cell.y)
                "blocked_tile":
                    bad["terrain"][cell.y][cell.x]="water"
                "short_row":
                    # All other markers on this row are also out of bounds.
                    bad["terrain"][cell.y].resize(cell.x)
            var before:Dictionary=bad.duplicate(true)
            var actual:Array=Overlay.snapshots(bad,viewer)
            if reason=="short_row":
                assert(not _positions(actual).has(cell))
                assert(not _positions(actual).has(Vector2i(4,2)))
                assert(actual.size()==2)
            else:
                assert(actual==remaining)
            assert(bad==before)
        var empty:Dictionary=state.duplicate(true)
        empty["terrain"]=[]
        assert(Overlay.snapshots(empty,viewer).is_empty())
        var fog:Dictionary=state.duplicate(true)
        fog["fog_enabled"]=true
        fog=Visibility.update_exploration(fog)
        var sight:Dictionary=Visibility.visible_cells(fog,viewer)
        var valid:Array=Overlay.snapshots(fog,viewer,sight)
        assert(valid==Overlay.snapshots(fog,viewer))
        var marker:Dictionary=fog["camps"][0]
        marker["owner"]=str(viewer)
        var removed:Dictionary=fog.duplicate(true)
        removed["camps"].remove_at(0)
        assert(Overlay.snapshots(fog,viewer,sight)==Overlay.snapshots(removed,viewer,sight))
        assert(Overlay.snapshots(fog,viewer)==Overlay.snapshots(removed,viewer))
    print("PASS camp public markers: strict owner and health types, map bounds and fog parity")


# A structural hit uses the same lifetime/budget as combat effects, but
# a different label and marker position. Capture both real renderers,
# using an unchanged post-order state with and without the visual effect.
func _check_structural_feedback(board:Control,view:SubViewport,map:Array)->void:
    var rules:Dictionary={"construction":{"defensivo":{"cost":80,"hp":7},
        "reconocimiento":{"cost":70,"hp":5,"vision":2},
        "suministros":{"cost":90,"hp":6},"medico":{"cost":60,"hp":5}},
        "medical":{"medical_hp":2,"medical_cost":40}}
    var target:=Vector2i(4,2)
    var initial:Dictionary=Session.start([
        Roles.make_unit("attacker",0,Vector2i(3,2),"line"),
        Roles.make_unit("occupant",1,target,"line")
    ],map,0,true,false,true)
    var configured:Dictionary=Session.configure_camps(initial,rules)
    assert(configured["valid"])
    initial=configured["state"]
    initial["camps"]=[{"kind":"defensivo","owner":1,"pos":target,
        "hp":7,"max_hp":7,"vision":0}]
    initial=Visibility.update_exploration(initial)
    board.ai_enabled=false
    board.require_order_confirmation=true
    board.set_process(false)
    for iso in [false,true]:
        board.set_isometric(iso)
        board.state=initial.duplicate(true)
        board.selected_id="attacker"
        board.combat_effects.clear()
        var before:Dictionary=board.state.duplicate(true)
        assert(board.prepare_camp_order(target))
        assert(board.combat_effects.is_empty() and board.state==before)
        board.cancel_prepared_order()
        assert(board.combat_effects.is_empty() and board.state==before)
        assert(board.prepare_camp_order(target))
        var expected:Dictionary=Session.attack_camp(before,"attacker",target)
        assert(expected["valid"] and not expected["destroyed"])
        assert(board.confirm_pending_order())
        assert(board.state==expected["state"] and board.combat_effects.size()==1)
        var effect:Dictionary=board.combat_effects[0].duplicate(true)
        assert(effect["structure"] and not effect["destroyed"] and effect["damage"]==expected["damage"])
        assert(effect["origin"]==Vector2i(3,2) and effect["target"]==target)
        assert(effect["counter_damage"]==0 and not effect["consumed"])
        assert(board.state["units"][1]==before["units"][1])
        assert(VFX.damage_labels(effect)["target"]=="-%d PV CAMP." % expected["damage"])
        var unchanged:Dictionary=board.state.duplicate(true)
        board.combat_effects.clear()
        board.queue_redraw()
        var bare:Image=await _capture(view)
        effect["elapsed"]=0.32
        board.combat_effects.append(effect)
        board.queue_redraw()
        var rendered:Image=await _capture(view)
        assert(_changed_pixels(bare,rendered,_marker_center(board,target,iso),16)>3)
        assert(board.state==unchanged and Codec.decode(Codec.encode(board.state))==unchanged)
        # Expiry is the normal queue lifetime; no residual damage marker.
        board.combat_effects[0]["elapsed"]=0.54
        board._process(0.05)
        assert(board.combat_effects.is_empty())
    # An AI attacker may have legal range without its origin being visible.
    # Do not leak its role, heading, consumption or any hidden position.
    board.ai_enabled=true
    for mode in ["hidden","visible_origin_hidden","visible_both"]:
        var cell:=Vector2i(5,4)
        var observer:=Vector2i(1,1) if mode=="hidden" else Vector2i(5,3)
        var state:Dictionary=Session.start([
            Roles.make_unit("observer",0,observer,"line"),
            Roles.make_unit("gun",1,Vector2i(7,4),"artillery")
        ],map,1,true)
        state["units"][0]["vision"]=3 if mode=="visible_both" else 1
        state["camps"]=[{"kind":"defensivo","owner":0,"pos":cell,
            "hp":1,"max_hp":7,"vision":0}]
        state=Visibility.update_exploration(state)
        var shot:Dictionary=Session.attack_camp(state,"gun",cell)
        assert(shot["valid"] and shot["destroyed"])
        board.combat_effects.clear()
        board.unit_headings.clear()
        board.state=shot["state"]
        board._record_camp_attack_effect(state,shot,"gun")
        if mode=="hidden":
            assert(board.combat_effects.is_empty() and board.unit_headings.is_empty())
        else:
            assert(board.combat_effects.size()==1)
            var hit:Dictionary=board.combat_effects[0]
            assert(hit["damage"]==1 and hit["destroyed"] and hit["counter_damage"]==0)
            assert(hit["origin"]==(Vector2i(7,4) if mode=="visible_both" else Vector2i(-1,-1)))
            if mode=="visible_origin_hidden":
                assert(hit["attacker_role"].is_empty() and board.unit_headings.is_empty())
            else:
                assert(board.unit_headings["gun"]==Vector2i(-2,0))
            for repeat in range(12):
                board._record_camp_attack_effect(state,shot,"gun")
            assert(board.combat_effects.size()==8)
        assert(board.state==shot["state"])
    board.combat_effects.clear()
    board.unit_headings.clear()
    board.set_process(true)
    print("PASS camp structural feedback: actual confirmed order, classic/iso pixels, expiry and hidden origins")


# A visual receipt belongs to the presenting side and the current
# in-memory session. Real hotseat handoff and successful disk restore
# must remove transient structure impacts; failed restore changes none.
func _check_structural_effect_handoff(board:Control,map:Array)->void:
    var profile:Dictionary={"construction":{"defensivo":{"cost":80,"hp":7},
        "reconocimiento":{"cost":70,"hp":5,"vision":2},
        "suministros":{"cost":90,"hp":6},"medico":{"cost":60,"hp":5}},
        "medical":{"medical_hp":2,"medical_cost":40}}
    var path:String="user://qa_camp_effect_handoff.json"
    board.ai_enabled=false
    board.require_order_confirmation=true
    board.autosave_enabled=false
    board.set_process(false)
    for side in [0,1]:
        var target:=Vector2i(3 if side==0 else 6,2)
        var origin:Vector2i=target+Vector2i(-1 if side==0 else 1,0)
        var rival:=Vector2i(8 if side==0 else 1,6)
        var state:Dictionary=Session.start([
            Roles.make_unit("attacker",side,origin,"line"),
            Roles.make_unit("reserve",1-side,rival,"line")
        ],map,side,true,false,true)
        var configured:Dictionary=Session.configure_camps(state,profile)
        assert(configured["valid"])
        state=configured["state"]
        state["camps"]=[{"kind":"defensivo","owner":1-side,"pos":target,
            "hp":1,"max_hp":7,"vision":0}]
        state=Visibility.update_exploration(state)
        assert(not Visibility.visible_cells(state,1-side).has(origin))
        board.state=state.duplicate(true)
        board.selected_id="attacker"
        board.pending_order.clear()
        board.combat_effects.clear()
        board.unit_headings.clear()
        assert(board.save_game(path))
        assert(board.prepare_camp_order(target) and board.confirm_pending_order())
        assert(board.combat_effects.size()==1 and board.combat_effects[0]["destroyed"])
        assert(board.unit_headings.has("attacker") and board.state["camps"].is_empty())
        var damaged:Dictionary=board.state.duplicate(true)
        var effects:Array=board.combat_effects.duplicate(true)
        assert(not board.load_game("invalid-path"))
        assert(board.state==damaged and board.combat_effects==effects)
        var handed:Dictionary=Session.end_turn(damaged)
        assert(handed["valid"])
        board.finish_turn()
        assert(board.state==handed["state"] and board.presentation_viewer()==1-side)
        assert(board.combat_effects.is_empty() and board.unit_headings.is_empty())
        assert(board.pending_order.is_empty() and board.inspected_cell==Vector2i(-1,-1))
        assert(board.load_game(path))
        assert(board.state==state and board.presentation_viewer()==side)
        assert(board.prepare_camp_order(target)==false) # No selection after restore.
        board.selected_id="attacker"
        assert(board.prepare_camp_order(target) and board.confirm_pending_order())
        assert(board.state==damaged and board.combat_effects.size()==1)
        assert(board.load_game(path))
        assert(board.state==state and board.combat_effects.is_empty())
        assert(board.unit_headings.is_empty() and board.pending_order.is_empty())
        assert(board.selected_id.is_empty() and board.inspected_cell==Vector2i(-1,-1))
    for suffix in ["",".bak",".tmp"]:
        var file:String=path+suffix
        if FileAccess.file_exists(file):
            assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(file))==OK)
    board.set_process(true)
    print("PASS camp impact handoff: both factions, failed load isolation and successful save restoration")


# The 2D marker and radar must use the same profile authority as the
# fog observation, even when a caller passes a precomputed sight map.
func _check_marker_profiles(state:Dictionary)->void:
    var configured:Dictionary=state.duplicate(true)
    configured[Camps.RULES_FIELD]={"construction":{
        "defensivo":{"cost":80,"hp":5},
        "reconocimiento":{"cost":70,"hp":5,"vision":2},
        "suministros":{"cost":90,"hp":5},
        "medico":{"cost":60,"hp":5}},
        "medical":{"medical_hp":2,"medical_cost":40}}
    assert(Camps.valid(configured))
    for viewer in [0,1]:
        for fog in [false,true]:
            var valid:Dictionary=configured.duplicate(true)
            valid["fog_enabled"]=fog
            valid=Visibility.update_exploration(valid)
            var all_sight:Dictionary=Visibility.visible_cells(configured,viewer)
            var baseline:Array=Overlay.snapshots(valid,viewer,all_sight)
            assert(baseline.size()==4)
            assert(Radar.safe_snapshot(valid,viewer)["camps"]==Overlay.snapshots(valid,viewer))
            for index in range(4):
                var removed:Dictionary=valid.duplicate(true)
                removed["camps"].remove_at(index)
                var expected:Array=Overlay.snapshots(removed,viewer)
                var expected_override:Array=Overlay.snapshots(removed,viewer,all_sight)
                for defect in ["hp_profile","vision_profile","extra_field"]:
                    var bad:Dictionary=valid.duplicate(true)
                    var camp:Dictionary=bad["camps"][index]
                    match defect:
                        "hp_profile":
                            camp["max_hp"]=6
                        "vision_profile":
                            camp["vision"]=3 if camp["kind"]=="reconocimiento" else 1
                        "extra_field":
                            camp["invalid"]=true
                    var before:Dictionary=bad.duplicate(true)
                    assert(not Camps.valid(bad))
                    assert(Overlay.snapshots(bad,viewer)==expected)
                    assert(Overlay.snapshots(bad,viewer,all_sight)==expected_override)
                    assert(Radar.safe_snapshot(bad,viewer)["camps"]==expected)
                    assert(bad==before)
            var malformed:Dictionary=valid.duplicate(true)
            malformed[Camps.RULES_FIELD]=null
            assert(Overlay.snapshots(malformed,viewer,all_sight).is_empty())
            assert(Radar.safe_snapshot(malformed,viewer)["camps"].is_empty())
            # Terminal review still shows valid structures but must not
            # turn malformed data into a public marker.
            var terminal:Dictionary=valid.duplicate(true)
            terminal["winner"]=viewer
            assert(Overlay.snapshots(terminal,viewer).size()==4)
            terminal["camps"][0]["max_hp"]=6
            assert(Overlay.snapshots(terminal,viewer).size()==3)
    print("PASS camp marker profile parity: 48 malformed entries, both viewers, fog/radar/terminal and override")


func _run()->void:
    if not Storage.begin(["user://tarvoka_autosave_v1.json", "user://tarvoka_battle_v1.json", "user://tarvoka_display_preferences_v1.cfg", "user://qa_camp_effect_handoff.json"]):
        push_error("camp_map_overlays QA requires a pre-start isolated profile; use tools/run_isolated_godot_qa.py")
        quit(1)
        return
    var state:Dictionary=Session.start([
        Roles.make_unit("guard",0,Vector2i(3,2),"line"),
        Roles.make_unit("foe",1,Vector2i(8,6),"tank")
    ],Scenarios.terrain(0),0,false,false,true,true)
    state["camps"]=[
        _camp("suministros",Vector2i(3,2),0),
        _camp("medico",Vector2i(4,2),0),
        _camp("defensivo",Vector2i(4,3),1),
        _camp("reconocimiento",Vector2i(8,6),1)]
    assert(Camps.valid(state))
    _check_marker_integrity(state)
    _check_marker_profiles(state)
    _check_ambiguous_cells(state)
    var original:Dictionary=state.duplicate(true)
    assert(Overlay.snapshots(state,0).size()==4)
    assert(Radar.safe_snapshot(state,0)["camps"]==Overlay.snapshots(state,0))
    assert(Overlay.snapshots(state,-1).is_empty())
    var fog:Dictionary=state.duplicate(true)
    fog["fog_enabled"]=true
    fog=Visibility.update_exploration(fog)
    fog["explored"]["0"].append(Vector2i(8,6))
    var hidden:Dictionary=_positions(Overlay.snapshots(fog,0))
    assert(hidden.has(Vector2i(3,2)) and hidden.has(Vector2i(4,2)))
    assert(hidden.has(Vector2i(4,3)) and not hidden.has(Vector2i(8,6)))
    assert(Radar.safe_snapshot(fog,0)["camps"]==Overlay.snapshots(fog,0))
    var side_one:Dictionary=_positions(Overlay.snapshots(fog,1))
    assert(side_one.has(Vector2i(8,6)) and side_one.has(Vector2i(4,3)))
    assert(Radar.safe_snapshot(fog,1)["camps"]==Overlay.snapshots(fog,1))
    var no_camps:Dictionary=state.duplicate(true)
    no_camps.erase("camps")
    assert(Overlay.snapshots(no_camps,0).is_empty())
    assert(not Radar.safe_snapshot(no_camps,0).has("camps"))
    var removed:Dictionary=state.duplicate(true)
    removed["camps"].remove_at(1)
    assert(not _positions(Overlay.snapshots(removed,0)).has(Vector2i(4,2)))
    var ended:Dictionary=fog.duplicate(true)
    ended["winner"]=0
    assert(Overlay.snapshots(ended,0).size()==4)
    assert(state==original)
    if DisplayServer.get_name()!="headless":
        var view:=SubViewport.new()
        view.size=Vector2i(1024,640)
        view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
        root.add_child(view)
        var board:Control=Board.new()
        board.ai_enabled=false
        board.battery_saver=true
        board.autosave_enabled=false
        board.size=Vector2(760,620)
        view.add_child(board)
        board.state=no_camps.duplicate(true)
        board.selected_id=""
        board.set_isometric(false)
        var radar:Control=Radar.new()
        radar.position=Vector2(770,15)
        radar.size=Vector2(240,180)
        view.add_child(radar)
        radar.set_board(board)
        board.queue_redraw()
        var bare:Image=await _capture(view)
        board.state=state.duplicate(true)
        board.queue_redraw()
        radar.queue_redraw()
        var rendered:Image=await _capture(view)
        assert(not bare.is_empty() and not rendered.is_empty())
        var tile:float=board._cell_size()
        var center:Vector2=board._board_origin()+Vector2(4.8,2.8)*tile
        assert(_changed_pixels(bare,rendered,center,10)>3,"Classic camp badge missing")
        var bounds:Rect2=Radar.local_bounds(radar.size,Vector2i(10,8))
        var radar_cell:Vector2=radar.position+bounds.position+Vector2(4.5,2.5)*bounds.size/Vector2(10,8)
        assert(_changed_pixels(bare,rendered,radar_cell,10)>2,"Radar camp diamond missing")
        assert(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://artifacts"))==OK)
        assert(rendered.save_png("res://artifacts/tarvoka_camps_classic_radar.png")==OK)
        board.set_isometric(true)
        board.state=no_camps.duplicate(true)
        board.queue_redraw()
        radar.queue_redraw()
        var iso_bare:Image=await _capture(view)
        board.state=state.duplicate(true)
        board.queue_redraw()
        radar.queue_redraw()
        var iso_rendered:Image=await _capture(view)
        var hw:float=Iso.half_width(board.size,board.iso_zoom,Vector2i(10,8))
        var iso_center:Vector2=Iso.center(Vector2i(4,2),board.size,board.iso_zoom,board.iso_pan,Vector2i(10,8))+Vector2(hw*0.62,0)
        assert(_changed_pixels(iso_bare,iso_rendered,iso_center,10)>3,"Isometric camp badge missing")
        assert(iso_rendered.save_png("res://artifacts/tarvoka_camps_iso_radar.png")==OK)
        assert(board.state==original)
        # Real rendering regression for the merged hotseat viewer. A marker
        # must use the same viewer as terrain, units and the radar. Flat
        # terrain plus non-recon camps keeps sight unchanged by the fixture.
        var plain_map:Array=[]
        for y in range(8):
            var row:Array=[]
            row.resize(10)
            row.fill("plain")
            plain_map.append(row)
        var blue_cell:=Vector2i(2,2)
        var red_cell:=Vector2i(7,5)
        var hotseat:Dictionary=Session.start([
            Roles.make_unit("blue",0,Vector2i(1,1),"line"),
            Roles.make_unit("red",1,Vector2i(8,6),"line")
        ],plain_map,1,true)
        hotseat["camps"]=[_camp("suministros",blue_cell,0),_camp("medico",red_cell,1)]
        assert(Camps.valid(hotseat))
        hotseat=Visibility.update_exploration(hotseat)
        for viewer in [0,1]:
            var own:Vector2i=blue_cell if viewer==0 else red_cell
            var hostile:Vector2i=red_cell if viewer==0 else blue_cell
            var sight:Dictionary=Visibility.visible_cells(hotseat,viewer)
            assert(sight.has(own) and not sight.has(hostile))
            var public_markers:Dictionary=_positions(Overlay.snapshots(hotseat,viewer,sight))
            assert(public_markers.size()==1 and public_markers.get(own,-1)==viewer)
        for is_iso in [false,true]:
            board.set_isometric(is_iso)
            for mode in [{"ai":false,"turn":0,"viewer":0},{"ai":false,"turn":1,"viewer":1},{"ai":true,"turn":1,"viewer":0}]:
                var scene:Dictionary=hotseat.duplicate(true)
                scene["faction"]=mode["turn"]
                board.ai_enabled=mode["ai"]
                var expected:int=int(mode["viewer"])
                var own:Vector2i=blue_cell if expected==0 else red_cell
                var hostile:Vector2i=red_cell if expected==0 else blue_cell
                var without:Dictionary=scene.duplicate(true)
                without.erase("camps")
                board.state=without
                board.queue_redraw()
                radar.queue_redraw()
                var no_markers:Image=await _capture(view)
                board.state=scene
                board.queue_redraw()
                radar.queue_redraw()
                var markers:Image=await _capture(view)
                var own_center:Vector2=_marker_center(board,own,is_iso)
                var hidden_center:Vector2=_marker_center(board,hostile,is_iso)
                assert(_changed_pixels(no_markers,markers,own_center,10)>3,"Active viewer's camp missing")
                assert(_changed_pixels(no_markers,markers,hidden_center,10)<=2,"Hidden opposing camp rendered")
                assert(board.state==scene)
        await _check_radar_lifecycle(board,radar,view,plain_map)
        await _check_structural_feedback(board,view,plain_map)
        _check_structural_effect_handoff(board,plain_map)
        view.queue_free()
        await process_frame
    print("PASS camp map overlays: public snapshot, no stale enemy, classic/iso/radar, no gameplay changes")
    if not Storage.finish():
        push_error("camp_map_overlays QA profile changed during test")
        quit(1)
        return
    print("PASS camp_map_overlays profile isolation: temporary player data preserved through native scene lifecycle")
    quit(0)

func _check_ambiguous_cells(state:Dictionary)->void:
    for viewer in [0,1]:
        for fog in [false,true]:
            var baseline:Dictionary=state.duplicate(true)
            if fog:
                baseline["fog_enabled"]=true
                baseline=Visibility.update_exploration(baseline)
            var all_sight:Dictionary=Visibility.visible_cells(state,viewer)
            for index in range(4):
                var source:Dictionary=baseline["camps"][index]
                var cell:Vector2i=source["pos"]
                var removed:Dictionary=baseline.duplicate(true)
                removed["camps"].remove_at(index)
                for defect in ["identical","opposite","malformed"]:
                    var bad:Dictionary=baseline.duplicate(true)
                    var sibling:Dictionary=source.duplicate(true)
                    if defect=="opposite":
                        sibling["owner"]=1-source["owner"]
                    elif defect=="malformed":
                        sibling["hp"]="5"
                    bad["camps"].append(sibling)
                    var before:Dictionary=bad.duplicate(true)
                    assert(not Camps.valid(bad) and Codec.encode(bad).is_empty())
                    assert(Visibility.visible_cells(bad,viewer)==Visibility.visible_cells(removed,viewer))
                    assert(Visibility.observed_state(bad,viewer)==Visibility.observed_state(removed,viewer))
                    assert(Overlay.snapshots(bad,viewer)==Overlay.snapshots(removed,viewer))
                    assert(Overlay.snapshots(bad,viewer,all_sight)==Overlay.snapshots(removed,viewer,all_sight))
                    assert(Radar.safe_snapshot(bad,viewer)["camps"]==Radar.safe_snapshot(removed,viewer)["camps"])
                    assert(Report.camp_inspection(bad,viewer,cell).is_empty())
                    assert(bad==before)
    print("PASS camp ambiguous public cells: 48 duplicate cases, sight, observation, radar, inspection and override")
