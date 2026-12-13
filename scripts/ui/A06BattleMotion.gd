extends Node
## Cosmetic playback on the rebuilt, public battle scene. No access to rules,
## orders, hidden units, or cargo state. Never plays an attack.
const Art=preload("res://scripts/ui/A06TransportHelicopterV1.gd")
const MOVE_TIME:float=0.85
const AMBIENT_INTERVAL:float=0.125
const FLAG:String="tarvoka_a06_live_action"
var cell_span:float=0.0
var _actor:Node3D
var _origin:Vector3
var _destination:Vector3
var _rotation:Vector3
var _elapsed:float=0.0
var _damaged:Array[Node3D]=[]
var _ambient:float=0.0
var _pending:float=0.0

func _ready()->void:
    for child in get_parent().get_children():
        if child is Node3D and child.has_meta(Art.FLAG) and int(child.get_meta("a06_damage",0)) in [2,3]:
            _damaged.append(child as Node3D)
    _refresh()

func active()->bool:
    return is_instance_valid(_actor) and not _actor.is_queued_for_deletion()

func _refresh()->void:
    set_process(active() or not _damaged.is_empty())

func _public(id:String)->Node3D:
    if id.is_empty() or get_parent()==null:return null
    var actor:=get_parent().find_child("Unidad3D_"+id,false,false) as Node3D
    if not is_instance_valid(actor) or actor.is_queued_for_deletion() or not actor.has_meta(Art.FLAG):return null
    if actor.get_meta("visual_layer","")!="air" or int(actor.get_meta("a06_damage",4))>=4:return null
    return actor

func play(id:String,kind:String,origin:Vector3,heading:Vector2i)->bool:
    if kind!="move" or not origin.is_finite() or heading==Vector2i.ZERO or not is_finite(cell_span) or cell_span<=0.0 or active():return false
    var actor:=_public(id)
    if actor==null:return false
    var cell:Variant=actor.get_meta("cell",null)
    if not cell is Vector2i:return false
    var target:Vector2i=cell
    var start:Vector2i=target-heading
    if not Vector2(origin.x,origin.z).is_equal_approx(Vector2(start)*cell_span):return false
    if not Vector2(actor.position.x,actor.position.z).is_equal_approx(Vector2(target)*cell_span):return false
    if origin.distance_to(actor.position)<0.005:return false
    _actor=actor
    _origin=origin
    _destination=actor.position
    _rotation=actor.rotation
    _elapsed=0.0
    actor.rotation.y=atan2(-float(heading.x),-float(heading.y))
    actor.set_meta(FLAG,"move")
    advance(0.0)
    _refresh()
    return true

func stop()->void:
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
    if active():
        _elapsed=minf(MOVE_TIME,_elapsed+delta)
        var t:float=_elapsed/MOVE_TIME
        _actor.position=_origin.lerp(_destination,smoothstep(0.0,1.0,t))
        Art.pose(_actor,"move",t,int(_actor.get_meta("a06_damage",0)))
        if t>=1.0:stop()
    elif _actor!=null:
        _actor=null
    _pending+=delta
    if _pending>=AMBIENT_INTERVAL:
        _ambient+=_pending
        _pending=0.0
        for i in range(_damaged.size()-1,-1,-1):
            var actor:Node3D=_damaged[i]
            if not is_instance_valid(actor) or actor.is_queued_for_deletion():
                _damaged.remove_at(i)
            elif actor!=_actor:
                Art.animate_damage(actor,_ambient)
    _refresh()

func _process(delta:float)->void:
    advance(delta)
