extends RefCounted
class_name TarvokaM03BattleReceiptsV1

# Presentation bridge for exact, already committed actions. The host owns
# detailed-AI policy, order confirmation, scene refresh, and selection.
const Motion=preload("res://scripts/ui/M03BattleMotionV1.gd")
const CombatActions=preload("res://scripts/core/BattleActions.gd")
const DRIVER:="M03_AccionesBatalla"

static func ensure(scene:Node3D,span:float,allow_wreck:bool=false)->Motion:
    if not is_instance_valid(scene) or not scene.is_inside_tree() or not bool(scene.get_meta("visual_only",false)) or scene.get_meta("viewer",-1) not in [0,1] or not is_finite(span) or span<=0.0:
        return null
    var existing:=scene.get_node_or_null(DRIVER) as Motion
    if existing!=null:
        return existing if is_equal_approx(existing.cell_span,span) else null
    if not allow_wreck:
        var found:bool=false
        for child in scene.get_children():
            if child is Node3D and child.has_meta("m03_art_revision") and child.get_meta("tarvoka_m03_game_role","")=="corvette":
                found=true
                break
        if not found:
            return null
    var driver:=Motion.new()
    driver.name=DRIVER
    driver.cell_span=span
    scene.add_child(driver)
    return driver

static func _unique(state:Dictionary,id:String)->Dictionary:
    if id.is_empty() or not state.get("units") is Array:
        return {}
    var found:Dictionary={}
    for unit in state["units"]:
        if not unit is Dictionary or unit.get("id")!=id:
            continue
        if not found.is_empty():
            return {}
        found=unit
    return found

static func _matches(unit:Dictionary,record:Dictionary,hp:int,cell:Vector2i)->bool:
    return not unit.is_empty() and unit.get("role")=="corvette" and unit.get("faction")==record["faction"] and unit.get("pos")==cell and unit.get("hp") is int and unit["hp"]==hp

# Private, short-lived scalar snapshot for checking the exact exchange.
# Never forwarded to the playback receipt or rendered into a scene.
static func _exchange_actor(unit:Dictionary)->Dictionary:
    if not unit.get("role") is String or not unit.get("pos") is Vector2i or not unit.get("hp") is int or unit["hp"]<=0:
        return {}
    return {"role":unit["role"],"pos":unit["pos"],"hp":unit["hp"],"faction":unit["faction"]}

static func _exchange_matches(unit:Dictionary,before:Dictionary,damage:int,consumed:bool=false)->bool:
    if before.is_empty() or unit.is_empty() or damage<0 or damage>int(before["hp"]):
        return false
    if consumed and damage!=0:
        return false
    var expected_hp:int=0 if consumed else int(before["hp"])-damage
    return unit.get("role")==before["role"] and unit.get("pos")==before["pos"] and unit.get("faction")==before["faction"] and unit.get("hp") is int and unit["hp"]==expected_hp

static func capture(scene:Node3D,prior:Dictionary,order:Dictionary,viewer:int,span:float,observed_enemy:bool=false)->Dictionary:
    if not is_instance_valid(scene) or scene.get_meta("viewer",-1)!=viewer or viewer not in [0,1] or not prior.get("terrain") is Array:
        return {}
    var kind:Variant=order.get("kind")
    var actor:Variant=order.get("unit_id")
    var target:Variant=order.get("target_id","")
    if kind not in ["move","attack"] or not actor is String or actor.is_empty() or not target is String or (kind=="attack" and (target.is_empty() or target==actor)):
        return {}
    var side:int=1-viewer if observed_enemy else viewer
    var source:Dictionary=_unique(prior,actor)
    if source.is_empty() or source.get("faction")!=side or not source.get("hp") is int or source["hp"]<=0:
        return {}
    var exchange:Dictionary={}
    if kind=="attack":
        var defender:Dictionary=_unique(prior,target)
        if defender.is_empty() or defender.get("faction")!=1-side or not defender.get("hp") is int or defender["hp"]<=0:
            return {}
        var attacking:Dictionary=_exchange_actor(source)
        var defending:Dictionary=_exchange_actor(defender)
        if attacking.is_empty() or defending.is_empty():
            return {}
        exchange={"attacking":attacking,"defending":defending}
    var driver:Motion=ensure(scene,span)
    if driver==null:
        return {}
    var participants:Dictionary={}
    for id in ([actor] if kind=="move" else [actor,target]):
        var model:Node3D=driver._model(id)
        if model==null:
            continue
        var unit:Dictionary=_unique(prior,id)
        var cell:Variant=model.get_meta("cell")
        if not cell is Vector2i or unit.get("role")!="corvette" or unit.get("pos")!=cell or unit.get("faction")!=model.get_meta("faction") or not unit.get("hp") is int or unit["hp"]<=0:
            continue
        var item:Dictionary={"cell":cell,"faction":unit["faction"],"hp":unit["hp"]}
        if kind=="move":
            var destination:Variant=order.get("cell")
            if not destination is Vector2i or destination==cell or not driver._visible_water(destination):
                continue
            if observed_enemy and absi(destination.x-cell.x)+absi(destination.y-cell.y)!=1:
                continue
            item["target"]=destination
            item["world"]=Vector3(float(cell.x)*span,model.position.y,float(cell.y)*span)
        participants[id]=item
    if participants.is_empty():
        return {}
    return {"kind":kind,"actor":actor,"target":target,"viewer":viewer,"side":side,"observed":observed_enemy,"terrain":prior["terrain"],"participants":participants,"exchange":exchange}

