extends RefCounted
class_name TarvokaM04BattleReceiptsV1

# Read-only bridge for committed orders. No pathfinding, damage calculation,
# unit creation or authoritative mutation. Only public M04 actors are played.
const Motion=preload("res://scripts/ui/M04BattleMotionV1.gd")
const SfxLease=preload("res://scripts/audio/SfxNativeLeaseV1.gd")
const Combat=preload("res://scripts/core/BattleActions.gd")
const DRIVER:="M04_AccionesBatalla"

static func ensure(scene:Node3D,span:float,allow_retired:bool=false)->Motion:
    if not is_instance_valid(scene) or not scene.is_inside_tree() or not bool(scene.get_meta("visual_only",false)) or scene.get_meta("viewer",-1) not in [0,1] or not is_finite(span) or span<=0.0:
        return null
    var old:=scene.get_node_or_null(DRIVER) as Motion
    if old!=null:
        return old if is_equal_approx(old.cell_span,span) else null
    if not allow_retired:
        var found:bool=false
        for child in scene.get_children():
            if child is Node3D and child.get_meta("tarvoka_m04_game_role","")=="frigate" and Motion.public_model(scene,str(child.name).trim_prefix("Unidad3D_"))==child:
                found=true
                break
        if not found:
            return null
    var driver:=Motion.new()
    driver.name=DRIVER
    driver.cell_span=span
    scene.add_child(driver)
    return driver

static func _unit(state:Dictionary,id:String)->Dictionary:
    if id.is_empty() or not state.get("units") is Array:
        return {}
    var result:Dictionary={}
    for item in state["units"]:
        if not item is Dictionary:
            return {}
        if item.get("id")!=id:
            continue
        if not result.is_empty():
            return {}
        result=item
    return result

static func _scalar(unit:Dictionary)->Dictionary:
    if not unit.get("role") is String or not unit.get("pos") is Vector2i or not unit.get("hp") is int or unit["hp"]<=0 or unit.get("faction") not in [0,1]:
        return {}
    return {"role":unit["role"],"pos":unit["pos"],"hp":unit["hp"],"faction":unit["faction"]}

static func _matches(unit:Dictionary,record:Dictionary,hp:int,cell:Vector2i)->bool:
    return not unit.is_empty() and unit.get("role")==record["role"] and unit.get("pos")==cell and unit.get("faction")==record["faction"] and unit.get("hp") is int and unit["hp"]==hp

static func capture(scene:Node3D,prior:Dictionary,order:Dictionary,viewer:int,span:float,observed:bool=false)->Dictionary:
    if not is_instance_valid(scene) or scene.get_meta("viewer",-1)!=viewer or viewer not in [0,1] or not is_finite(span) or span<=0.0 or not prior.get("terrain") is Array:
        return {}
    var kind:Variant=order.get("kind")
    var actor:Variant=order.get("unit_id")
    var target:Variant=order.get("target_id","")
    if kind not in ["move","attack"] or not actor is String or actor.is_empty() or not target is String or (kind=="attack" and (target.is_empty() or actor==target)):
        return {}
    var side:int=1-viewer if observed else viewer
    var source:Dictionary=_scalar(_unit(prior,actor))
    if source.is_empty() or source["faction"]!=side or prior.get("faction")!=side:
        return {}
    var other:Dictionary={}
    if kind=="attack":
        other=_scalar(_unit(prior,target))
        if other.is_empty() or other["faction"]!=1-side:
            return {}
    var public:Dictionary={}
    for id in ([actor] if kind=="move" else [actor,target]):
        var model:Node3D=Motion.public_model(scene,id)
        if model==null:
            continue
        var scalar:Dictionary=source if id==actor else other
        if scalar["role"]!="frigate" or scalar["pos"]!=model.get_meta("cell") or scalar["faction"]!=model.get_meta("faction"):
            continue
        var hp:int=scalar["hp"]
        if model.get_meta("m04_damage")!=Motion.damage_stage(hp):
            continue
        var record:Dictionary=scalar.duplicate()
        if kind=="move":
            var destination:Variant=order.get("cell")
            var origin:Vector2i=record["pos"]
            if not destination is Vector2i or destination==origin or not Motion.visible_water(scene,destination):
                continue
            if observed and absi(destination.x-origin.x)+absi(destination.y-origin.y)!=1:
                continue
            if not Vector2(model.position.x,model.position.z).is_equal_approx(Vector2(origin)*span):
                continue
            record["destination"]=destination
            record["world"]=model.position
        public[id]=record
    if public.is_empty():
        return {}
    return {"kind":kind,"actor":actor,"target":target,"side":side,"viewer":viewer,"observed":observed,"terrain":prior["terrain"],"source":source,"other":other,"public":public}

