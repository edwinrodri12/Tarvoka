extends Node
## M06 visual playback; does not own or mutate battle state.
const Art = preload("res://scripts/ui/M06SubmarineV1.gd")
const SfxLease=preload("res://scripts/audio/SfxNativeLeaseV1.gd")
const CombatActions = preload("res://scripts/core/BattleActions.gd")
const FLAG := "m06_battle_action"
const WRECK := "m06_battle_wreck"
const MAX_ACTIONS := 4
const MAX_WRECKS := 2
var _effects: Array[Dictionary] = []
var cell_span: float = 2.40
const AMBIENT_INTERVAL: float=0.125
const AMBIENT_PERIOD: float=2.4
const AMBIENT_BATCH: int=8
var _ambient: Array[Node3D]=[]
var _ambient_cursor: int=0
var _ambient_clock: float=0.0
var _ambient_pending: float=0.0

func _ready() -> void:
    var scene:=get_parent() as Node3D
    if is_instance_valid(scene):
        for child in scene.get_children():
            if child is Node3D and _is_ambient(child as Node3D):
                _ambient.append(child as Node3D)
    _update_processing()

func _is_ambient(actor: Node3D) -> bool:
    if not Art.has_model(actor) or actor.is_queued_for_deletion() or actor.get_parent()!=get_parent() or not str(actor.name).begins_with("Unidad3D_"):
        return false
    var stage:=int(actor.get_meta("m06_damage",0))
    return stage in [2,3] and public_cell(get_parent() as Node3D,actor.get_meta("cell",null))

func _update_processing() -> void:
    set_process(not _effects.is_empty() or not _ambient.is_empty())

func advance_ambient(delta: float) -> void:
    if not is_finite(delta) or delta<=0.0 or _ambient.is_empty():
        return
    _ambient_clock=fposmod(_ambient_clock+fposmod(delta,AMBIENT_PERIOD),AMBIENT_PERIOD)
    _ambient_pending+=minf(delta,AMBIENT_INTERVAL)
    if _ambient_pending<AMBIENT_INTERVAL:
        return
    _ambient_pending=fposmod(_ambient_pending,AMBIENT_INTERVAL)
    var count: int=mini(_ambient.size(),AMBIENT_BATCH)
    for i in range(count):
        if _ambient.is_empty():
            break
        var index:=posmod(_ambient_cursor,_ambient.size())
        var reference: Variant=_ambient[index]
        if not is_instance_valid(reference) or not _is_ambient(reference as Node3D):
            _ambient.remove_at(index)
            _ambient_cursor=index
            continue
        var actor: Node3D=reference as Node3D
        _ambient_cursor=(index+1)%_ambient.size()
        var busy:=false
        for entry in _effects:
            if is_instance_valid(entry.get("actor")) and entry["actor"]==actor:
                busy=true
                break
        if busy:
            continue
        var cell: Vector2i=actor.get_meta("cell")
        Art.pose(actor,"idle",fposmod(_ambient_clock/AMBIENT_PERIOD+float(cell.x*3+cell.y*5)*0.071,1.0),int(actor.get_meta("m06_damage",0)))
    _update_processing()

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
    if not Art.has_model(actor) or actor.is_queued_for_deletion() or not public_cell(scene,actor.get_meta("cell",null)):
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
        if not unit is Dictionary or str(unit.get("role",""))!="submarine":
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
    # A visual heading is allowed only if both participants already have
    # public models in this exact scene. A hidden attacker or target cannot
    # leak its location through the orientation of a visible submarine.
    var headings: Dictionary={}
    if kind=="attack":
        for id in participants:
            var other: String=ids[1] if id==ids[0] else ids[0]
            var other_record: Dictionary=exchange[other]
            var other_actor:=scene.get_node_or_null(NodePath("Unidad3D_"+other)) as Node3D
            if not is_instance_valid(other_actor) or other_actor.is_queued_for_deletion() or not public_cell(scene,other_record["cell"]):
                continue
            if other_actor.get_meta("cell",null)!=other_record["cell"] or int(other_actor.get_meta("faction",-1))!=int(other_record["faction"]):
                continue
            var direction: Vector2i=other_record["cell"]-participants[id]["cell"]
            if direction!=Vector2i.ZERO:
                headings[id]=direction
    if not participants.is_empty():
        result={"kind":kind,"command":ids[0],"defender":ids[1] if kind=="attack" else "","target":order.get("cell"),"viewer":viewer,"participants":participants,"observed":observed,"side":side,"terrain":prior.get("terrain"),"exchange":exchange,"headings":headings}
    return result

