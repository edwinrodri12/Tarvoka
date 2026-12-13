extends Node
class_name TarvokaM03BattleMotionV1

# Cosmetic playback only. The order coordinator must supply confirmed receipts.
# Never reads the board, queries private actors or modifies gameplay dictionaries.
const Art=preload("res://scripts/ui/M03CorvetteV1.gd")
const MOVE_TIME:=0.85
const SfxLease=preload("res://scripts/audio/SfxNativeLeaseV1.gd")
const ATTACK_TIME:=0.70
const HIT_TIME:=0.65
const SINK_TIME:=1.7
const MAX_ACTIVE:=4
const MAX_WRECKS:=2
const AMBIENT_INTERVAL:=0.125
const AMBIENT_BATCH:=8
var cell_span:float=0.0
var _moves:Dictionary={}
var _attacks:Dictionary={}
var _hits:Dictionary={}
var _wrecks:Array[Dictionary]=[]
var _ambient:Array[Node3D]=[]
var _ambient_elapsed:float=0.0
var _ambient_cursor:int=0
var _clock:float=0.0

func _ready()->void:
    var scene:Node=get_parent()
    if scene!=null:
        for child in scene.get_children():
            if child is Node3D and _public(child as Node3D) and int(child.get_meta("m03_damage",0))>=2:
                _ambient.append(child as Node3D)
    _refresh()

func _visible_water(cell:Variant)->bool:
    var scene:Node=get_parent()
    if scene==null or not bool(scene.get_meta("visual_only",false)) or scene.get_meta("viewer",-1) not in [0,1] or not cell is Vector2i:
        return false
    var cells:Dictionary=scene.get_meta("public_cells",{})
    var tile:Dictionary=cells.get(cell,{})
    return tile.get("kind")=="water" and tile.get("seen")==true and tile.get("visible")==true

func _public(model:Variant)->bool:
    var scene:Node=get_parent()
    if scene==null or not is_instance_valid(model) or not model is Node3D or model.is_queued_for_deletion() or model.get_parent()!=scene or not model.visible or model.get_meta("faction",-1) not in [0,1]:
        return false
    var stage:Variant=model.get_meta("m03_damage",-1)
    return str(model.name).begins_with("Unidad3D_") and model.has_meta("m03_art_revision") and model.get_meta("tarvoka_m03_game_role","")=="corvette" and model.has_node("Buque/TorreProa/DestelloProa") and stage is int and stage>=0 and stage<4 and _visible_water(model.get_meta("cell",null))

func _model(id:String)->Node3D:
    if id.is_empty() or get_parent()==null:
        return null
    var n:=get_parent().find_child("Unidad3D_"+id,false,false) as Node3D
    # find_child uses wildcard matching; require the exact public ID.
    return n if _public(n) and str(n.name)=="Unidad3D_"+id else null

func _refresh()->void:
    set_process(not _moves.is_empty() or not _attacks.is_empty() or not _hits.is_empty() or not _wrecks.is_empty() or not _ambient.is_empty())

func play_move(id:String,origin:Vector2i,from_position:Vector3,observed_enemy:bool=false)->bool:
    var model:Node3D=_model(id)
    if model==null or not is_finite(cell_span) or cell_span<=0.0 or not from_position.is_finite() or _moves.size()>=MAX_ACTIVE or _moves.has(id) or _attacks.has(id) or _hits.has(id):
        return false
    var viewer:int=int(get_parent().get_meta("viewer",-1))
    if viewer not in [0,1] or model.get_meta("faction",-1)!=(1-viewer if observed_enemy else viewer):
        return false
    var target:Vector2i=model.get_meta("cell")
    var step:Vector2i=target-origin
    if step==Vector2i.ZERO or not _visible_water(origin):
        return false
    var adjacent:bool=absi(step.x)+absi(step.y)==1
    var end:Vector3=model.position
    var expected:Vector3=end-Vector3(float(step.x)*cell_span,0,float(step.y)*cell_span)
    var translate:bool=adjacent and expected.is_equal_approx(from_position)
    # Never invent a traversed route; only the friendly ship may sail in
    # place for a confirmed long move whose path is not known.
    if not expected.is_equal_approx(from_position) or (observed_enemy and not translate):
        return false
    _moves[id]={"model":model,"start":expected if translate else end,"end":end,"yaw":model.rotation.y,"elapsed":0.0}
    model.position=_moves[id]["start"]
    model.rotation.y=atan2(-float(step.x),-float(step.y))
    Art.pose(model,"move",0.0)
    _refresh()
    return true