static func seal(captured:Dictionary,event:Dictionary,current:Dictionary)->Dictionary:
    var saved:Dictionary=captured.duplicate(false)
    captured.clear()
    var result:Variant=event.get("result")
    if saved.is_empty() or not result is Dictionary or result.get("valid")!=true or not result.get("state") is Dictionary or not is_same(result["state"],current) or event.get("kind")!=saved["kind"] or event.get("unit_id")!=saved["actor"] or current.get("terrain")!=saved["terrain"] or current.get("faction")!=saved["side"]:
        return {}
    if saved["observed"] and result.get("action")!=saved["kind"]:
        return {}
    var actor:String=saved["actor"]
    var target:String=saved["target"]
    var expected:Dictionary={}
    var public:Dictionary=saved["public"]
    if saved["kind"]=="move":
        var record:Dictionary=public.get(actor,{})
        if record.is_empty() or (saved["observed"] and (result.get("unit_id")!=actor or result.get("destination")!=record["destination"])) or not _matches(_unit(current,actor),record,record["hp"],record["destination"]):
            return {}
        expected[actor]={"role":"frigate","faction":record["faction"],"hp":record["hp"],"cell":record["destination"],"origin":record["pos"],"world":record["world"],"kind":"move"}
    else:
        if result.get("attacker_id")!=actor or result.get("defender_id")!=target:
            return {}
        var loss:Variant=result.get("damage")
        var counter:Variant=result.get("counter_damage")
        var a:Dictionary=saved["source"]
        var b:Dictionary=saved["other"]
        if not loss is int or not counter is int or loss<0 or loss>b["hp"] or counter<0 or counter>a["hp"]:
            return {}
        var consumed:bool=a["role"] in Combat.ONE_WAY_ROLES
        if result.get("consumed_unit_id","")!=(actor if consumed else "") or (consumed and counter!=0):
            return {}
        var ahp:int=0 if consumed else a["hp"]-counter
        var bhp:int=b["hp"]-loss
        if not _matches(_unit(current,actor),a,ahp,a["pos"]) or not _matches(_unit(current,target),b,bhp,b["pos"]):
            return {}
        for id in public:
            var record:Dictionary=public[id]
            var hp:int=ahp if id==actor else bhp
            var damage:int=counter if id==actor else loss
            var fires:bool=(loss>0 if id==actor else counter>0) and hp>0
            # Frigates are never one-way platforms. Still validate an
            # opposing expendable actor's actual consumption above.
            if id==actor and consumed:
                return {}
            if damage>0 or fires:
                expected[id]={"role":"frigate","faction":record["faction"],"hp":hp,"cell":record["pos"],"kind":"defeated" if hp==0 else "hit","loss":damage,"fires":fires}
    if expected.is_empty():
        return {}
    # Private exchange snapshots are intentionally excluded.
    return {"after":current,"viewer":saved["viewer"],"observed":saved["observed"],"expected":expected}

static func _still_matches(expected:Dictionary,current:Dictionary)->bool:
    for id in expected:
        var item:Dictionary=expected[id]
        if not _matches(_unit(current,id),item,item["hp"],item["cell"]):
            return false
    return not expected.is_empty()

