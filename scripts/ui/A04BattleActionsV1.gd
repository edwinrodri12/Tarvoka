extends Node
## Confirmed public A04 visual playback only; no battle authority.
const Art=preload("res://scripts/ui/A04CombatDroneV1.gd")
const SfxLease=preload("res://scripts/audio/SfxNativeLeaseV1.gd")
const CombatActions=preload("res://scripts/core/BattleActions.gd")
const SFX_MARKERS:Dictionary={"attack":0.12,"impact":0.10,"wreck":0.20}
const MAX_ACTIONS:int=4
const MAX_WRECKS:int=2
const FLAG:String="a04_battle_action"
const WRECK:String="a04_battle_wreck"
const DRIVER:String="A04_AccionesBatalla"
var _effects:Array[Dictionary]=[]
var _ambient:Array[Node3D]=[]
var _cursor:int=0
var _clock:float=0.0
var _pending:float=0.0
func _ready()->void:
    var scene:=get_parent() as Node3D
    if is_instance_valid(scene):
        for node in scene.get_children():
            if node is Node3D and Art.has_model(node as Node3D) and int(node.get_meta("a04_damage",0)) in [2,3] and public_cell(scene,node.get_meta("cell",null)):
                _ambient.append(node as Node3D)
    _sync_processing()
func _sync_processing()->void:
    set_process(not _effects.is_empty() or not _ambient.is_empty())

static func public_cell(scene: Node3D, cell: Variant) -> bool:
    if not is_instance_valid(scene) or not bool(scene.get_meta("visual_only",false)) or not cell is Vector2i:
        return false
    var cells: Dictionary = scene.get_meta("public_cells",{})
    var tile: Dictionary = cells.get(cell,{})
    return bool(tile.get("seen",false)) and bool(tile.get("visible",false))

static func public_actor(scene: Node3D, id: String) -> Node3D:
    if not is_instance_valid(scene) or id.is_empty():
        return null
    var actor := scene.get_node_or_null(NodePath("Unidad3D_"+id)) as Node3D
    if not Art.has_model(actor) or actor.is_queued_for_deletion() or not actor.visible or not public_cell(scene,actor.get_meta("cell",null)):
        return null
    return actor

static func _unique(state: Dictionary,id: String) -> Dictionary:
    var found: Dictionary={}
    if id.is_empty() or not state.get("units") is Array:
        return found
    for unit in state["units"]:
        if not unit is Dictionary or str(unit.get("id",""))!=id:
            continue
        if not found.is_empty():
            return {}
        found=unit
    return found

static func capture(scene: Node3D, prior: Dictionary, order: Dictionary, viewer: int, observed: bool=false) -> Dictionary:
    var result: Dictionary = {}
    if not is_instance_valid(scene) or viewer not in [0,1] or int(scene.get_meta("viewer",-1))!=viewer:
        return result
    var kind := str(order.get("kind",""))
    if kind not in ["move","attack"]:
        return result
    var ids := [str(order.get("unit_id",""))]
    if kind=="attack":
        ids.append(str(order.get("target_id","")))
    var side: int=1-viewer if observed else viewer
    var source: Dictionary=_unique(prior,ids[0])
    if source.get("faction")!=side or int(source.get("hp",0))<=0:
        return result
    if kind=="attack":
        var target: Dictionary=_unique(prior,ids[1])
        if target.get("faction")!=1-side or int(target.get("hp",0))<=0 or ids[0]==ids[1]:
            return result
    var exchange: Dictionary={}
    for id in ids:
        var unit: Dictionary=_unique(prior,id)
        if not unit.get("hp") is int or unit["hp"]<=0 or not unit.get("pos") is Vector2i or not unit.get("role") is String:
            return result
        exchange[id]={"role":unit["role"],"hp":unit["hp"],"cell":unit["pos"],"faction":unit["faction"]}
    var participants: Dictionary = {}
    for unit in prior.get("units",[]):
        if not unit is Dictionary or str(unit.get("role",""))!="ucav":
            continue
        var id := str(unit.get("id",""))
        if id not in ids or int(unit.get("hp",0))<=0:
            continue
        var actor := public_actor(scene,id)
        if actor==null or actor.get_meta("cell",null)!=unit.get("pos") or int(actor.get_meta("faction",-1))!=int(unit.get("faction",-2)):
            continue
        if _unique(prior,id).is_empty() or (id==ids[0] and int(unit.get("faction",-1))!=side):
            continue
        participants[id]={"actor":actor,"hp":int(unit["hp"]),"cell":unit["pos"],"faction":int(unit["faction"])}
    # No opponent direction or location is copied into A04 playback.
    if not participants.is_empty():
        result={"kind":kind,"command":ids[0],"defender":ids[1] if kind=="attack" else "","target":order.get("cell"),"viewer":viewer,"participants":participants,"observed":observed,"side":side,"terrain":prior.get("terrain"),"exchange":exchange}
    return result