# Seal the exact committed exchange. Both participants are checked as
# scalar records, but only already-public M06 models become visual receipts.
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

# Called only after the original order confirmation returns committed.
# Dead actors are detached before the old public scene is destroyed.
static func collect(captured: Dictionary, after: Dictionary, scene: Node3D) -> Dictionary:
    var result: Dictionary = {"actions":[],"wrecks":[],"after":after}
    if captured.is_empty() or not is_instance_valid(scene) or int(scene.get_meta("viewer",-1))!=int(captured.get("viewer",-2)):
        return result
    for unit in after.get("units",[]):
        if not unit is Dictionary or str(unit.get("role",""))!="submarine":
            continue
        var id := str(unit.get("id",""))
        var old: Dictionary = captured["participants"].get(id,{})
        if old.is_empty() or int(unit.get("faction",-2))!=int(old["faction"]):
            continue
        var actor := public_actor(scene,id)
        if actor==null or actor!=old["actor"] or _unique(after,id).is_empty():
            continue
        var hp := int(unit.get("hp",-1))
        var cell: Variant = unit.get("pos")
        if hp==0 and captured["kind"]=="attack" and cell==old["cell"] and hp<int(old["hp"]):
            var rest: Variant=actor.get_meta("m06_rest_position")
            if not rest is Vector3 or not rest.is_finite():
                continue
            actor.position=rest
            scene.remove_child(actor)
            result["wrecks"].append({"actor":actor,"cell":cell,"viewer":captured["viewer"],"unit_id":id,"faction":old["faction"]})
            continue
        if hp<=0:
            continue
        if captured["kind"]=="move" and id==captured["command"] and cell==captured["target"] and cell is Vector2i and cell!=old["cell"] and hp==int(old["hp"]):
            var origin: Vector2i = old["cell"]
            var heading: Vector2i = cell-origin
            var cells: Dictionary = scene.get_meta("public_cells",{})
            var translate: bool = absi(heading.x)+absi(heading.y)==1
            for p in [origin,cell]:
                translate = translate and public_cell(scene,p) and str(cells.get(p,{}).get("kind",""))=="water"
            if bool(captured.get("observed",false)) and not translate:
                continue
            result["actions"].append({"id":id,"kind":"move","cell":cell,"faction":old["faction"],"origin":origin,"heading":heading,"translate":translate,"observed":captured.get("observed",false),"viewer":captured["viewer"]})
        elif captured["kind"]=="attack" and cell==old["cell"]:
            var counter: bool=id!=captured["command"]
            var fires: bool=bool(captured.get("fires",{}).get(id,not counter))
            var heading: Vector2i=captured.get("headings",{}).get(id,Vector2i.ZERO)
            if fires and not counter:
                result["actions"].append({"id":id,"kind":"attack","cell":cell,"faction":old["faction"],"observed":captured.get("observed",false),"viewer":captured["viewer"],"heading":heading})
            if hp<int(old["hp"]):
                result["actions"].append({"id":id,"kind":"impact","cell":cell,"faction":old["faction"]})
            if fires and counter:
                result["actions"].append({"id":id,"kind":"attack","cell":cell,"faction":old["faction"],"observed":captured.get("observed",false),"viewer":captured["viewer"],"counter":true,"heading":heading})
    return result

