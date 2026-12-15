extends SceneTree
const Art=preload("res://scripts/ui/A04CombatDroneV1.gd")
const Actions=preload("res://scripts/ui/A04BattleActionsV1.gd")
const Terrain=preload("res://scripts/ui/BattleTerrain3D.gd")
const Session=preload("res://scripts/core/BattleSession.gd")
const Rules=preload("res://scripts/core/Rules.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Board=preload("res://scripts/ui/TouchBoard.gd")
const BasicAI=preload("res://scripts/core/BasicAI.gd")
const View=preload("res://scripts/ui/Battle3DMapView.gd")
const Mixer=preload("res://scripts/audio/SfxMixerV1.gd")
var failures:int=0
func _initialize()->void:
    call_deferred("_run")
func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        push_error("A04 COMMITTED: "+label)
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
# Assert synchronous node and reservation retirement before mixer drain.
func _dispose_live_fixture(view:Control,board:Control)->void:
    var player:Node=board.get("_sfx") as Node
    check(is_instance_valid(player),"live board owns its audio player")
    var retiring:WeakRef=weakref(player) if is_instance_valid(player) else null
    view.free()
    board.free()
    check(retiring!=null and retiring.get_ref()==null,"live board frees audio owner")
    check(Mixer.managed_voice_count()==0,"live fixture releases all gain reservations synchronously")

# Real detailed and fast AI schedulers; never inject a receipt.
func _ai_turn_regression()->void:
    var drone:Dictionary=Roles.make_unit("ai_victim",0,Vector2i(3,2),"ucav")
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
                    check(not (view.get("_a04_ai_receipt") as Dictionary).is_empty(),"live signal captured real AI receipt")
                view.sync_live_battle(ticks)
                if view.visible:
                    var live:Node=driver(view,ticks==1)
                    if live!=null and count(live,"wreck")>0:
                        var wreck:Node3D=scene_of(view).get_node_or_null("EfectoCaidaA04_ai_victim") as Node3D
                        check(wreck!=null and not wreck.has_meta("cell") and not scene_of(view).has_node("Unidad3D_ai_victim"),"real AI nonselectable native wreck")
                        if wreck!=null:
                            saw_wreck=true
                            var start:Vector3=wreck.position
                            live.advance(2.0)
                            check(count(live,"wreck")==1 and wreck.position.y<start.y,"slow frame still presents interior fall")
                            live.advance(2.0)
                            check(count(live,"wreck")==0,"real AI wreck expires after presented phase")
                check((view.get("_a04_ai_receipt") as Dictionary).is_empty(),"receipt consumed once by live sync")
            check(ticks<32 and not bool(board.get("_ai_running")),"bounded detailed turn completes")
            check(saw_wreck,"observable AI destruction rendered")
            detailed_final=board.state.duplicate(true)
        else:
            board.call("_play_ai_turn")
            check(board.state==detailed_final,"presentation cannot change authoritative turn outcome")
            check((view.get("_a04_ai_receipt") as Dictionary).is_empty(),"fast AI allocates no receipt")
            view.sync_live_battle(1)
            if view.visible:
                var live:Node=driver(view,false)
                check(count(live,"wreck")==0 and count(live,"attack")==0 and count(live,"impact")==0,"fast AI creates no A04 playback")
        view.close_view()
        _dispose_live_fixture(view,board)

# Use a real authoritative movement with controlled public projection.
# Only an adjacent enemy move with BOTH endpoints public may animate.
func _fog_regression()->void:
    var origin:=Vector2i(3,2)
    var target:=Vector2i(4,2)
    var baseline:Dictionary=Session.start([Roles.make_unit("enemy_a04",1,origin,"ucav"),Roles.make_unit("observer",0,Vector2i(1,2),"line")],plain(),1)
    var moved:Dictionary=Session.move(baseline,"enemy_a04",target)
    check(moved.get("valid",false),"fog fixture actual authoritative move")
    if not moved.get("valid",false):
        return
    moved["action"]="move"
    moved["unit_id"]="enemy_a04"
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
        var captured:=Actions.capture(old,baseline,{"kind":"move","unit_id":"enemy_a04","cell":target},0,true)
        var receipt:=Actions.seal_ai(captured,{"kind":"move","unit_id":"enemy_a04","result":moved},current)
        var effects:=Actions.consume_ai(receipt,current,old,true)
        var entries:Array=effects.get("actions",[])
        check(entries.size()==(1 if mask==3 else 0),"public movement mask %d"%mask)
        check(receipt.is_empty(),"fog receipt retired")
        old.free()
        if mask!=3 or entries.size()!=1:
            continue
        var fresh:=fixture(current,cells)
        var d:=fresh.get_node(Actions.DRIVER) as Actions
        var actor:=Actions.public_actor(fresh,"enemy_a04")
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
            check(count(d,"move")==0 and not actor.visible and not actor.has_meta(Actions.FLAG) and Actions.public_actor(fresh,"enemy_a04")==null,"hidden destination retires and hides enemy")
            cells[target]["visible"]=true
            check(Actions.public_actor(fresh,"enemy_a04")==null and not d.play(entries[0]),"hidden actor cannot replay until projection rebuild")
        fresh.free()
        fresh=fixture(current,cells)
        check(Actions.public_actor(fresh,"enemy_a04")!=null,"public projection rebuild restores enemy representation")
        fresh.free()
    check(current==original,"public presentation does not alter state")

# Actual bidirectional exchange: the two effects share one native actor.
# A04 fires then receives its counter-hit, or takes a hit then retaliates.
func _counter_regression()->void:
    for drone_attacks in [true,false]:
        for observed in [false,true]:
            var side:int=1 if observed else 0
            var drone_side:int=side if drone_attacks else 1-side
            var drone:Dictionary=Roles.make_unit("counter_a04",drone_side,Vector2i(3,2),"ucav")
            var aa:Dictionary=Roles.make_unit("counter_aa",1-drone_side,Vector2i(4,2),"mobile_aa")
            var baseline:Dictionary=Session.start([drone,aa],plain(),side)
            var attacker:String="counter_a04" if drone_attacks else "counter_aa"
            var defender:String="counter_aa" if drone_attacks else "counter_a04"
            var actual:Dictionary=Session.attack(baseline,attacker,defender)
            var label:String="attacker=%s observed=%s"%[drone_attacks,observed]
            check(actual.get("valid",false) and int(actual.get("damage",0))>0 and int(actual.get("counter_damage",0))>0,"real reciprocal exchange "+label)
            if not actual.get("valid",false) or int(actual.get("counter_damage",0))<=0:
                continue
            var current:Dictionary=actual["state"]
            var original:Dictionary=current.duplicate(true)
            var cells:Dictionary={}
            for x in range(Rules.WIDTH):
                for y in range(Rules.HEIGHT):
                    cells[Vector2i(x,y)]={"kind":"plain","seen":true,"visible":true}
            var old:=fixture(baseline,cells)
            var order:Dictionary={"kind":"attack","unit_id":attacker,"target_id":defender}
            actual["action"]="attack"
            var event:Dictionary={"kind":"attack","unit_id":attacker,"result":actual}
            var captured:=Actions.capture(old,baseline,order,0,observed)
            var receipt:=Actions.seal(captured,event,current)
            check(not receipt.is_empty(),"reciprocal receipt "+label)
            # Exact final HP, not an invented or omitted reaction.
            var forged:Dictionary=actual.duplicate(false)
            forged["counter_damage"]=0
            check(Actions.seal(captured,{"kind":"attack","unit_id":attacker,"result":forged},current).is_empty(),"forged zero counter rejected "+label)
            var effects:=Actions.consume(receipt,current,old)
            check(receipt.is_empty(),"exchange consumed once "+label)
            var entries:Array=effects.get("actions",[])
            var expected:Array=["attack","impact"] if drone_attacks else ["impact","attack"]
            check(entries.size()==2 and effects.get("wrecks",[]).is_empty(),"two living A04 actions "+label)
            old.free()
            if entries.size()!=2:
                continue
            check(entries[0]["kind"]==expected[0] and entries[1]["kind"]==expected[1],"confirmed order "+label)
            check(bool(entries[1].get("counter",false))==not drone_attacks,"counter metadata "+label)
            var fresh:=fixture(current,cells)
            var d:=fresh.get_node(Actions.DRIVER) as Actions
            var actor:=Actions.public_actor(fresh,"counter_a04")
            check(actor!=null,"surviving native A04 "+label)
            if actor==null:
                fresh.free()
                continue
            var stage:int=actor.get_meta("a04_damage",0)
            var rest:Vector3=actor.position
            check(d.play(entries[0]) and d.play(entries[1]),"enqueue confirmed exchange "+label)
            check(not d.play(entries[0]) and not d.play(entries[1]),"duplicate effects denied "+label)
            d.advance(0.2)
            check(actor.get_meta(Actions.FLAG,"")==expected[0] and actor.get_node("Airframe/Effects/Flash").visible,"first real flash "+label)
            check(count(d,expected[1])==1,"second action remains queued "+label)
            d.advance(2.0)
            check(count(d,expected[0])==0 and count(d,expected[1])==1,"first action completes before second "+label)
            d.advance(0.2)
            check(actor.get_meta(Actions.FLAG,"")==expected[1] and actor.get_node("Airframe/Effects/Flash").visible,"second real flash "+label)
            d.advance(2.0)
            check((d.get("_effects") as Array).is_empty() and not actor.has_meta(Actions.FLAG) and actor.position.is_equal_approx(rest) and actor.get_meta("a04_damage")==stage,"exchange restores confirmed final damage "+label)
            check(current==original,"exchange presentation cannot alter rules "+label)
            fresh.free()

func _run()->void:
    var cells:Dictionary={}
    for x in range(Rules.WIDTH):
        for y in range(Rules.HEIGHT):
            cells[Vector2i(x,y)]={"kind":"plain","seen":true,"visible":true}
    cells[Vector2i(Rules.WIDTH-1,Rules.HEIGHT-1)]={"kind":"plain","seen":true,"visible":false}
    var before:=Session.start([Roles.make_unit("a",0,Vector2i(2,2),"ucav"),Roles.make_unit("target",1,Vector2i(4,2),"tank"),Roles.make_unit("hidden",1,Vector2i(Rules.WIDTH-1,Rules.HEIGHT-1),"ucav")],plain(),0)
    var old:=fixture(before,cells)
    check(Actions.public_actor(old,"hidden")==null,"hidden not captured")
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
    var forged:Dictionary=combat.duplicate(false)
    forged["defender_id"]="hidden"
    check(Actions.seal(captured,{"kind":"attack","unit_id":"a","result":forged},combat["state"]).is_empty(),"incorrect target denied")
    effects=Actions.consume(receipt,combat["state"],fresh)
    check(effects.get("actions",[]).size()==1 and effects["actions"][0]["kind"]=="attack","only actual public A04 shooter")
    fresh.free()
    var ai_drone:Dictionary=Roles.make_unit("drone",0,Vector2i(3,2),"ucav")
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
        var start:Vector3=wreck.position
        check(d.play_wreck(effects["wrecks"][0]),"public wreck adopted")
        check(wreck.has_meta(Actions.WRECK) and not wreck.has_meta("cell"),"not selectable")
        d.advance(0.5)
        check(wreck.position.y<start.y and wreck.get_node("Airframe/Effects/Flame").visible,"native fall and damage")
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
            check(not fresh.has_node("EfectoCaidaA04_drone"),"wreck expires")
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
    var baseline:=Session.start([Roles.make_unit("a",0,Vector2i(2,2),"ucav"),Roles.make_unit("target",1,Vector2i(4,2),"tank"),Roles.make_unit("remote",1,Vector2i(Rules.WIDTH-1,Rules.HEIGHT-1),"line")],plain(),0,true)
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
    check(board.state==expected["state"] and count(live,"attack")==1,"one real confirmed attack")
    if live!=null:
        live.advance(0.3)
        actor=Actions.public_actor(scene_of(view),"a")
        check(actor!=null and actor.get_node("Airframe/Effects/Flash").visible,"actual native flash")
        live.advance(2.0)
    view.close_view()
    check(not board.is_connected("tactical_action_committed",view._record_a04_ai_action),"signal disconnected")
    _dispose_live_fixture(view,board)
    _fog_regression()
    _counter_regression()
    await _ai_turn_regression()
    # Allow native playback retirement after real synchronous destruction.
    # The strict runner still rejects every engine shutdown leak.
    await process_frame
    await process_frame
    await create_timer(.35,true,false,true).timeout
    check(Mixer.managed_voice_count()==0,"no retained mixer reservation after native drain")
    if failures==0:
        print("PASS A04 CONFIRMED PUBLIC ACTIONS AND LIVE MAP")
    quit(0 if failures==0 else 1)