# Seal the exact committed exchange. Both participants are checked as
# scalar records, but only already-public A04 models become visual receipts.
static func seal(captured: Dictionary,event: Dictionary,current: Dictionary) -> Dictionary:
    if captured.is_empty():
        return {}
    var result: Variant=event.get("result")
    if not result is Dictionary or result.get("valid")!=true or not is_same(result.get("state"),current) or current.get("faction")!=captured["side"] or current.get("terrain")!=captured["terrain"]:
        return {}
    var kind: String=captured["kind"]
    var id: String=captured["command"]
    var observed: bool=captured["observed"]
    if event.get("kind")!=kind or event.get("unit_id")!=id or (observed and result.get("action")!=kind):
        return {}
    var expected: Dictionary={}
    var fires: Dictionary={}
    var exchange: Dictionary=captured["exchange"]
    if kind=="move":
        if not captured["target"] is Vector2i or (observed and (result.get("unit_id")!=id or result.get("destination")!=captured["target"])):
            return {}
        var old: Dictionary=exchange[id]
        var target: Vector2i=captured["target"]
        var origin: Vector2i=old["cell"]
        if target==origin or (observed and absi(target.x-origin.x)+absi(target.y-origin.y)!=1):
            return {}
        expected[id]={"role":old["role"],"cell":target,"hp":old["hp"],"faction":old["faction"]}
    else:
        var defender: String=captured["defender"]
        if result.get("attacker_id")!=id or result.get("defender_id")!=defender:
            return {}
        if not result.get("damage") is int or not result.get("counter_damage") is int or result["damage"]<0 or result["counter_damage"]<0:
            return {}
        var consumed: bool=exchange[id]["role"] in CombatActions.ONE_WAY_ROLES
        if result.get("consumed_unit_id","")!=(id if consumed else "") or (consumed and result["counter_damage"]!=0):
            return {}
        for participant in [id,defender]:
            var old: Dictionary=exchange[participant]
            var loss: int=result["counter_damage"] if participant==id else result["damage"]
            if loss>int(old["hp"]):
                return {}
            var hp: int=0 if participant==id and consumed else int(old["hp"])-loss
            expected[participant]={"role":old["role"],"cell":old["cell"],"hp":hp,"faction":old["faction"]}
            if hp>0 and (participant==id or result["counter_damage"]>0):
                if captured["participants"].has(participant):
                    fires[participant]=true
    if not _expected_matches(expected,current):
        return {}
    var public_capture: Dictionary=captured.duplicate(false)
    public_capture["fires"]=fires
    public_capture.erase("exchange")
    public_capture.erase("terrain")
    return {"after":current,"captured":public_capture,"expected":expected,"side":captured["side"],"terrain":captured["terrain"]}

static func seal_ai(captured: Dictionary,event: Dictionary,current: Dictionary) -> Dictionary:
    if not bool(captured.get("observed",false)):
        return {}
    return seal(captured,event,current)

static func _expected_matches(expected: Dictionary,current: Dictionary) -> bool:
    if expected.is_empty():
        return false
    for id in expected:
        var unit: Dictionary=_unique(current,id)
        var item: Dictionary=expected[id]
        if unit.get("role")!=item["role"] or unit.get("pos")!=item["cell"] or unit.get("faction")!=item["faction"] or not unit.get("hp") is int or unit["hp"]!=item["hp"]:
            return false
    return true

static func consume(receipt: Dictionary,current: Dictionary,scene: Node3D,enabled: bool=true) -> Dictionary:
    var saved: Dictionary=receipt.duplicate(false)
    receipt.clear()
    if not enabled or saved.is_empty() or not is_same(saved.get("after"),current) or not _expected_matches(saved.get("expected",{}),current) or current.get("faction")!=saved["side"] or current.get("terrain")!=saved["terrain"]:
        return {}
    return collect(saved["captured"],current,scene)