# Called from the authoritative commit event, never on a preview/quote.
# The capture is consumed even if it is rejected.
static func seal(captured:Dictionary,event:Dictionary,current:Dictionary)->Dictionary:
    var capture_copy:Dictionary=captured.duplicate(false)
    captured.clear()
    var result:Variant=event.get("result")
    if capture_copy.is_empty() or not result is Dictionary or result.get("valid")!=true or not result.get("state") is Dictionary or not is_same(result["state"],current) or event.get("kind")!=capture_copy["kind"] or event.get("unit_id")!=capture_copy["actor"] or current.get("terrain")!=capture_copy["terrain"] or current.get("faction")!=capture_copy["side"]:
        return {}
    # Player TouchBoard emits kind/id in the event; BasicAI additionally
    # carries the action and destination in its result. Require those
    # extra facts for observed enemy replay, not for player orders.
    if capture_copy["observed"] and result.get("action")!=capture_copy["kind"]:
        return {}
    var actor:String=capture_copy["actor"]
    var target:String=capture_copy["target"]
    var kind:String=capture_copy["kind"]
    var expected:Dictionary={}
    var participants:Dictionary=capture_copy["participants"]
    if kind=="move":
        var record:Dictionary=participants.get(actor,{})
        if record.is_empty() or (capture_copy["observed"] and (result.get("unit_id")!=actor or result.get("destination")!=record["target"])) or not _matches(_unique(current,actor),record,record["hp"],record["target"]):
            return {}
        expected[actor]={"cell":record["target"],"hp":record["hp"],"faction":record["faction"],"world":record["world"],"origin":record["cell"],"move":true}
    else:
        if result.get("attacker_id")!=actor or result.get("defender_id")!=target:
            return {}
        var attack_damage:Variant=result.get("damage")
        var counter_damage:Variant=result.get("counter_damage")
        if not attack_damage is int or attack_damage<0 or not counter_damage is int or counter_damage<0:
            return {}
        var attacking:Dictionary=_unique(current,actor)
        var defending:Dictionary=_unique(current,target)
        if attacking.get("faction")!=capture_copy["side"] or defending.get("faction")!=1-capture_copy["side"]:
            return {}
        # Validate BOTH participants, even when only one has a public M03
        # model. Expendable platforms have zero HP after a legal attack,
        # but their disappearance is not counterattack damage.
        var exchange:Dictionary=capture_copy.get("exchange",{})
        var before_attacker:Dictionary=exchange.get("attacking",{})
        var before_defender:Dictionary=exchange.get("defending",{})
        if before_attacker.is_empty() or before_defender.is_empty():
            return {}
        var consumed:bool=before_attacker["role"] in CombatActions.ONE_WAY_ROLES
        if result.get("consumed_unit_id","")!=(actor if consumed else ""):
            return {}
        if not _exchange_matches(attacking,before_attacker,counter_damage,consumed) or not _exchange_matches(defending,before_defender,attack_damage):
            return {}
        for id in participants:
            var prior:Dictionary=participants[id]
            var unit:Dictionary=_unique(current,id)
            var hp:Variant=unit.get("hp")
            if not hp is int or hp<0 or not _matches(unit,prior,hp,prior["cell"]):
                return {}
            var loss:int=prior["hp"]-hp
            var dealt:int=attack_damage if id==target else counter_damage
            # Combat.resolve and preview_exchange both cap damage at the
            # recipient's starting HP. A larger or smaller claim is not
            # the committed exchange, even when the target is defeated.
            if loss<0 or loss!=dealt:
                return {}
            var fires:bool=(attack_damage>0 if id==actor else counter_damage>0) and hp>0
            if loss>0 or fires:
                expected[id]={"cell":prior["cell"],"hp":hp,"faction":prior["faction"],"loss":loss,"fires":fires}
    if expected.is_empty():
        return {}
    # Only the exact committed identity plus already-public scalar facts;
    # no duplicate of the private state or hidden participants.
    return {"after":current,"viewer":capture_copy["viewer"],"observed":capture_copy["observed"],"expected":expected}