func play(action: Dictionary) -> bool:
    var scene := get_parent() as Node3D
    var actor := public_actor(scene,str(action.get("id","")))
    var kind := str(action.get("kind",""))
    if actor==null or _count(false)>=MAX_ACTIONS or kind not in ["move","attack","impact"]:
        return false
    if actor.get_meta("cell",null)!=action.get("cell") or int(actor.get_meta("faction",-1))!=int(action.get("faction",-2)):
        return false
    var viewer: int=int(scene.get_meta("viewer",-2))
    if viewer not in [0,1]:
        return false
    if kind!="impact":
        var observed: bool=bool(action.get("observed",false))
        var allowed: int=1-viewer if observed else viewer
        if kind=="attack" and bool(action.get("counter",false)):
            allowed=1-allowed
        if int(actor.get_meta("faction",-1))!=allowed or ((observed or bool(action.get("counter",false))) and action.get("viewer")!=viewer):
            return false
        if observed and kind=="move" and (not bool(action.get("translate",false)) or not public_cell(scene,action.get("origin"))):
            return false
    for existing in _effects:
        if existing["actor"]==actor and existing["kind"]==kind:
            return false
    var stage := int(actor.get_meta("m06_damage",4))
    if stage>=4:
        return false
    var end := actor.position
    var start := end
    var yaw := actor.rotation.y
    if kind=="move" and bool(action.get("translate",false)) and public_cell(scene,action.get("origin")):
        var origin: Vector2i = action["origin"]
        var target: Vector2i = action["cell"]
        var cells: Dictionary = scene.get_meta("public_cells",{})
        if absi(target.x-origin.x)+absi(target.y-origin.y)==1 and str(cells.get(origin,{}).get("kind",""))=="water" and str(cells.get(target,{}).get("kind",""))=="water":
            # Derive canonical origin from rebuilt final cell; never reuse a transient old pose.
            start=end+Vector3(float(origin.x-target.x)*cell_span,0.0,float(origin.y-target.y)*cell_span)
    if kind=="move" and bool(action.get("observed",false)) and start==end:
        return false
    var direction: Variant=action.get("heading",Vector2i.ZERO)
    if not direction is Vector2i:
        return false
    var duration := 0.80 if kind=="move" else (0.95 if kind=="attack" else 0.55)
    _effects.append({"actor":actor,"kind":kind,"stage":stage,"elapsed":0.0,"duration":duration,"start":start,"end":end,"yaw":yaw,"heading":action.get("heading",Vector2i.ZERO),"shown":false})
    set_process(true)
    return true

func play_wreck(entry: Dictionary) -> bool:
    var scene := get_parent() as Node3D
    var reference: Variant = entry.get("actor")
    if not is_instance_valid(reference) or not is_instance_valid(scene) or _count(true)>=MAX_WRECKS:
        return false
    var actor := reference as Node3D
    if not Art.has_model(actor) or actor.get_parent()!=null or not public_cell(scene,entry.get("cell")) or int(scene.get_meta("viewer",-1))!=int(entry.get("viewer",-2)):
        return false
    if scene.has_node(NodePath(str(actor.name))) or not str(actor.name).begins_with("Unidad3D_"):
        return false
    var id := str(entry.get("unit_id",""))
    if id.is_empty() or str(actor.name)!="Unidad3D_"+id or int(actor.get_meta("faction",-2))!=int(entry.get("faction",-1)):
        return false
    if scene.has_node(NodePath("EfectoHundimientoM06_"+id)):
        return false
    actor.name="EfectoHundimientoM06_"+id
    for key in ["cell","faction","selected","visual_layer","m06_rest_position",FLAG]:
        if actor.has_meta(key):
            actor.remove_meta(key)
    actor.set_meta(WRECK,true)
    scene.add_child(actor)
    Art.pose(actor,"sink",0.0,4)
    _effects.append({"actor":actor,"kind":"sink","stage":4,"elapsed":0.0,"duration":1.75,"cell":entry["cell"],"shown":false,"unit_id":id,"faction":entry["faction"],"viewer":entry["viewer"]})
    set_process(true)
    return true

# Called only after the map accepted the public visual action and the board
# granted the matching audio receipt. No independent gameplay or audio node.
func bind_confirmed_sfx(id: String,kind: String,audio: Node,owner: Control) -> void:
    _bind_action_audio(id,kind,audio,owner,"")

func bind_confirmed_hit_sfx(id: String,audio: Node,owner: Control,cue: String) -> void:
    _bind_action_audio(id,"impact",audio,owner,cue)