static func consume_ai(receipt: Dictionary,current: Dictionary,scene: Node3D,enabled: bool) -> Dictionary:
    return consume(receipt,current,scene,enabled)

# Called only via a sealed, single-use authoritative receipt.
static func collect(captured:Dictionary,after:Dictionary,scene:Node3D)->Dictionary:
    var result:Dictionary={"actions":[],"wrecks":[],"after":after}
    if captured.is_empty() or not is_instance_valid(scene) or scene.get_meta("viewer",-1)!=captured.get("viewer",-2):
        return result
    for id in captured["participants"]:
        var old:Dictionary=captured["participants"][id]
        var unit:Dictionary=_unique(after,id)
        var actor:=public_actor(scene,id)
        if actor==null or actor!=old["actor"] or unit.get("role")!="ucav" or unit.get("faction")!=old["faction"]:
            continue
        var hp:int=int(unit.get("hp",-1))
        var cell:Variant=unit.get("pos")
        var record:Dictionary={"id":id,"cell":cell,"faction":old["faction"],"viewer":captured["viewer"],"observed":captured["observed"]}
        if hp==0 and captured["kind"]=="attack" and cell==old["cell"]:
            var rest:Variant=actor.get_meta("a04_rest_position")
            if not rest is Vector3 or not rest.is_finite():
                continue
            actor.position=rest
            scene.remove_child(actor)
            result["wrecks"].append({"actor":actor,"id":id,"cell":cell,"faction":old["faction"],"viewer":captured["viewer"]})
        elif hp>0 and captured["kind"]=="move" and id==captured["command"] and cell==captured["target"] and cell is Vector2i and cell!=old["cell"] and hp==old["hp"]:
            var origin:Vector2i=old["cell"]
            var difference:Vector2i=cell-origin
            var rest:Variant=actor.get_meta("a04_rest_position")
            var translate:bool=absi(difference.x)+absi(difference.y)==1 and public_cell(scene,origin) and public_cell(scene,cell) and rest is Vector3 and rest.is_finite()
            if captured["observed"] and not translate:
                continue
            record["kind"]="move"
            record["translate"]=translate
            if translate:
                record["origin"]=origin
                record["start"]=rest
            result["actions"].append(record)
        elif hp>0 and captured["kind"]=="attack" and cell==old["cell"]:
            var counter:bool=id!=captured["command"]
            var fires:bool=bool(captured.get("fires",{}).get(id,false))
            if fires and not counter:
                var attack:Dictionary=record.duplicate()
                attack["kind"]="attack"
                result["actions"].append(attack)
            if hp<old["hp"]:
                var hit:Dictionary=record.duplicate()
                hit["kind"]="impact"
                result["actions"].append(hit)
            if fires and counter:
                var reply:Dictionary=record.duplicate()
                reply["kind"]="attack"
                reply["counter"]=true
                result["actions"].append(reply)
    return result

func _count(wrecks:bool)->int:
    var total:int=0
    for entry in _effects:
        if (entry["kind"]=="wreck")==wrecks:
            total+=1
    return total

func play(action:Dictionary)->bool:
    var scene:=get_parent() as Node3D
    var actor:=public_actor(scene,str(action.get("id","")))
    var kind:String=str(action.get("kind",""))
    if actor==null or _count(false)>=MAX_ACTIONS or kind not in ["move","attack","impact"]:
        return false
    if actor.get_meta("cell",null)!=action.get("cell") or actor.get_meta("faction",-1)!=action.get("faction",-2) or scene.get_meta("viewer",-1)!=action.get("viewer",-2):
        return false
    var viewer:int=int(action["viewer"])
    if viewer not in [0,1]:
        return false
    if kind!="impact":
        var side:int=1-viewer if action.get("observed",false) else viewer
        if kind=="attack" and action.get("counter",false):
            side=1-side
        if actor.get_meta("faction")!=side:
            return false
    for entry in _effects:
        if entry["actor"]==actor and entry["kind"]==kind:
            return false
    var stage:int=int(actor.get_meta("a04_damage",4))
    if stage<0 or stage>=4:
        return false
    var end:Vector3=actor.get_meta("a04_rest_position",actor.position)
    var start:Vector3=end
    if kind=="move" and action.get("translate",false):
        var origin:Variant=action.get("origin")
        var target:Vector2i=actor.get_meta("cell")
        var origin_position:Variant=action.get("start")
        if origin is Vector2i and origin_position is Vector3 and origin_position.is_finite() and public_cell(scene,origin):
            var offset:Vector2i=origin-target
            var expected:Vector3=end+Vector3(float(offset.x)*2.40,0.0,float(offset.y)*2.40)
            if absi(offset.x)+absi(offset.y)==1 and Vector2(origin_position.x-expected.x,origin_position.z-expected.z).length()<0.001 and absf(origin_position.y-end.y)<3.0:
                start=origin_position
    if kind=="move" and action.get("observed",false) and start==end:
        return false
    # An observed movement must remain public at BOTH endpoints throughout
    # playback, including a visibility update without rebuilding the scene.
    var public_origin:Variant=action.get("origin") if kind=="move" and action.get("observed",false) else null
    _effects.append({"actor":actor,"kind":kind,"stage":stage,"elapsed":0.0,"duration":0.80 if kind=="move" else (0.95 if kind=="attack" else 0.55),"start":start,"end":end,"cell":action["cell"],"public_origin":public_origin,"shown":false})
    _sync_processing()
    return true

