extends Node
## M02 visual playback; does not own or mutate battle state.
const Art = preload("res://scripts/ui/M02MissileBoatV1.gd")
const FLAG := "m02_battle_action"
const WRECK := "m02_battle_wreck"
const MAX_ACTIONS := 3
const MAX_WRECKS := 2
var _effects: Array[Dictionary] = []
var cell_span: float = 2.40

func _ready() -> void:
    set_process(false)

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

static func capture(scene: Node3D, prior: Dictionary, order: Dictionary, viewer: int) -> Dictionary:
    var result: Dictionary = {}
    if not is_instance_valid(scene) or int(scene.get_meta("viewer",-1))!=viewer:
        return result
    var kind := str(order.get("kind",""))
    if kind not in ["move","attack"]:
        return result
    var ids := [str(order.get("unit_id",""))]
    if kind=="attack":
        ids.append(str(order.get("target_id","")))
    var participants: Dictionary = {}
    for unit in prior.get("units",[]):
        if not unit is Dictionary or str(unit.get("role",""))!="missile_boat":
            continue
        var id := str(unit.get("id",""))
        if id not in ids or int(unit.get("hp",0))<=0:
            continue
        var actor := public_actor(scene,id)
        if actor==null or actor.get_meta("cell",null)!=unit.get("pos") or int(actor.get_meta("faction",-1))!=int(unit.get("faction",-2)):
            continue
        if id==ids[0] and int(unit.get("faction",-1))!=viewer:
            continue
        participants[id]={"actor":actor,"hp":int(unit["hp"]),"cell":unit["pos"],"faction":int(unit["faction"])}
    if not participants.is_empty():
        result={"kind":kind,"command":ids[0],"target":order.get("cell"),"viewer":viewer,"participants":participants}
    return result

# Called only after the original order confirmation returns committed.
# Dead actors are detached before the old public scene is destroyed.
static func collect(captured: Dictionary, after: Dictionary, scene: Node3D) -> Dictionary:
    var result: Dictionary = {"actions":[],"wrecks":[]}
    if captured.is_empty() or not is_instance_valid(scene) or int(scene.get_meta("viewer",-1))!=int(captured.get("viewer",-2)):
        return result
    for unit in after.get("units",[]):
        if not unit is Dictionary or str(unit.get("role",""))!="missile_boat":
            continue
        var id := str(unit.get("id",""))
        var old: Dictionary = captured["participants"].get(id,{})
        if old.is_empty() or int(unit.get("faction",-2))!=int(old["faction"]):
            continue
        var actor := public_actor(scene,id)
        if actor==null or actor!=old["actor"]:
            continue
        var hp := int(unit.get("hp",-1))
        var cell: Variant = unit.get("pos")
        if hp==0 and captured["kind"]=="attack" and cell==old["cell"] and hp<int(old["hp"]):
            scene.remove_child(actor)
            result["wrecks"].append({"actor":actor,"cell":cell,"viewer":captured["viewer"],"unit_id":id,"faction":old["faction"]})
            continue
        if hp<=0:
            continue
        if captured["kind"]=="move" and id==captured["command"] and cell==captured["target"] and cell is Vector2i:
            var origin: Vector2i = old["cell"]
            var heading: Vector2i = cell-origin
            var cells: Dictionary = scene.get_meta("public_cells",{})
            var translate: bool = absi(heading.x)+absi(heading.y)==1
            for p in [origin,cell]:
                translate = translate and public_cell(scene,p) and str(cells.get(p,{}).get("kind",""))=="water"
            result["actions"].append({"id":id,"kind":"move","cell":cell,"faction":old["faction"],"origin":origin,"heading":heading,"translate":translate})
        elif captured["kind"]=="attack" and cell==old["cell"]:
            if id==captured["command"]:
                result["actions"].append({"id":id,"kind":"attack","cell":cell,"faction":old["faction"]})
            if hp<int(old["hp"]):
                result["actions"].append({"id":id,"kind":"impact","cell":cell,"faction":old["faction"]})
    return result

