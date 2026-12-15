extends SceneTree
const Art=preload("res://scripts/ui/A03LoiteringArtV1.gd")
const Actions=preload("res://scripts/ui/A03BattleActionsV1.gd")
const Terrain=preload("res://scripts/ui/BattleTerrain3D.gd")
const Session=preload("res://scripts/core/BattleSession.gd")
const Rules=preload("res://scripts/core/Rules.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Board=preload("res://scripts/ui/TouchBoard.gd")
const BasicAI=preload("res://scripts/core/BasicAI.gd")
const View=preload("res://scripts/ui/Battle3DMapView.gd")
var failures:int=0
func _initialize()->void:
    call_deferred("_run")
func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        push_error("A03 COMMITTED: "+label)
func plain()->Array:
    var rows:Array=[]
    for y in range(Rules.HEIGHT):
        var row:Array=[]
        for x in range(Rules.WIDTH):
            row.append("plain")
        rows.append(row)
    check(Rules.valid_terrain(rows),"fixture uses supported authoritative map size")
    return rows
func scene_of(view:Control)->Node3D:
    return view.get("_scene") as Node3D
func driver(view:Control,required:bool=true)->Node:
    var scene:Node3D=scene_of(view)
    if not is_instance_valid(scene):
        check(false,"native scene present")
        return null
    var d:Node=scene.get_node_or_null(Actions.DRIVER)
    if required:
        check(d!=null,"native driver present")
    if d!=null:
        d.set_process(false)
    return d
func count(d:Node,kind:String)->int:
    if d==null:
        return 0
    var entries:Array=d.get("_effects")
    return entries.filter(func(e:Dictionary)->bool: return e.get("kind")==kind).size()
func fixture(state:Dictionary,cells:Dictionary)->Node3D:
    var scene:=Node3D.new()
    scene.set_meta("visual_only",true)
    scene.set_meta("public_cells",cells)
    scene.set_meta("viewer",0)
    Terrain._make_units(scene,state,cells,"",0)
    var d:=Actions.new()
    d.name=Actions.DRIVER
    scene.add_child(d)
    root.add_child(scene)
    d.set_process(false)
    return scene
# Real detailed and fast AI schedulers; never inject a receipt.
func _ai_turn_regression()->void:
    var drone:Dictionary=Roles.make_unit("ai_victim",0,Vector2i(3,2),"loitering")
    drone["hp"]=1
    var baseline:Dictionary=Session.start([drone,Roles.make_unit("ai_aa",1,Vector2i(2,2),"mobile_aa"),Roles.make_unit("ai_spare",0,Vector2i(1,5),"line")],plain(),1)
    var expected:Dictionary=BasicAI.step(baseline)
    var lethal:bool=expected.get("valid",false) and expected.get("action")=="attack" and expected.get("defender_id")=="ai_victim"
    check(lethal,"real BasicAI chooses lethal fixture")
    if not lethal:
        return
    var detailed_final:Dictionary={}
    for mode in [true,false]:
        var board:Control=Board.new()
        root.add_child(board)
        board.set_process(false)
        board.ai_enabled=true
        board.ai_detailed=mode
        board.autosave_enabled=false
        board.state=baseline.duplicate(true)
        board.selected_id=""
        var view:Control=View.new()
        root.add_child(view)
        await process_frame
        if not view.open_from_board(board):
            check(false,"AI live view opens")
            view.free()
            board.free()
            return
        if mode:
            check(board.call("_begin_ai_turn"),"real detailed AI starts")
            var ticks:int=0
            var saw_wreck:bool=false
            while bool(board.get("_ai_running")) and ticks<32:
                ticks+=1
                board.call("_process",2.0)
                if ticks==1:
                    check(board.state==expected["state"],"scheduler first step equals BasicAI")
                    check(not (view.get("_a03_ai_receipt") as Dictionary).is_empty(),"live signal captured real AI receipt")
                view.sync_live_battle(ticks)
                if view.visible:
                    var live:Node=driver(view,ticks==1)
                    if live!=null and count(live,"destroy")>0:
                        var wreck:Node3D=scene_of(view).get_node_or_null("EfectoRetiroA03_ai_victim") as Node3D
                        check(wreck!=null and not wreck.has_meta("cell") and not scene_of(view).has_node("Unidad3D_ai_victim"),"real AI nonselectable native wreck")
                        if wreck!=null:
                            saw_wreck=true
                            live.advance(2.0)
                            check(count(live,"destroy")==1 and not (wreck.get_node("Airframe") as Node3D).visible and (wreck.get_node("Effects/Flash") as MeshInstance3D).visible,"slow frame still presents interior retirement effect")
                            live.advance(2.0)
                            check(count(live,"destroy")==0,"real AI wreck expires after presented phase")
                check((view.get("_a03_ai_receipt") as Dictionary).is_empty(),"receipt consumed once by live sync")
            check(ticks<32 and not bool(board.get("_ai_running")),"bounded detailed turn completes")
            check(saw_wreck,"observable AI destruction rendered")
            detailed_final=board.state.duplicate(true)
        else:
            board.call("_play_ai_turn")
            check(board.state==detailed_final,"presentation cannot change authoritative turn outcome")
            check((view.get("_a03_ai_receipt") as Dictionary).is_empty(),"fast AI allocates no receipt")
            view.sync_live_battle(1)
            if view.visible:
                var live:Node=driver(view,false)
                check(count(live,"destroy")==0 and count(live,"attack")==0 and count(live,"impact")==0,"fast AI creates no A03 playback")
        view.close_view()
        view.free()
        board.free()

# Use a real authoritative movement with controlled public projection.
# Only an adjacent enemy move with BOTH endpoints public may animate.
func _fog_regression()->void:
    var origin:=Vector2i(3,2)
    var target:=Vector2i(4,2)
    var baseline:Dictionary=Session.start([Roles.make_unit("enemy_a03",1,origin,"loitering"),Roles.make_unit("observer",0,Vector2i(1,2),"line")],plain(),1)
    var moved:Dictionary=Session.move(baseline,"enemy_a03",target)
    check(moved.get("valid",false),"fog fixture actual authoritative move")
    if not moved.get("valid",false):
        return
    moved["action"]="move"
    moved["unit_id"]="enemy_a03"
    moved["destination"]=target
    var current:Dictionary=moved["state"]
    var original:Dictionary=current.duplicate(true)
    for mask in range(4):
        var cells:Dictionary={}
        for x in range(Rules.WIDTH):
            for y in range(Rules.HEIGHT):
                cells[Vector2i(x,y)]={"kind":"plain","seen":true,"visible":true}
        cells[origin]["visible"]=(mask&1)!=0
        cells[target]["visible"]=(mask&2)!=0
        var old:=fixture(baseline,cells)
        var captured:=Actions.capture(old,baseline,{"kind":"move","unit_id":"enemy_a03","cell":target},0,true)
        var receipt:=Actions.seal_ai(captured,{"kind":"move","unit_id":"enemy_a03","result":moved},current)
        var effects:=Actions.consume_ai(receipt,current,old,true)
        var entries:Array=effects.get("actions",[])
        check(entries.size()==(1 if mask==3 else 0),"public movement mask %d"%mask)
        check(receipt.is_empty(),"fog receipt retired")
        old.free()
        if mask!=3 or entries.size()!=1:
            continue
        var fresh:=fixture(current,cells)
        var d:=fresh.get_node(Actions.DRIVER) as Actions
        var actor:=Actions.public_actor(fresh,"enemy_a03")
        check(actor!=null,"public destination has model")
        if actor!=null:
            var rest:Vector3=actor.position
            check(d.play(entries[0]),"both endpoints public: playback accepted")
            d.advance(0.2)
            check(actor.position.x<rest.x,"public movement interpolates")
            d.advance(1.0)
            check(actor.position.is_equal_approx(rest),"public movement restores")
            # Reusing the same event after the origin falls into fog must
            # not reveal its stored coordinates.
            cells[origin]["visible"]=false
            check(not d.play(entries[0]),"origin hidden at refresh: playback refused")
            cells[origin]["visible"]=true
            check(d.play(entries[0]),"public motion starts before visibility changes")
            d.advance(0.2)
            check(actor.position.x<rest.x,"visible interior phase")
            cells[origin]["visible"]=false
            d.advance(0.1)
            check(count(d,"move")==0 and actor.position.is_equal_approx(rest) and not actor.has_meta(Actions.FLAG) and actor.visible,"origin hidden during playback: path retired and actor restored")
            cells[origin]["visible"]=true
            check(d.play(entries[0]),"public move before destination loss")
            d.advance(0.2)
            cells[target]["visible"]=false
            d.advance(0.1)
            check(count(d,"move")==0 and not actor.visible and not actor.has_meta(Actions.FLAG) and Actions.public_actor(fresh,"enemy_a03")==null,"hidden destination retires and hides enemy")
            cells[target]["visible"]=true
            check(Actions.public_actor(fresh,"enemy_a03")==null and not d.play(entries[0]),"hidden actor cannot replay until projection rebuild")
        fresh.free()
        fresh=fixture(current,cells)
        check(Actions.public_actor(fresh,"enemy_a03")!=null,"public projection rebuild restores enemy representation")
        fresh.free()
    check(current==original,"public presentation does not alter state")

# Use the real camp resolver, including surviving and destroyed structures.
# Synthetic visibility masks affect presentation only, never engine authority.
func _camp_consumption_regression()->void:
    var origin:=Vector2i(2,2)
    var target:=Vector2i(3,2)
    for side in [0,1]:
        for hp in [1,100]:
            var state:Dictionary=Session.start([
                Roles.make_unit("camp_a03",side,origin,"loitering"),
                Roles.make_unit("spare",side,Vector2i(1,5),"line"),
                Roles.make_unit("other",1-side,Vector2i(7,6),"line")
            ],plain(),side,false,false,false,true)
            state["camps"]=[{"kind":"defensivo","pos":target,"owner":1-side,"hp":hp,"max_hp":hp,"vision":0},
                {"kind":"medico","pos":Vector2i(6,5),"owner":1-side,"hp":5,"max_hp":5,"vision":0}]
            var original:Dictionary=state.duplicate(true)
            var result:Dictionary=Session.attack_camp(state,"camp_a03",target)
            check(result.get("valid",false),"real camp exchange")
            if not result.get("valid",false):
                continue
            check(result.get("consumed_unit_id")=="camp_a03" and result.get("counter_damage")==0 and result.get("destroyed")==(hp==1),"actual camp consumption and result")
            if side==1:
                result["action"]="attack_camp"
            var after:Dictionary=result["state"]
            var order:Dictionary={"kind":"attack_camp","unit_id":"camp_a03","cell":target}
            var event:Dictionary={"kind":"attack_camp","unit_id":"camp_a03","result":result}
            for mask in range(4):
                var cells:Dictionary={}
                for x in range(Rules.WIDTH):
                    for y in range(Rules.HEIGHT):
                        cells[Vector2i(x,y)]={"kind":"plain","seen":true,"visible":true}
                cells[origin]["visible"]=(mask&1)!=0
                cells[target]["visible"]=(mask&2)!=0
                var old:=fixture(state,cells)
                var captured:=Actions.capture(old,state,order,0,side==1)
                check(captured.is_empty()==(mask!=3),"camp source and target visibility mask")
                if mask!=3 or captured.is_empty():
                    old.free()
                    continue
                var forged:Dictionary=result.duplicate(false)
                forged["remaining_hp"]=int(result["remaining_hp"])+1
                check(Actions.seal(captured,{"kind":"attack_camp","unit_id":"camp_a03","result":forged},after).is_empty(),"wrong camp HP rejected")
                forged=result.duplicate(false)
                forged["consumed_unit_id"]=""
                check(Actions.seal(captured,{"kind":"attack_camp","unit_id":"camp_a03","result":forged},after).is_empty(),"missing camp consumption rejected")
                var receipt:=Actions.seal(captured,event,after)
                check(not receipt.is_empty(),"actual camp receipt")
                if receipt.is_empty():
                    old.free()
                    continue
                check(Actions.consume(receipt.duplicate(false),after.duplicate(true),old).is_empty(),"stale camp snapshot rejected")
                var original_actor:=Actions.public_actor(old,"camp_a03")
                var effects:=Actions.consume(receipt,after,old)
                check(receipt.is_empty() and effects.get("actions",[]).is_empty() and effects.get("wrecks",[]).size()==1,"one camp retirement")
                check(Actions.consume(receipt,after,old).is_empty(),"camp receipt single use")
                if effects.get("wrecks",[]).size()==1:
                    var entry:Dictionary=effects["wrecks"][0]
                    check(entry.get("actor")==original_actor and not entry.has("target") and not old.has_node("Unidad3D_camp_a03"),"original actor only, no camp coordinates in visual effect")
                    var fresh:=fixture(after,cells)
                    var d:=fresh.get_node(Actions.DRIVER) as Actions
                    if d.play_wreck(entry):
                        d.advance(0.9)
                        check(not (original_actor.get_node("Airframe") as Node3D).visible,"camp retirement visible")
                        d.advance(2.0)
                        check(count(d,"destroy")==0,"camp retirement expires")
                    else:
                        check(false,"camp retirement accepted")
                        if is_instance_valid(original_actor) and original_actor.get_parent()==null:
                            original_actor.free()
                    fresh.free()
                old.free()
            check(state==original,"camp presentation never changes prior state")

func _run()->void:
    var cells:Dictionary={}
    for x in range(Rules.WIDTH):
        for y in range(Rules.HEIGHT):
            cells[Vector2i(x,y)]={"kind":"plain","seen":true,"visible":true}
    cells[Vector2i(Rules.WIDTH-1,Rules.HEIGHT-1)]={"kind":"plain","seen":true,"visible":false}
    var before:=Session.start([Roles.make_unit("a",0,Vector2i(2,2),"loitering"),Roles.make_unit("target",1,Vector2i(4,2),"tank"),Roles.make_unit("hidden",1,Vector2i(Rules.WIDTH-1,Rules.HEIGHT-1),"loitering")],plain(),0)
    var old:=fixture(before,cells)
    check(Actions.public_actor(old,"hidden")==null,"hidden not captured")
    check(Actions.public_actor(old,"a/../Unidad3D_a")==null and Actions.public_actor(old,"a:position")==null,"unsafe identifiers denied")
    old.set_meta("public_cells",[])
    check(not Actions.public_cell(old,Vector2i(2,2)) and Actions.public_actor(old,"a")==null,"malformed projection denied")
    old.set_meta("public_cells",cells)
    check(Actions.public_actor(old,"a")!=null,"valid public projection restored")
    var order:Dictionary={"kind":"move","unit_id":"a","cell":Vector2i(3,2)}
    var result:Dictionary=Session.move(before,"a",Vector2i(3,2))
    check(result.get("valid",false),"real rule movement")
    var after:Dictionary=result["state"]
    var captured:=Actions.capture(old,before,order,0)
    var event:Dictionary={"kind":"move","unit_id":"a","result":result}
    var receipt:=Actions.seal(captured,event,after)
    check(not receipt.is_empty(),"real rule receipt")
    check(Actions.consume(receipt.duplicate(false),after.duplicate(true),old).is_empty(),"stale state denied")
    var effects:=Actions.consume(receipt,after,old)
    check(receipt.is_empty() and effects.get("actions",[]).size()==1,"single use movement")
    check(Actions.consume(receipt,after,old).is_empty(),"replay denied")
    old.free()
    var fresh:=fixture(after,cells)
    var d:=fresh.get_node(Actions.DRIVER) as Actions
    var actor:=Actions.public_actor(fresh,"a")
    var rest:Vector3=actor.position
    var snapshot:Dictionary=after.duplicate(true)
    if effects.get("actions",[]).size()==1:
        check(d.play(effects["actions"][0]),"confirmed movement plays")
        check(not d.play(effects["actions"][0]),"duplicate action denied")
        var false_action:Dictionary=effects["actions"][0].duplicate()
        false_action["kind"]="attack"
        check(not d.play(false_action),"no generic attack animation for one-use actor")
        d.advance(0.0)
        check(is_equal_approx(actor.position.x,rest.x-Terrain.CELL),"canonical visible origin")
        d.advance(0.35)
        check(actor.position.x<rest.x,"actual interpolation")
        d.advance(1.0)
        check(actor.position.is_equal_approx(rest) and not actor.has_meta(Actions.FLAG),"restored location")
    check(after==snapshot,"visual-only playback")
    var attack:Dictionary={"kind":"attack","unit_id":"a","target_id":"target"}
    var combat:Dictionary=Session.attack(after,"a","target")
    check(combat.get("valid",false),"real attack")
    captured=Actions.capture(fresh,after,attack,0)
    var attack_event:Dictionary={"kind":"attack","unit_id":"a","result":combat}
    receipt=Actions.seal(captured,attack_event,combat["state"])
    check(not receipt.is_empty(),"real attack sealed")
    var wrong_consumption:Dictionary=combat.duplicate(false)
    wrong_consumption["consumed_unit_id"]=""
    check(Actions.seal(captured,{"kind":"attack","unit_id":"a","result":wrong_consumption},combat["state"]).is_empty(),"missing consumption marker denied")
    var forged:Dictionary=combat.duplicate(false)
    forged["defender_id"]="hidden"
    check(Actions.seal(captured,{"kind":"attack","unit_id":"a","result":forged},combat["state"]).is_empty(),"incorrect target denied")
    effects=Actions.consume(receipt,combat["state"],fresh)
    check(combat.get("consumed_unit_id")=="a" and combat.get("counter_damage")==0,"existing one-use rule")
    check(effects.get("actions",[]).is_empty() and effects.get("wrecks",[]).size()==1 and not fresh.has_node("Unidad3D_a"),"confirmed consumption detaches only original public actor")
    check(receipt.is_empty() and Actions.consume(receipt,combat["state"],fresh).is_empty(),"consumption receipt cannot replay")
    for entry in effects.get("wrecks",[]):
        var retired:Node3D=entry["actor"]
        retired.free()
    fresh.free()
    var ai_drone:Dictionary=Roles.make_unit("drone",0,Vector2i(3,2),"loitering")
    ai_drone["hp"]=1
    var aa:Dictionary=Roles.make_unit("aa",1,Vector2i(2,2),"mobile_aa")
    var defeat_before:=Session.start([ai_drone,aa,Roles.make_unit("spare",0,Vector2i(1,5),"line")],plain(),1)
    old=fixture(defeat_before,cells)
    var killed:Dictionary=Session.attack(defeat_before,"aa","drone")
    check(killed.get("valid",false),"real lethal exchange")
    var ai_result:Dictionary=killed.duplicate(false)
    ai_result["action"]="attack"
    captured=Actions.capture(old,defeat_before,{"kind":"attack","unit_id":"aa","target_id":"drone"},0,true)
    receipt=Actions.seal_ai(captured,{"kind":"attack","unit_id":"aa","result":ai_result},killed["state"])
    check(not receipt.is_empty(),"public AI confirmed")
    check(Actions.consume_ai(receipt.duplicate(false),killed["state"],old,false).is_empty(),"disabled presentation denied")
    effects=Actions.consume_ai(receipt,killed["state"],old,true)
    check(effects.get("wrecks",[]).size()==1 and not old.has_node("Unidad3D_drone"),"defeated model detached")
    old.free()
    fresh=fixture(killed["state"],cells)
    d=fresh.get_node(Actions.DRIVER) as Actions
    if effects.get("wrecks",[]).size()==1:
        var wreck:Node3D=effects["wrecks"][0]["actor"]
        check(d.play_wreck(effects["wrecks"][0]),"public wreck adopted")
        check(wreck.has_meta(Actions.WRECK) and not wreck.has_meta("cell"),"not selectable")
        check((wreck.get_node("Airframe") as Node3D).visible,"initial visual transition")
        d.advance(0.9)
        check(not (wreck.get_node("Airframe") as Node3D).visible and (wreck.get_node("Effects/Flash") as MeshInstance3D).visible,"native retirement and flash")
        var position:Vector3=wreck.position
        var body_pose:Transform3D=wreck.get_node("Airframe").transform
        var wreck_id:int=wreck.get_instance_id()
        var carried:=d.take_wrecks(killed["state"],killed["state"])
        check(carried.size()==1 and wreck.get_parent()==null,"same match carry")
        fresh.free()
        fresh=fixture(killed["state"],cells)
        d=fresh.get_node(Actions.DRIVER) as Actions
        if carried.size()==1:
            check(d.resume_wreck(carried[0]),"rebuild resumes real wreck")
            check(wreck.get_instance_id()==wreck_id and wreck.position==position and wreck.get_node("Airframe").transform==body_pose,"exact retained phase")
            check(not d.resume_wreck(carried[0]),"duplicate adoption denied")
            d.advance(2.0)
            check(not fresh.has_node("EfectoRetiroA03_drone"),"wreck expires")
        elif is_instance_valid(wreck) and wreck.get_parent()==null:
            wreck.free()
    fresh.free()
    # Real player TouchBoard and shared map, not a synthetic order emitter.
    var board:Control=Board.new()
    root.add_child(board)
    board.set_process(false)
    board.ai_enabled=false
    board.autosave_enabled=false
    board.require_order_confirmation=true
    var view:Control=View.new()
    root.add_child(view)
    var baseline:=Session.start([Roles.make_unit("a",0,Vector2i(2,2),"loitering"),Roles.make_unit("target",1,Vector2i(4,2),"tank"),Roles.make_unit("remote",1,Vector2i(Rules.WIDTH-1,Rules.HEIGHT-1),"line")],plain(),0,true)
    board.state=baseline.duplicate(true)
    board.selected_id=""
    await process_frame
    if not view.open_from_board(board):
        check(false,"real live map")
        view.free()
        board.free()
        quit(1)
        return
    var live:Node=driver(view)
    if live==null:
        view.free()
        board.free()
        quit(1)
        return
    check(not scene_of(view).has_node("Unidad3D_remote"),"live fog")
    check(view.tap_battle_cell(Vector2i(2,2)) and view.tap_battle_cell(Vector2i(3,2)),"live preview")
    check(count(live,"move")==0 and board.state==baseline,"preview no animation")
    view.call("_cancel_3d_order")
    check(count(live,"move")==0 and board.state==baseline,"cancel no animation")
    var expected:Dictionary=Session.move(baseline,"a",Vector2i(3,2))
    check(view.tap_battle_cell(Vector2i(2,2)) and view.tap_battle_cell(Vector2i(3,2)) and view.tap_battle_cell(Vector2i(3,2)),"live move confirmation")
    live=driver(view)
    check(board.state==expected["state"] and count(live,"move")==1,"one real confirmed move")
    if live!=null:
        live.advance(0.3)
        live.advance(1.0)
    expected=Session.attack(board.state,"a","target")
    check(expected.get("valid",false),"independent attack reference")
    check(view.tap_battle_cell(Vector2i(4,2)) and view.tap_battle_cell(Vector2i(4,2)),"live attack confirmation")
    live=driver(view)
    check(board.state==expected["state"] and count(live,"destroy")==1 and count(live,"attack")==0,"one real confirmed consumption")
    if live!=null:
        live.advance(0.9)
        var retired:=scene_of(view).get_node_or_null("EfectoRetiroA03_a") as Node3D
        check(Actions.public_actor(scene_of(view),"a")==null and retired!=null and (retired.get_node("Effects/Flash") as MeshInstance3D).visible,"actual native retirement flash, no selectable actor")
        live.advance(2.0)
        check(count(live,"destroy")==0,"consumed visual removed")
    view.close_view()
    check(not board.is_connected("tactical_action_committed",view._record_a03_ai_action),"signal disconnected")
    view.free()
    board.free()
    _fog_regression()
    _camp_consumption_regression()
    await _ai_turn_regression()
    if failures==0:
        print("PASS A03 CONFIRMED PUBLIC ACTIONS AND LIVE MAP")
    quit(0 if failures==0 else 1)