func play_attack(id:String)->bool:
    var model:Node3D=_model(id)
    if model==null or _moves.has(id) or _attacks.has(id) or _attacks.size()>=MAX_ACTIVE:
        return false
    _attacks[id]={"model":model,"phase":0.0,"shown":false}
    Art.pose(model,"attack",0.0)
    _refresh()
    return true

func play_hit(id:String,kind:String)->bool:
    var model:Node3D=_model(id)
    if model==null or kind not in ["bullet","explosive"] or _moves.has(id) or _hits.has(id) or _hits.size()>=MAX_ACTIVE:
        return false
    _hits[id]={"model":model,"kind":kind,"phase":0.0,"shown":false}
    Art.pose_impact(model,kind,0.0)
    _refresh()
    return true

func bind_confirmed_sfx(id: String,kind: String,audio: Node,owner: Control) -> void:
    var entries: Dictionary=_moves if kind=="move" else _attacks
    if kind not in ["move","attack"] or not entries.has(id) or entries[id].has("sfx"):
        return
    var lease:=SfxLease.new()
    if not lease.bind(audio,owner):
        return
    entries[id]["sfx"]=lease
    if kind=="move":
        lease.loop("ship_heavy",-20.0,MOVE_TIME)

func bind_confirmed_hit_sfx(id: String,audio: Node,owner: Control,cue: String) -> void:
    if not _hits.has(id) or _hits[id].has("sfx") or bool(_hits[id]["shown"]):
        return
    var lease:=SfxLease.new()
    if lease.bind(audio,owner):
        _hits[id]["sfx"]=lease
        _hits[id]["cue"]=cue

func _cancel_sfx(entry: Dictionary) -> void:
    if entry.has("sfx"):
        entry["sfx"].cancel()

func _owned(model:Variant)->bool:
    return is_instance_valid(model) and model is Node3D and model.get_parent()==get_parent() and not model.is_queued_for_deletion()

func _stop_model(id:String)->void:
    if _moves.has(id):
        var move:Dictionary=_moves[id]
        _cancel_sfx(move)
        if _owned(move["model"]):
            var model:Node3D=move["model"]
            model.position=move["end"]
            model.rotation.y=move["yaw"]
            Art.pose(model,"idle",0.0)
        _moves.erase(id)
    if _attacks.has(id):
        _cancel_sfx(_attacks[id])
        var model:Variant=_attacks[id]["model"]
        if _owned(model):
            Art.pose(model,"idle",0.0)
        _attacks.erase(id)
    if _hits.has(id):
        var entry:Dictionary=_hits[id]
        _cancel_sfx(entry)
        if _owned(entry["model"]):
            Art.pose_impact(entry["model"],entry["kind"],1.0)
        _hits.erase(id)

func take_defeated(id:String,after:Dictionary)->Dictionary:
    var model:Node3D=_model(id)
    if model==null or not after.get("units") is Array:
        return {}
    var viewer:int=int(get_parent().get_meta("viewer",-1))
    var cell:Vector2i=model.get_meta("cell")
    if viewer not in [0,1]:
        return {}
    var matches:int=0
    for unit in after["units"]:
        if not unit is Dictionary:
            return {}
        if unit.get("id")!=id:
            continue
        matches+=1
        if unit.get("role")!="corvette" or not unit.get("hp") is int or unit["hp"]!=0 or unit.get("pos")!=cell or unit.get("faction")!=model.get_meta("faction"):
            return {}
    if matches!=1:
        return {}
    var defeated_faction:int=int(model.get_meta("faction",-1))
    _stop_model(id)
    _ambient.erase(model)
    get_parent().remove_child(model)
    model.name="EfectoHundimientoM03_"+id
    for key in ["cell","selected","faction","visual_layer","tarvoka_m03_game_role","tarvoka_m03_visual_faction"]:
        if model.has_meta(key):
            model.remove_meta(key)
    model.set_meta("m03_wreck_visual",true)
    Art.set_damage(model,4,0.0)
    _refresh()
    return {"model":model,"id":id,"cell":cell,"viewer":viewer,"defeated_faction":defeated_faction,"elapsed":0.0}

