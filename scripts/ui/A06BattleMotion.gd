extends Node
## Cosmetic playback on the rebuilt, public battle scene. No access to rules,
## orders, hidden units, or cargo state. Never plays an attack.
const Art=preload("res://scripts/ui/A06TransportHelicopterV1.gd")
const SfxLease=preload("res://scripts/audio/SfxNativeLeaseV1.gd")
var _move_sfx:=SfxLease.new()
var _move_sfx_started:bool=false
var _move_sfx_bound:bool=false
var _move_origin_cell:Vector2i=Vector2i(-1,-1)
const MOVE_TIME:float=0.85
const AMBIENT_INTERVAL:float=0.125
const FLAG:String="tarvoka_a06_live_action"
const HIT_TIME:float=0.45
const CRASH_TIME:float=1.45
var _duration:float=MOVE_TIME
var _hits:Dictionary={}
var _wrecks:Array[Dictionary]=[]
var cell_span:float=0.0
var _actor:Node3D
var _origin:Vector3
var _destination:Vector3
var _rotation:Vector3
var _elapsed:float=0.0
var _damaged:Array[Node3D]=[]
var _ambient:float=0.0
var _pending:float=0.0
var _ambient_cursor:int=0
const AMBIENT_BATCH:int=8

func _ready()->void:
    for child in get_parent().get_children():
        if child is Node3D and child.has_meta(Art.FLAG) and int(child.get_meta("a06_damage",0)) in [2,3]:
            _damaged.append(child as Node3D)
    _refresh()

func active()->bool:
    return is_instance_valid(_actor) and _actor.get_parent()==get_parent() and not _actor.is_queued_for_deletion()

func _refresh()->void:
    set_process(active() or not _damaged.is_empty() or not _hits.is_empty() or not _wrecks.is_empty())

func _public(id:String)->Node3D:
    if id.is_empty() or get_parent()==null:return null
    var actor:=get_parent().find_child("Unidad3D_"+id,false,false) as Node3D
    if not is_instance_valid(actor) or actor.is_queued_for_deletion() or not actor.has_meta(Art.FLAG) or actor.get_parent()!=get_parent() or str(actor.name)!="Unidad3D_"+id or not actor.visible:return null
    if actor.get_meta("visual_layer","")!="air" or actor.get_meta("tarvoka_a06_game_role","")!="transport_heli" or actor.get_meta("faction",-1) not in [0,1] or int(actor.get_meta("a06_damage",4))>=4:return null
    if not _visible_cell(actor.get_meta("cell",null)):return null
    return actor

func _visible_cell(cell:Variant)->bool:
    var scene:Node=get_parent()
    if scene==null or not bool(scene.get_meta("visual_only",false)) or scene.get_meta("viewer",-1) not in [0,1] or not cell is Vector2i:return false
    var tile:Dictionary=(scene.get_meta("public_cells",{}) as Dictionary).get(cell,{})
    return tile.get("seen")==true and tile.get("visible")==true

func play_move(id:String,origin:Vector2i,world:Vector3,observed:bool=false)->bool:
    var actor:=_public(id)
    if actor==null or not _visible_cell(origin):return false
    var viewer:int=int(get_parent().get_meta("viewer",-1))
    if actor.get_meta("faction",-1)!=(1-viewer if observed else viewer):return false
    var target:Vector2i=actor.get_meta("cell")
    var step:Vector2i=target-origin
    if observed and absi(step.x)+absi(step.y)!=1:return false
    if not _start_move(id,world,step):return false
    if observed:_duration=0.50
    elif absi(step.x)+absi(step.y)>1:
        # Endpoints are confirmed, not a route. For longer friendly moves
        # show the flight pose at the destination, not an invented transit.
        _origin=_destination
        advance(0.0)
    return true

func play(id:String,kind:String,origin:Vector3,heading:Vector2i)->bool:
    # Legacy caller has no observed-enemy authorization. Route it through
    # the same public origin, faction and long-move checks as all receipts.
    if kind!="move":return false
    var actor:=_public(id)
    if actor==null:return false
    var target:Vector2i=actor.get_meta("cell")
    return play_move(id,target-heading,origin,false)