func _bind_action_audio(id: String,kind: String,audio: Node,owner: Control,cue: String) -> void:
    for entry in _effects:
        var actor: Variant=entry.get("actor")
        if entry.get("kind")==kind and is_instance_valid(actor) and str(actor.name)=="Unidad3D_"+id and float(entry["elapsed"])==0.0 and not entry.has("sfx"):
            var lease:=SfxLease.new()
            if lease.bind(audio,owner):
                entry["sfx"]=lease
                entry["sfx_cue"]=cue
            return

func bind_confirmed_wreck_sfx(model: Node3D,audio: Node,owner: Control) -> void:
    for entry in _effects:
        if entry.get("kind")=="sink" and entry.get("actor")==model and float(entry["elapsed"])==0.0 and not entry.has("sfx"):
            var lease:=SfxLease.new()
            if lease.bind(audio,owner):
                entry["sfx"]=lease
            return

func _advance_audio(entry: Dictionary,actor: Node3D,phase: float,remaining: float) -> void:
    if not entry.has("sfx"):
        return
    var lease=entry["sfx"]
    if not actor.is_visible_in_tree():
        lease.cancel()
        return
    if not lease.live():
        return
    match str(entry["kind"]):
        "move":
            if phase<1.0 and not bool(entry.get("sfx_move_started",false)) and actor.get_node("WaterFX/Wake").is_visible_in_tree():
                entry["sfx_move_started"]=true
                lease.loop("submarine",-20.0,remaining)
        "attack":
            # Native surface disturbance has a guaranteed visible .30 phase.
            var flash:=actor.get_node_or_null("WaterFX/Disturbance") as Node3D
            if flash!=null and flash.is_visible_in_tree():
                lease.once_at(phase,0.30,"torpedo",-13.0)
        "impact":
            var flash:=actor.get_node_or_null("Body/Damage/Impact") as Node3D
            if flash!=null and flash.is_visible_in_tree():
                lease.once_at(phase,0.20,str(entry["sfx_cue"]),-12.0)
            if phase>=0.20:
                lease.fire_if_visible(actor,NodePath("Body/Damage/Fire"),remaining)
        "sink":
            # M06 submerges; its art deliberately has no fire during sinking.
            var wake:=actor.get_node_or_null("WaterFX/Disturbance") as Node3D
            if wake!=null and wake.is_visible_in_tree():
                lease.once_at(phase,0.50,"sinking_hull",-15.0)

func _exit_tree() -> void:
    for entry in _effects:
        SfxLease.cancel_record(entry)

func _count(wrecks: bool) -> int:
    var total: int=0
    for entry in _effects:
        if (entry["kind"]=="sink")==wrecks:
            total+=1
    return total

static func _defeated(state: Dictionary, entry: Dictionary) -> bool:
    var matches: int=0
    var valid: bool=false
    for unit in state.get("units",[]):
        if not unit is Dictionary or str(unit.get("id",""))!=str(entry.get("unit_id","")):
            continue
        matches+=1
        valid=str(unit.get("role",""))=="submarine" and unit.get("hp")==0 and unit.get("pos")==entry.get("cell") and unit.get("faction")==entry.get("faction")
    return matches==1 and valid

# Only carry an already visible visual wreck within the same match.
# Transfer ownership before rebuilding, then recheck the new scene.
func take_wrecks(prior: Dictionary, current: Dictionary) -> Array[Dictionary]:
    var carried: Array[Dictionary]=[]
    var kept: Array[Dictionary]=[]
    var scene := get_parent() as Node3D
    for entry in _effects:
        if entry["kind"]!="sink":
            kept.append(entry)
            continue
        var reference: Variant=entry.get("actor")
        if not is_instance_valid(reference):
            SfxLease.cancel_record(entry)
            continue
        var actor := reference as Node3D
        if actor==null or actor.is_queued_for_deletion() or actor.get_parent()!=scene:
            SfxLease.cancel_record(entry)
            continue
        if prior.get("terrain")!=current.get("terrain") or not _defeated(prior,entry) or not _defeated(current,entry) or not public_cell(scene,entry.get("cell")):
            SfxLease.cancel_record(entry)
            actor.queue_free()
            continue
        scene.remove_child(actor)
        carried.append(entry)
    _effects=kept
    _update_processing()
    return carried