static func collect(receipt:Dictionary,before:Node3D,current:Dictionary,span:float,enabled:bool=true)->Dictionary:
    var saved:Dictionary=receipt.duplicate(false)
    receipt.clear()
    if not enabled or saved.is_empty() or not is_instance_valid(before) or before.get_meta("viewer",-1)!=saved["viewer"] or not is_same(saved.get("after"),current) or not _still_matches(saved["expected"],current):
        return {}
    var driver:Motion=ensure(before,span)
    if driver==null:
        return {}
    var retired:Array[Dictionary]=[]
    for id in saved["expected"]:
        var item:Dictionary=saved["expected"][id]
        if item["kind"]=="defeated":
            var model:Node3D=Motion.public_model(before,id)
            if model==null or model.get_meta("cell")!=item["cell"] or model.get_meta("faction")!=item["faction"]:
                continue
            var entry:Dictionary=driver.take_retired(id)
            if not entry.is_empty():
                retired.append(entry)
    return {"after":current,"viewer":saved["viewer"],"observed":saved["observed"],"expected":saved["expected"],"retired":retired}

static func _dispose(entries:Array)->void:
    for e in entries:
        SfxLease.cancel_record(e)
        var model:Variant=e.get("model")
        if is_instance_valid(model) and model is Node3D and model.get_parent()==null:
            model.free()
    entries.clear()

static func play(effects:Dictionary,scene:Node3D,current:Dictionary,span:float,on_move:Callable=Callable(),on_hit:Callable=Callable(),on_wreck:Callable=Callable())->bool:
    var saved:Dictionary=effects.duplicate(false)
    effects.clear()
    if saved.is_empty():
        return false
    var entries:Array=saved.get("retired",[])
    if not is_instance_valid(scene) or scene.get_meta("viewer",-1)!=saved["viewer"] or not is_same(saved.get("after"),current) or not _still_matches(saved["expected"],current):
        _dispose(entries)
        return false
    var driver:Motion=ensure(scene,span,not entries.is_empty())
    if driver==null:
        _dispose(entries)
        return false
    var played:bool=false
    for e in entries:
        if driver.adopt_retired(e):
            played=true
            if on_wreck.is_valid():on_wreck.call(driver,e["model"],e["id"])
        else:
            _dispose([e])
    entries.clear()
    for id in saved["expected"]:
        var item:Dictionary=saved["expected"][id]
        var model:Node3D=Motion.public_model(scene,id)
        if item["kind"] in ["move","hit"]:
            var hp:int=item["hp"]
            if model==null or model.get_meta("cell")!=item["cell"] or model.get_meta("faction")!=item["faction"] or model.get_meta("m04_damage")!=Motion.damage_stage(hp):
                continue
        if item["kind"]=="move":
            var moved:bool=driver.play_move(id,item["origin"],item["world"],saved["observed"])
            if moved and on_move.is_valid():on_move.call(driver,id)
            played=moved or played
        elif item["kind"]=="hit":
            if item.get("loss",0)>0:
                var hit:bool=driver.play_hit(id,int(item["loss"])>=4)
                if hit and on_hit.is_valid():on_hit.call(driver,id)
                played=hit or played
            if item.get("fires",false):
                played=driver.play_fire(id) or played
    return played

static func discard(effects:Dictionary)->void:
    _dispose(effects.get("retired",[]))
    effects.clear()

# Transfer an in-progress retirement only within the same battle and
# viewer. A fresh actor, changed terrain or unknown tile discards it.
static func carry(scene:Node3D,prior:Dictionary,current:Dictionary)->Array[Dictionary]:
    var kept:Array[Dictionary]=[]
    if not is_instance_valid(scene):
        return kept
    var driver:=scene.get_node_or_null(DRIVER) as Motion
    if driver==null:
        return kept
    for e in driver.take_retired_for_refresh():
        var id:String=e["id"]
        var a:Dictionary=_unit(prior,id)
        var b:Dictionary=_unit(current,id)
        var record:Dictionary={"role":"frigate","faction":e["faction"]}
        if prior.get("terrain")==current.get("terrain") and _matches(a,record,0,e["cell"]) and _matches(b,record,0,e["cell"]):
            kept.append(e)
        else:
            _dispose([e])
    return kept

static func adopt_carried(scene:Node3D,entries:Array,span:float)->void:
    if entries.is_empty():
        return
    var driver:Motion=ensure(scene,span,true)
    for e in entries:
        if driver==null or not driver.adopt_retired(e):
            _dispose([e])
    entries.clear()