func _start_move(id:String,origin:Vector3,heading:Vector2i)->bool:
    if not origin.is_finite() or heading==Vector2i.ZERO or not is_finite(cell_span) or cell_span<=0.0 or active():return false
    var actor:=_public(id)
    if actor==null or _hits.has(id):return false
    var cell:Variant=actor.get_meta("cell",null)
    if not cell is Vector2i:return false
    var target:Vector2i=cell
    var start:Vector2i=target-heading
    if not Vector2(origin.x,origin.z).is_equal_approx(Vector2(start)*cell_span):return false
    if not Vector2(actor.position.x,actor.position.z).is_equal_approx(Vector2(target)*cell_span):return false
    if origin.distance_to(actor.position)<0.005:return false
    _actor=actor
    _move_origin_cell=start
    _origin=origin
    _destination=actor.position
    _rotation=actor.rotation
    _elapsed=0.0
    _duration=MOVE_TIME
    actor.rotation.y=atan2(-float(heading.x),-float(heading.y))
    actor.set_meta(FLAG,"move")
    advance(0.0)
    _refresh()
    return true

# Only a confirmed public receipt can bind the board-owned player.
func bind_confirmed_move_sfx(id:String,audio:Node,owner:Control)->void:
    if active() and _elapsed==0.0 and not _move_sfx_bound and _public(id)==_actor and _visible_cell(_move_origin_cell):
        # Never rebind a claimed action after mute or a repeated callback.
        _move_sfx_bound=true
        _move_sfx_started=false
        _move_sfx.bind(audio,owner)

func bind_confirmed_hit_sfx(id:String,audio:Node,owner:Control,cue:String)->void:
    if not _hits.has(id) or cue.is_empty():
        return
    var entry:Dictionary=_hits[id]
    if entry.has("sfx") or float(entry["phase"])!=0.0 or _public(id)!=entry["model"]:
        return
    var lease:=SfxLease.new()
    if lease.bind(audio,owner):
        entry["sfx"]=lease
        entry["cue"]=cue

func bind_confirmed_wreck_sfx(model:Node3D,audio:Node,owner:Control)->void:
    for entry in _wrecks:
        if entry["model"]==model and float(entry["elapsed"])==0.0 and not entry.has("sfx") and is_instance_valid(model) and model.get_parent()==get_parent() and _visible_cell(entry["cell"]):
            var lease:=SfxLease.new()
            if lease.bind(audio,owner):
                entry["sfx"]=lease
            return

func _exit_tree()->void:
    _move_sfx.cancel()
    for entry in _hits.values():
        SfxLease.cancel_record(entry)
    for entry in _wrecks:
        SfxLease.cancel_record(entry)

func stop()->void:
    _move_sfx.cancel()
    _move_sfx_started=false
    _move_sfx_bound=false
    _move_origin_cell=Vector2i(-1,-1)
    if active():
        _actor.position=_destination
        _actor.rotation=_rotation
        Art.pose(_actor,"idle",0.0,int(_actor.get_meta("a06_damage",0)))
        if _actor.has_meta(FLAG):_actor.remove_meta(FLAG)
    _actor=null
    _elapsed=0.0
    _refresh()