func play_wreck(entry:Dictionary)->bool:
    var scene:=get_parent() as Node3D
    var reference:Variant=entry.get("actor")
    if not is_instance_valid(reference) or not is_instance_valid(scene) or _count(true)>=MAX_WRECKS:
        return false
    var actor:=reference as Node3D
    var id:String=str(entry.get("id",""))
    if not Art.has_model(actor) or actor.is_queued_for_deletion() or actor.get_parent()!=null or id.is_empty() or str(actor.name)!="Unidad3D_"+id:
        return false
    if scene.get_meta("viewer",-1)!=entry.get("viewer",-2) or actor.get_meta("faction",-1)!=entry.get("faction",-2) or actor.get_meta("cell",null)!=entry.get("cell") or not public_cell(scene,entry.get("cell")):
        return false
    if scene.has_node(NodePath("Unidad3D_"+id)) or scene.has_node(NodePath("EfectoCaidaA04_"+id)):
        return false
    actor.name="EfectoCaidaA04_"+id
    for key in ["cell","faction","selected","visual_layer","a04_rest_position",FLAG]:
        if actor.has_meta(key):
            actor.remove_meta(key)
    actor.set_meta(WRECK,true)
    scene.add_child(actor)
    Art.pose(actor,"wreck",0.0,4)
    _effects.append({"actor":actor,"kind":"wreck","stage":4,"elapsed":0.0,"duration":1.45,"start":actor.position,"cell":entry["cell"],"shown":false,"id":id,"faction":entry["faction"],"viewer":entry["viewer"]})
    _sync_processing()
    return true

# Bind only the matching public receipt after successful native acceptance.
func bind_confirmed_sfx(id:String,kind:String,audio:Node,owner:Control)->void:
    _bind_action_audio(id,kind,audio,owner,"")

func bind_confirmed_hit_sfx(id:String,audio:Node,owner:Control,cue:String)->void:
    if not cue.is_empty():
        _bind_action_audio(id,"impact",audio,owner,cue)

func _bind_action_audio(id:String,kind:String,audio:Node,owner:Control,cue:String)->void:
    if kind not in ["move","attack","impact"]:
        return
    var actor:=public_actor(get_parent() as Node3D,id)
    if actor==null:
        return
    for entry in _effects:
        if entry.get("actor")==actor and entry.get("kind")==kind and float(entry["elapsed"])==0.0 and not entry.has("sfx"):
            var lease:=SfxLease.new()
            if lease.bind(audio,owner):
                entry["sfx"]=lease
                entry["sfx_cue"]=cue
            return

func bind_confirmed_wreck_sfx(model:Node3D,audio:Node,owner:Control)->void:
    for entry in _effects:
        if entry.get("kind")=="wreck" and entry.get("actor")==model and float(entry["elapsed"])==0.0 and not entry.has("sfx") and is_instance_valid(model) and model.get_parent()==get_parent() and public_cell(get_parent() as Node3D,entry.get("cell")):
            var lease:=SfxLease.new()
            if lease.bind(audio,owner):
                entry["sfx"]=lease
            return