func resume_wreck(entry: Dictionary) -> bool:
    var scene := get_parent() as Node3D
    var reference: Variant=entry.get("actor")
    if not is_instance_valid(reference) or not is_instance_valid(scene) or _count(true)>=MAX_WRECKS:
        SfxLease.cancel_record(entry)
        return false
    var actor := reference as Node3D
    var elapsed := float(entry.get("elapsed",-1.0))
    var id := str(entry.get("unit_id",""))
    if not Art.has_model(actor) or actor.is_queued_for_deletion() or actor.get_parent()!=null or not bool(actor.get_meta(WRECK,false)) or int(actor.get_meta("m06_damage",0))!=4:
        SfxLease.cancel_record(entry)
        return false
    if id.is_empty() or str(actor.name)!="EfectoHundimientoM06_"+id or scene.has_node(NodePath(str(actor.name))) or scene.has_node(NodePath("Unidad3D_"+id)):
        SfxLease.cancel_record(entry)
        return false
    if not is_finite(elapsed) or elapsed<0.0 or elapsed>=1.75 or int(scene.get_meta("viewer",-1))!=int(entry.get("viewer",-2)) or not public_cell(scene,entry.get("cell")):
        SfxLease.cancel_record(entry)
        return false
    scene.add_child(actor)
    _effects.append(entry)
    set_process(true)
    return true

func advance(delta: float) -> void:
    if not is_finite(delta) or delta<0.0:
        return
    var scene := get_parent() as Node3D
    var busy: Dictionary = {}
    var next: Array[Dictionary] = []
    for entry in _effects:
        var reference: Variant = entry["actor"]
        if not is_instance_valid(reference):
            SfxLease.cancel_record(entry)
            continue
        var actor := reference as Node3D
        if actor.is_queued_for_deletion() or actor.get_parent()!=scene:
            SfxLease.cancel_record(entry)
            continue
        var kind: String = entry["kind"]
        var id := actor.get_instance_id()
        if busy.has(id):
            next.append(entry)
            continue
        busy[id]=true
        var cell: Variant = entry.get("cell") if kind=="sink" else actor.get_meta("cell",null)
        if not public_cell(scene,cell):
            SfxLease.cancel_record(entry)
            if kind=="sink":
                actor.queue_free()
            else:
                _restore(actor,entry)
            continue
        var elapsed: float = float(entry["elapsed"])+delta
        var duration: float = entry["duration"]
        var phase := clampf(elapsed/duration,0.0,1.0)
        # Ensure a dropped frame cannot skip the only visible action flash.
        var peak := 0.30 if kind=="attack" else (0.20 if kind=="impact" else 0.50)
        if kind!="move" and not bool(entry["shown"]) and phase>=peak:
            phase=peak
            elapsed=phase*duration
            entry["shown"]=true
        entry["elapsed"]=elapsed
        if kind=="move":
            var start: Vector3 = entry["start"]
            var end: Vector3 = entry["end"]
            actor.position=start.lerp(end,phase*phase*(3.0-2.0*phase))
            var heading: Vector2i=entry["heading"]
            if heading!=Vector2i.ZERO:
                actor.rotation.y=atan2(-float(heading.x),-float(heading.y))
        elif kind=="attack":
            var aim: Vector2i=entry["heading"]
            if aim!=Vector2i.ZERO:
                actor.rotation.y=atan2(-float(aim.x),-float(aim.y))
        actor.set_meta(FLAG,kind)
        if Art.pose(actor,kind,phase,int(entry["stage"])):
            _advance_audio(entry,actor,phase,maxf(0.0,duration-elapsed))
        if phase>=1.0:
            SfxLease.cancel_record(entry)
            if kind=="sink":
                scene.remove_child(actor)
                actor.queue_free()
            else:
                _restore(actor,entry)
        else:
            next.append(entry)
    _effects=next
    _update_processing()

func _restore(actor: Node3D, entry: Dictionary) -> void:
    actor.position=entry["end"]
    actor.rotation.y=entry["yaw"]
    Art.pose(actor,"idle",0.0,int(actor.get_meta("m06_damage",entry["stage"])))
    if actor.has_meta(FLAG):
        actor.remove_meta(FLAG)

func _process(delta: float) -> void:
    advance(delta)
    advance_ambient(delta)