func advance(delta:float)->void:
    if not is_finite(delta) or delta<0.0:return
    # Both endpoints belong to the already confirmed public movement.
    # Losing the origin must not leave a rotor playing along a hidden route.
    if active() and (_public(str(_actor.name).trim_prefix("Unidad3D_"))!=_actor or not _visible_cell(_move_origin_cell)):
        stop()
    if active():
        _elapsed=minf(_duration,_elapsed+delta)
        var t:float=_elapsed/_duration
        _actor.position=_origin.lerp(_destination,smoothstep(0.0,1.0,t))
        Art.pose(_actor,"move",t,int(_actor.get_meta("a06_damage",0)))
        if _move_sfx_bound:
            if not _move_sfx_started and t>0.0 and t<1.0:
                _move_sfx_started=true
                _move_sfx.loop("rotor_heavy",-20.0,_duration-_elapsed)
            _move_sfx.live()
        if t>=1.0:stop()
    elif _actor!=null:
        _move_sfx.cancel()
        _move_sfx_started=false
        _move_sfx_bound=false
        _move_origin_cell=Vector2i(-1,-1)
        _actor=null
    for id in _hits.keys():
        var entry:Dictionary=_hits[id]
        var target:=_public(id)
        if target==null or target!=entry["model"]:
            SfxLease.cancel_record(entry)
            _hits.erase(id)
            continue
        var phase:float=minf(1.0,float(entry["phase"])+delta/HIT_TIME)
        if not entry["shown"] and phase>=0.75:phase=0.35
        if phase>0.10 and phase<0.75:entry["shown"]=true
        entry["phase"]=phase
        Art.pose(target,"impact",phase,int(target.get_meta("a06_damage",0)))
        var flash:=target.get_node("Airframe/Effects/Impact") as Node3D
        flash.scale=Vector3.ONE*(1.0+0.65*sin(PI*phase)) if entry["kind"]=="explosive" else Vector3.ONE
        if entry.has("sfx") and phase>0.10 and phase<0.75 and flash.is_visible_in_tree():
            entry["sfx"].once_at(phase,0.1001,str(entry["cue"]),-13.0)
        if phase>=1.0:
            flash.scale=Vector3.ONE
            Art.pose(target,"idle",0.0,int(target.get_meta("a06_damage",0)))
            SfxLease.cancel_record(entry)
            _hits.erase(id)
    for i in range(_wrecks.size()-1,-1,-1):
        var entry:Dictionary=_wrecks[i]
        var wreck:Node3D=entry["model"]
        if not is_instance_valid(wreck) or wreck.get_parent()!=get_parent():
            SfxLease.cancel_record(entry)
            _wrecks.remove_at(i)
            continue
        if not _visible_cell(entry["cell"]):
            SfxLease.cancel_record(entry)
            wreck.queue_free()
            _wrecks.remove_at(i)
            continue
        var elapsed:float=minf(CRASH_TIME,float(entry["elapsed"])+delta)
        if entry["elapsed"]==0.0 and elapsed>=CRASH_TIME:elapsed=CRASH_TIME*0.5
        entry["elapsed"]=elapsed
        var phase:float=elapsed/CRASH_TIME
        wreck.position=entry["start"]+Vector3(0,-2.30*smoothstep(0.0,1.0,phase),0)
        Art.pose(wreck,"destroy",phase,4)
        if entry.has("sfx"):
            entry["sfx"].fire_if_visible(wreck,NodePath("Airframe/Effects/Fire"),maxf(0.0,CRASH_TIME-elapsed))
            entry["sfx"].once_at(phase,1.0,"airframe_crash",-15.0)
        if phase>=1.0:
            SfxLease.cancel_record(entry)
            wreck.queue_free()
            _wrecks.remove_at(i)
    _pending+=delta
    if _pending>=AMBIENT_INTERVAL:
        _ambient=fposmod(_ambient+fposmod(_pending,2.0),2.0)
        _pending=0.0
        # Rotate a bounded set of public damage actors on mobile; never
        # spend time on hidden or detached actors after a scene change.
        for i in range(mini(AMBIENT_BATCH,_damaged.size())):
            if _damaged.is_empty():break
            _ambient_cursor=posmod(_ambient_cursor,_damaged.size())
            var actor:Node3D=_damaged[_ambient_cursor]
            if not is_instance_valid(actor) or _public(str(actor.name).trim_prefix("Unidad3D_"))!=actor:
                _damaged.remove_at(_ambient_cursor)
                continue
            if actor!=_actor and not _hits.has(str(actor.name).trim_prefix("Unidad3D_")):
                Art.animate_damage(actor,_ambient)
            _ambient_cursor+=1
    _refresh()

func _process(delta:float)->void:
    advance(delta)