static func _sink_pose(elapsed:float)->float:
    # Preserve a visible listing phase before the water swallows the
    # tactical model. The art and confirmed defeat timing stay unchanged.
    return pow(clampf(elapsed/SINK_TIME,0.0,1.0),1.5)

func adopt_wreck(entry:Dictionary)->bool:
    var wreck:Variant=entry.get("model")
    var scene:Node=get_parent()
    if scene==null or not is_instance_valid(wreck) or not wreck is Node3D or wreck.get_parent()!=null or wreck.is_queued_for_deletion() or _wrecks.size()>=MAX_WRECKS:
        return false
    var viewer:int=int(scene.get_meta("viewer",-1))
    if viewer not in [0,1] or entry.get("viewer")!=viewer or entry.get("defeated_faction") not in [0,1] or not _visible_water(entry.get("cell")) or not entry.get("id") is String:
        return false
    var id:String=entry["id"]
    var cell:Vector2i=entry["cell"]
    if id.is_empty() or str(wreck.name)!="EfectoHundimientoM03_"+id or wreck.get_meta("m03_wreck_visual",false)!=true or wreck.get_meta("m03_damage",-1)!=4:
        return false
    if scene.find_child("Unidad3D_"+id,false,false)!=null or scene.find_child(str(wreck.name),false,false)!=null:
        return false
    for key in ["cell","selected","faction","visual_layer","tarvoka_m03_game_role"]:
        if wreck.has_meta(key):
            return false
    if not is_finite(cell_span) or cell_span<=0.0 or not wreck.position.is_finite() or not Vector2(wreck.position.x,wreck.position.z).is_equal_approx(Vector2(cell)*cell_span):
        return false
    if not (entry.get("elapsed") is float or entry.get("elapsed") is int):
        return false
    var elapsed:float=float(entry["elapsed"])
    if not is_finite(elapsed) or elapsed<0.0 or elapsed>=SINK_TIME or not wreck.has_node("Buque"):
        return false
    var ship:Node3D=wreck.get_node("Buque") as Node3D
    if not is_equal_approx(ship.position.y,-2.1*smoothstep(0.0,1.0,_sink_pose(elapsed))):
        return false
    scene.add_child(wreck)
    _wrecks.append(entry.duplicate())
    _refresh()
    return true

func bind_confirmed_wreck_sfx(model: Node3D,audio: Node,owner: Control) -> void:
    for entry in _wrecks:
        if entry.get("model")==model and not entry.has("sfx_wreck"):
            var lease:=SfxLease.new()
            if lease.bind(audio,owner):
                entry["sfx_wreck"]=lease
            return

func take_wrecks_for_refresh()->Array[Dictionary]:
    var result:Array[Dictionary]=[]
    for entry in _wrecks:
        var wreck:Variant=entry.get("model")
        if not _owned(wreck):
            continue
        get_parent().remove_child(wreck)
        if _visible_water(entry.get("cell")):
            result.append(entry.duplicate())
        else:
            wreck.queue_free()
    _wrecks.clear()
    _refresh()
    return result

# The host can retire this driver without retiring its public scene.
func cancel_all()->void:
    var ids:Dictionary={}
    for entries in [_moves,_attacks,_hits]:
        for id in entries:
            ids[id]=true
    for id in ids:
        _stop_model(id)
    for entry in _wrecks:
        var wreck:Variant=entry.get("model")
        if _owned(wreck):
            wreck.queue_free()
    _wrecks.clear()
    _ambient.clear()
    _ambient_cursor=0
    _refresh()

func _exit_tree()->void:
    cancel_all()