static func _still_matches(expected:Dictionary,current:Dictionary)->bool:
    for id in expected:
        var item:Dictionary=expected[id]
        if not _matches(_unique(current,id),item,item["hp"],item["cell"]):
            return false
    return not expected.is_empty()

static func collect(receipt:Dictionary,scene:Node3D,current:Dictionary,span:float,enabled:bool=true)->Dictionary:
    var saved:Dictionary=receipt.duplicate(false)
    receipt.clear()
    if not enabled or saved.is_empty() or not is_instance_valid(scene) or scene.get_meta("viewer",-1)!=saved["viewer"] or not is_same(saved.get("after"),current):
        return {}
    var expected:Dictionary=saved["expected"]
    if not _still_matches(expected,current):
        return {}
    var driver:Motion=ensure(scene,span)
    if driver==null:
        return {}
    var wrecks:Array[Dictionary]=[]
    for id in expected:
        var item:Dictionary=expected[id]
        if item.get("hp")==0:
            var wreck:Dictionary=driver.take_defeated(id,current)
            if not wreck.is_empty():
                wrecks.append(wreck)
    return {"after":current,"viewer":saved["viewer"],"observed":saved["observed"],"expected":expected,"wrecks":wrecks}

static func adopt(scene:Node3D,entries:Array,span:float,on_native_action:Callable=Callable())->int:
    if entries.is_empty():
        return 0
    var adopted:int=0
    var driver:Motion=ensure(scene,span,true)
    for entry in entries:
        var wreck:Variant=entry.get("model")
        if is_instance_valid(wreck) and wreck is Node3D and wreck.get_parent()==null:
            if driver==null or not driver.adopt_wreck(entry):
                wreck.free()
            else:
                adopted+=1
                if on_native_action.is_valid() and float(entry.get("elapsed",0.0))==0.0:
                    on_native_action.call(driver,str(entry.get("id","")),"wreck",wreck)
    entries.clear()
    return adopted

static func play(effects:Dictionary,scene:Node3D,current:Dictionary,span:float,on_native_action:Callable=Callable())->bool:
    var saved:Dictionary=effects.duplicate(false)
    effects.clear()
    if saved.is_empty():
        return false
    var entries:Array=saved.get("wrecks",[])
    if not is_instance_valid(scene) or scene.get_meta("viewer",-1)!=saved["viewer"] or not is_same(saved.get("after"),current) or not _still_matches(saved["expected"],current):
        adopt(null,entries,span)
        return false
    var played:bool=adopt(scene,entries,span,on_native_action)>0
    var driver:Motion=ensure(scene,span)
    if driver==null:
        return played
    for id in saved["expected"]:
        var item:Dictionary=saved["expected"][id]
        if item.get("move",false):
            var accepted: bool=driver.play_move(id,item["origin"],item["world"],saved["observed"])
            if accepted and on_native_action.is_valid():
                on_native_action.call(driver,id,"move")
            played=accepted or played
        elif item["hp"]>0:
            if item.get("fires",false):
                var accepted: bool=driver.play_attack(id)
                if accepted and on_native_action.is_valid():
                    on_native_action.call(driver,id,"attack")
                played=accepted or played
            if item.get("loss",0)>0:
                var accepted: bool=driver.play_hit(id,"explosive" if item["loss"]>=4 else "bullet")
                if accepted and on_native_action.is_valid():
                    on_native_action.call(driver,id,"hit")
                played=accepted or played
    return played

static func carry(scene:Node3D,prior:Dictionary,current:Dictionary)->Array[Dictionary]:
    var kept:Array[Dictionary]=[]
    if not is_instance_valid(scene):
        return kept
    var driver:=scene.get_node_or_null(DRIVER) as Motion
    if driver==null:
        return kept
    for entry in driver.take_wrecks_for_refresh():
        var id:String=entry["id"]
        var a:Dictionary=_unique(prior,id)
        var b:Dictionary=_unique(current,id)
        if prior.get("terrain")==current.get("terrain") and a.get("role")=="corvette" and a.get("hp") is int and a["hp"]==0 and a.get("pos")==entry["cell"] and a.get("faction") in [0,1] and a.get("faction")==entry.get("defeated_faction") and _matches(b,{"faction":a["faction"]},0,entry["cell"]):
            kept.append(entry)
        else:
            var wreck:Variant=entry.get("model")
            if is_instance_valid(wreck) and wreck is Node3D and wreck.get_parent()==null:
                wreck.free()
    return kept