func _advance_audio(entry:Dictionary,actor:Node3D,phase:float,remaining:float)->void:
    if not entry.has("sfx"):
        return
    var lease=entry["sfx"]
    if not actor.is_visible_in_tree():
        lease.cancel()
        return
    if not lease.live() or phase<=0.0 or phase>=1.0:
        return
    match str(entry["kind"]):
        "move":
            if not bool(entry.get("sfx_move_started",false)):
                entry["sfx_move_started"]=true
                lease.loop("jet_light",-20.0,remaining)
        "attack":
            var flash:=actor.get_node_or_null("Airframe/Effects/Flash") as Node3D
            if flash!=null and flash.is_visible_in_tree():
                lease.once_at(phase,float(SFX_MARKERS["attack"]),"missile",-13.0)
        "impact":
            var flash:=actor.get_node_or_null("Airframe/Effects/Flash") as Node3D
            if flash!=null and flash.is_visible_in_tree():
                lease.once_at(phase,float(SFX_MARKERS["impact"]),str(entry["sfx_cue"]),-12.0)
            if phase>=.10:
                lease.fire_if_visible(actor,NodePath("Airframe/Effects/Flame"),remaining)
        "wreck":
            var fragment:=actor.get_node_or_null("Airframe/Effects/WreckDetail0") as Node3D
            if fragment!=null and fragment.is_visible_in_tree():
                lease.once_at(phase,float(SFX_MARKERS["wreck"]),"airframe_crash",-15.0)
            if phase<.85:
                lease.fire_if_visible(actor,NodePath("Airframe/Effects/Flame"),minf(remaining,float(entry["duration"])*(.85-phase)))
            else:
                lease.stop_fire()

func _exit_tree()->void:
    for entry in _effects:
        SfxLease.cancel_record(entry)

# Preserve the exact detached visual instance only in the same confirmed match.
static func _defeated(state:Dictionary,entry:Dictionary)->bool:
    var unit:Dictionary=_unique(state,str(entry.get("id","")))
    return not unit.is_empty() and unit.get("role")=="ucav" and unit.get("hp")==0 and unit.get("pos")==entry.get("cell") and unit.get("faction")==entry.get("faction")

func take_wrecks(prior:Dictionary,current:Dictionary)->Array[Dictionary]:
    var carried:Array[Dictionary]=[]
    var kept:Array[Dictionary]=[]
    var scene:=get_parent() as Node3D
    for entry in _effects:
        if entry["kind"]!="wreck":
            kept.append(entry)
            continue
        var reference:Variant=entry.get("actor")
        if not is_instance_valid(reference):
            SfxLease.cancel_record(entry)
            continue
        var actor:=reference as Node3D
        if actor.is_queued_for_deletion() or actor.get_parent()!=scene:
            SfxLease.cancel_record(entry)
            continue
        if prior.get("terrain")!=current.get("terrain") or not _defeated(prior,entry) or not _defeated(current,entry) or not public_cell(scene,entry.get("cell")):
            SfxLease.cancel_record(entry)
            scene.remove_child(actor)
            actor.queue_free()
            continue
        scene.remove_child(actor)
        carried.append(entry)
    _effects=kept
    _sync_processing()
    return carried

func resume_wreck(entry:Dictionary)->bool:
    var scene:=get_parent() as Node3D
    var reference:Variant=entry.get("actor")
    if not is_instance_valid(scene) or not is_instance_valid(reference) or _count(true)>=MAX_WRECKS:
        return false
    var actor:=reference as Node3D
    var elapsed:float=float(entry.get("elapsed",-1.0))
    var id:String=str(entry.get("id",""))
    if not Art.has_model(actor) or actor.is_queued_for_deletion() or actor.get_parent()!=null or not actor.get_meta(WRECK,false) or actor.get_meta("a04_damage",0)!=4:
        return false
    if entry.get("kind")!="wreck" or id.is_empty() or str(actor.name)!="EfectoCaidaA04_"+id or scene.has_node(NodePath(str(actor.name))) or scene.has_node(NodePath("Unidad3D_"+id)):
        return false
    if not is_finite(elapsed) or elapsed<0.0 or elapsed>=1.45 or entry.get("viewer",-2)!=scene.get_meta("viewer",-1) or not public_cell(scene,entry.get("cell")):
        return false
    scene.add_child(actor)
    _effects.append(entry)
    _sync_processing()
    return true