func play_hit(id:String,kind:String)->bool:
    var actor:=_public(id)
    if kind not in ["bullet","explosive"] or actor==null or actor==_actor or _hits.has(id) or _hits.size()>=4:return false
    _hits[id]={"model":actor,"phase":0.0,"shown":false,"kind":kind}
    _refresh()
    return true

func take_defeated(id:String,after:Dictionary)->Dictionary:
    var actor:=_public(id)
    if actor==null or not after.get("units") is Array:return {}
    var cell:Vector2i=actor.get_meta("cell")
    var faction:int=int(actor.get_meta("faction"))
    var matches:int=0
    for unit in after["units"]:
        if not unit is Dictionary:return {}
        if unit.get("id")!=id:continue
        matches+=1
        if unit.get("role")!="transport_heli" or not unit.get("hp") is int or unit["hp"]!=0 or unit.get("pos")!=cell or unit.get("faction")!=faction:return {}
    if matches!=1:return {}
    if actor==_actor:stop()
    if _hits.has(id):
        SfxLease.cancel_record(_hits[id])
    _hits.erase(id)
    _damaged.erase(actor)
    get_parent().remove_child(actor)
    actor.name="EfectoCaidaA06_"+id
    for key in ["cell","selected","faction","visual_layer","tarvoka_a06_game_role","tarvoka_a06_visual_faction",FLAG]:
        if actor.has_meta(key):actor.remove_meta(key)
    actor.set_meta("a06_wreck_visual",true)
    Art.pose(actor,"destroy",0.0,4)
    _refresh()
    return {"model":actor,"id":id,"cell":cell,"viewer":get_parent().get_meta("viewer"),"defeated_faction":faction,"elapsed":0.0,"start":actor.position}

func adopt_wreck(entry:Dictionary)->bool:
    var wreck:Variant=entry.get("model")
    if not is_instance_valid(wreck) or not wreck is Node3D or wreck.get_parent()!=null or wreck.is_queued_for_deletion() or _wrecks.size()>=2:return false
    if entry.get("viewer")!=get_parent().get_meta("viewer",-1) or entry.get("defeated_faction") not in [0,1] or not _visible_cell(entry.get("cell")) or not entry.get("id") is String:return false
    var id:String=entry["id"]
    if id.is_empty() or str(wreck.name)!="EfectoCaidaA06_"+id or wreck.get_meta("a06_wreck_visual")!=true or wreck.get_meta("a06_damage")!=4:return false
    for key in ["cell","selected","faction","visual_layer","tarvoka_a06_game_role"]:
        if wreck.has_meta(key):return false
    if get_parent().find_child("Unidad3D_"+id,false,false)!=null or get_parent().find_child(str(wreck.name),false,false)!=null:return false
    var start:Variant=entry.get("start")
    var elapsed:Variant=entry.get("elapsed")
    if not start is Vector3 or not start.is_finite() or not (elapsed is float or elapsed is int) or not is_finite(float(elapsed)) or elapsed<0.0 or elapsed>=CRASH_TIME:return false
    if not Vector2(start.x,start.z).is_equal_approx(Vector2(entry["cell"])*cell_span):return false
    if not wreck.position.is_equal_approx(start+Vector3(0,-2.30*smoothstep(0.0,1.0,float(elapsed)/CRASH_TIME),0)):return false
    get_parent().add_child(wreck)
    _wrecks.append(entry.duplicate())
    _refresh()
    return true

func take_wrecks_for_refresh()->Array[Dictionary]:
    var result:Array[Dictionary]=[]
    for entry in _wrecks:
        var wreck:Node3D=entry["model"]
        if not is_instance_valid(wreck) or wreck.get_parent()!=get_parent():
            SfxLease.cancel_record(entry)
            continue
        get_parent().remove_child(wreck)
        if _visible_cell(entry["cell"]):result.append(entry.duplicate())
        else:
            SfxLease.cancel_record(entry)
            wreck.free()
    _wrecks.clear()
    _refresh()
    return result