func _process(delta:float)->void:
    if not is_finite(delta) or delta<=0.0:
        return
    _clock=fposmod(_clock+fposmod(delta,2.4),2.4)
    for id in _moves.keys():
        var e:Dictionary=_moves[id]
        if not _public(e["model"]):
            _stop_model(id)
            continue
        var elapsed:float=minf(MOVE_TIME,float(e["elapsed"])+delta)
        # A slow first render must not erase the entire visible journey.
        if float(e["elapsed"])==0.0 and elapsed>=MOVE_TIME:
            elapsed=MOVE_TIME*0.5
        e["elapsed"]=elapsed
        var phase:float=elapsed/MOVE_TIME
        var model:Node3D=e["model"]
        model.position=e["start"].lerp(e["end"],smoothstep(0.0,1.0,phase))
        Art.pose(model,"move",phase)
        if e.has("sfx"):
            e["sfx"].live()
        if phase>=1.0:
            _stop_model(id)
    for id in _attacks.keys():
        var e:Dictionary=_attacks[id]
        if not _public(e["model"]):
            _stop_model(id)
            continue
        var phase:float=minf(1.0,float(e["phase"])+delta/ATTACK_TIME)
        if not e["shown"] and phase>=0.42:
            phase=0.25
        if phase>0.12 and phase<0.42:
            if not e["shown"] and e.has("sfx"):
                e["sfx"].cue("naval_cannon",-10.0)
            e["shown"]=true
        e["phase"]=phase
        Art.pose(e["model"],"attack",phase)
        if phase>=1.0:
            Art.pose(e["model"],"idle",0.0)
            _cancel_sfx(e)
            _attacks.erase(id)
    for id in _hits.keys():
        var e:Dictionary=_hits[id]
        if not _public(e["model"]):
            _stop_model(id)
            continue
        var end:float=0.35 if e["kind"]=="bullet" else 1.0
        var phase:float=minf(1.0,float(e["phase"])+delta/HIT_TIME)
        if not e["shown"] and phase>=end:
            phase=0.10 if e["kind"]=="bullet" else 0.25
        if phase>0.05 and phase<end:
            if not e["shown"] and e.has("sfx"):
                e["sfx"].cue(str(e["cue"]),-12.0)
            e["shown"]=true
        e["phase"]=phase
        Art.pose_impact(e["model"],e["kind"],phase)
        if bool(e["shown"]) and e.has("sfx") and phase<end:
            e["sfx"].fire_if_visible(e["model"],NodePath("Buque/Dano/Fuego"),HIT_TIME*(end-phase))
        if phase>=end:
            Art.pose_impact(e["model"],e["kind"],1.0)
            _cancel_sfx(e)
            _hits.erase(id)
    for i in range(_wrecks.size()-1,-1,-1):
        var e:Dictionary=_wrecks[i]
        var wreck:Variant=e["model"]
        if not _owned(wreck):
            _wrecks.remove_at(i)
            continue
        if not _visible_water(e["cell"]):
            wreck.queue_free()
            _wrecks.remove_at(i)
            continue
        var elapsed:float=minf(SINK_TIME,float(e["elapsed"])+delta)
        if float(e["elapsed"])==0.0 and elapsed>=SINK_TIME:
            elapsed=SINK_TIME*0.5
        e["elapsed"]=elapsed
        Art.set_damage(wreck,4,_sink_pose(elapsed))
        if e.has("sfx_wreck"):
            e["sfx_wreck"].once_at(elapsed/SINK_TIME,0.24,"sinking_hull",-15.0)
        if elapsed>=SINK_TIME:
            wreck.queue_free()
            _wrecks.remove_at(i)
    _ambient_elapsed=minf(AMBIENT_INTERVAL,_ambient_elapsed+delta)
    if _ambient_elapsed>=AMBIENT_INTERVAL:
        _ambient_elapsed=0.0
        for i in range(mini(AMBIENT_BATCH,_ambient.size())):
            if _ambient.is_empty():
                break
            _ambient_cursor=posmod(_ambient_cursor,_ambient.size())
            var model:Variant=_ambient[_ambient_cursor]
            if not _public(model):
                _ambient.remove_at(_ambient_cursor)
                continue
            Art.animate_damage(model,_clock/2.4)
            _ambient_cursor+=1
    _refresh()