func advance(delta:float)->void:
    if not is_finite(delta) or delta<0.0:
        return
    var scene:=get_parent() as Node3D
    var next:Array[Dictionary]=[]
    var busy:Dictionary={}
    for entry in _effects:
        var reference:Variant=entry["actor"]
        if not is_instance_valid(reference):
            SfxLease.cancel_record(entry)
            continue
        var actor:=reference as Node3D
        if actor.is_queued_for_deletion() or actor.get_parent()!=scene:
            SfxLease.cancel_record(entry)
            continue
        var kind:String=entry["kind"]
        var visibility_origin:Variant=entry.get("public_origin")
        var destination_public:bool=public_cell(scene,entry["cell"])
        if not destination_public or (visibility_origin!=null and not public_cell(scene,visibility_origin)):
            SfxLease.cancel_record(entry)
            if kind=="wreck":
                scene.remove_child(actor)
                actor.queue_free()
            else:
                actor.position=entry["end"]
                Art.pose(actor,"idle",0.0,entry["stage"])
                if actor.has_meta(FLAG):
                    actor.remove_meta(FLAG)
                # A projection refresh normally replaces this scene. If
                # visibility changes in place, fail closed until that rebuild.
                if not destination_public and actor.get_meta("faction",-1)!=scene.get_meta("viewer",-2):
                    actor.hide()
            continue
        var instance:int=actor.get_instance_id()
        if busy.has(instance):
            next.append(entry)
            continue
        busy[instance]=true
        var duration:float=entry["duration"]
        var elapsed:float=minf(duration,float(entry["elapsed"])+minf(delta,duration))
        # Do not skip a not-yet-crossed native audio marker on a long frame.
        # Preserve the original midpoint rule and never rewind a shown phase.
        if elapsed>=duration:
            var pending_marker:bool=SFX_MARKERS.has(kind) and entry.has("sfx") and float(entry["elapsed"])<duration*float(SFX_MARKERS.get(kind,0.0)) and entry["sfx"].live()
            if not entry["shown"] or pending_marker:
                elapsed=duration*0.5
        if elapsed>=duration:
            SfxLease.cancel_record(entry)
            if kind=="wreck":
                scene.remove_child(actor)
                actor.queue_free()
            else:
                actor.position=entry["end"]
                Art.pose(actor,"idle",0.0,entry["stage"])
                if actor.has_meta(FLAG):
                    actor.remove_meta(FLAG)
            continue
        var phase:float=elapsed/duration
        if kind=="wreck":
            actor.position=entry["start"]+Vector3.DOWN*0.85*smoothstep(0.0,1.0,phase)
        elif kind=="move":
            var origin:Vector3=entry["start"]
            actor.position=origin.lerp(entry["end"],smoothstep(0.0,1.0,phase))
        Art.pose(actor,kind,phase,int(entry["stage"]))
        actor.set_meta(FLAG,kind)
        entry["elapsed"]=elapsed
        entry["shown"]=entry["shown"] or phase>0.0
        _advance_audio(entry,actor,phase,maxf(0.0,duration-elapsed))
        next.append(entry)
    _effects=next
    _sync_processing()

func advance_ambient(delta:float)->void:
    if not is_finite(delta) or delta<=0.0 or _ambient.is_empty():
        return
    _clock=fposmod(_clock+fposmod(delta,2.4),2.4)
    _pending+=minf(delta,0.125)
    if _pending<0.125:
        return
    _pending=fposmod(_pending,0.125)
    for i in range(mini(_ambient.size(),8)):
        if _ambient.is_empty():
            break
        var index:int=posmod(_cursor,_ambient.size())
        var reference:Variant=_ambient[index]
        if not is_instance_valid(reference) or reference.is_queued_for_deletion() or reference.get_parent()!=get_parent():
            _ambient.remove_at(index)
            _cursor=index
            continue
        var scene:=get_parent() as Node3D
        if not public_cell(scene,reference.get_meta("cell",null)):
            if reference.get_meta("faction",-1)!=scene.get_meta("viewer",-2):
                reference.hide()
            _ambient.remove_at(index)
            _cursor=index
            continue
        _cursor=(index+1)%_ambient.size()
        var actor:=reference as Node3D
        var busy:bool=_effects.any(func(entry:Dictionary)->bool: return is_instance_valid(entry["actor"]) and entry["actor"]==actor)
        var stage:int=int(actor.get_meta("a04_damage",0))
        if not busy and stage in [2,3]:
            Art.animate_ambient(actor,_clock/2.4)
    _sync_processing()

func _process(delta:float)->void:
    advance(delta)
    advance_ambient(delta)