func play(action: Dictionary) -> bool:
    var scene := get_parent() as Node3D
    var actor := public_actor(scene,str(action.get("id","")))
    var kind := str(action.get("kind",""))
    if actor==null or _count(false)>=MAX_ACTIONS or kind not in ["move","attack","impact"]:
        return false
    if actor.get_meta("cell",null)!=action.get("cell") or int(actor.get_meta("faction",-1))!=int(action.get("faction",-2)):
        return false
    if kind!="impact" and int(actor.get_meta("faction",-1))!=int(scene.get_meta("viewer",-2)):
        return false
    for existing in _effects:
        if existing["actor"]==actor and existing["kind"]==kind:
            return false
    var stage := int(actor.get_meta("m02_damage",4))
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
    if scene.has_node(NodePath("EfectoHundimientoM02_"+id)):
        return false
    actor.name="EfectoHundimientoM02_"+id
    for key in ["cell","faction","selected","visual_layer",FLAG]:
        if actor.has_meta(key):
            actor.remove_meta(key)
    actor.set_meta(WRECK,true)
    scene.add_child(actor)
    Art.pose(actor,"sink",0.0,4)
    _effects.append({"actor":actor,"kind":"sink","stage":4,"elapsed":0.0,"duration":1.75,"cell":entry["cell"],"shown":false,"unit_id":id,"faction":entry["faction"],"viewer":entry["viewer"]})
    set_process(true)
    return true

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
        valid=str(unit.get("role",""))=="missile_boat" and unit.get("hp")==0 and unit.get("pos")==entry.get("cell") and unit.get("faction")==entry.get("faction")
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
            continue
        var actor := reference as Node3D
        if actor==null or actor.is_queued_for_deletion() or actor.get_parent()!=scene:
            continue
        if prior.get("terrain")!=current.get("terrain") or not _defeated(prior,entry) or not _defeated(current,entry) or not public_cell(scene,entry.get("cell")):
            actor.queue_free()
            continue
        scene.remove_child(actor)
        carried.append(entry)
    _effects=kept
    set_process(not _effects.is_empty())
    return carried

func resume_wreck(entry: Dictionary) -> bool:
    var scene := get_parent() as Node3D
    var reference: Variant=entry.get("actor")
    if not is_instance_valid(reference) or not is_instance_valid(scene) or _count(true)>=MAX_WRECKS:
        return false
    var actor := reference as Node3D
    var elapsed := float(entry.get("elapsed",-1.0))
    var id := str(entry.get("unit_id",""))
    if not Art.has_model(actor) or actor.is_queued_for_deletion() or actor.get_parent()!=null or not bool(actor.get_meta(WRECK,false)) or int(actor.get_meta("m02_damage",0))!=4:
        return false
    if id.is_empty() or str(actor.name)!="EfectoHundimientoM02_"+id or scene.has_node(NodePath(str(actor.name))) or scene.has_node(NodePath("Unidad3D_"+id)):
        return false
    if not is_finite(elapsed) or elapsed<0.0 or elapsed>=1.75 or int(scene.get_meta("viewer",-1))!=int(entry.get("viewer",-2)) or not public_cell(scene,entry.get("cell")):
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
            continue
        var actor := reference as Node3D
        if actor.is_queued_for_deletion() or actor.get_parent()!=scene:
            continue
        var kind: String = entry["kind"]
        var id := actor.get_instance_id()
        if busy.has(id):
            next.append(entry)
            continue
        busy[id]=true
        var cell: Variant = entry.get("cell") if kind=="sink" else actor.get_meta("cell",null)
        if not public_cell(scene,cell):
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
        actor.set_meta(FLAG,kind)
        Art.pose(actor,kind,phase,int(entry["stage"]))
        if phase>=1.0:
            if kind=="sink":
                scene.remove_child(actor)
                actor.queue_free()
            else:
                _restore(actor,entry)
        else:
            next.append(entry)
    _effects=next
    set_process(not _effects.is_empty())

func _restore(actor: Node3D, entry: Dictionary) -> void:
    actor.position=entry["end"]
    actor.rotation.y=entry["yaw"]
    Art.pose(actor,"idle",0.0,int(actor.get_meta("m02_damage",entry["stage"])))
    if actor.has_meta(FLAG):
        actor.remove_meta(FLAG)

func _process(delta: float) -> void:
    advance(delta)
