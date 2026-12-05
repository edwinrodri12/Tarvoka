extends Node3D
## Bounded, visual-only pulse at a confirmed public A08 attack target.
## No projectile path is inferred, no splash damage or new combat state.
const Art=preload("res://scripts/ui/A08BomberV1.gd")
const Terrain=preload("res://scripts/ui/BattleTerrain3D.gd")
const Anchor=preload("res://scripts/ui/A08PayloadAnchor.gd")
const CONTROLLER:String="A08_ImpactoObjetivo"
const PULSE_TIME:float=0.20
# A raised G13 radar can exceed one tile-width in height. Bound the
# measured public geometry to 1.5 tile widths, not a guessed tank size.
const MAX_SURFACE_HEIGHT:float=Terrain.CELL*1.5
const CLEARANCE:float=0.24
var _delay:float=0.0
var _elapsed:float=0.0
var _flash:MeshInstance3D
var _smoke:MeshInstance3D

static func _public(cells:Dictionary,cell:Vector2i) -> bool:
    var tile:Variant=cells.get(cell)
    return tile is Dictionary and bool(tile.get("seen",false)) and bool(tile.get("visible",false))

static func start(scene:Node3D,source_id:String,origin:Vector2i,target:Vector2i,domain:String,primary_time:float,anchor:Dictionary) -> Node3D:
    if not is_instance_valid(scene) or scene.is_queued_for_deletion() or not bool(scene.get_meta("visual_only",false)) or scene.get_meta("viewer",-1)!=0:
        return null
    if scene.has_node(CONTROLLER) or source_id.is_empty() or origin==target or domain not in ["ground","naval"] or not is_finite(primary_time) or primary_time<=0.0 or primary_time>0.60:
        return null
    var cells:Variant=scene.get_meta("public_cells",{})
    if not cells is Dictionary or not _public(cells,origin) or not _public(cells,target):
        return null
    var actor:=scene.get_node_or_null("Unidad3D_"+source_id) as Node3D
    if not Art.has_model(actor) or actor.is_queued_for_deletion() or not actor.visible or actor.get_meta("cell")!=origin or actor.get_meta("faction",-1)!=1 or actor.get_meta("tarvoka_a08_live_action","")!="attack":
        return null
    if not anchor.get("id") is String or anchor["id"].is_empty() or anchor.get("cell")!=target or anchor.get("side")!=0 or anchor.get("viewer")!=0 or not anchor.get("after_hp") is int or anchor["after_hp"]<0:
        return null
    if not (anchor.get("top") is float or anchor.get("top") is int) or not is_finite(float(anchor["top"])):
        return null
    var top:float=float(anchor["top"])
    var target_model:=scene.get_node_or_null("Unidad3D_"+anchor["id"]) as Node3D
    if anchor["after_hp"]>0:
        var current:Dictionary=Anchor.capture(scene,anchor["id"],target,0,0)
        if current.is_empty():
            return null
        top=maxf(top,float(current["top"]))
    elif target_model!=null:
        return null
    var ground:float=Terrain.height_at(cells,target)
    # Keep the whole initial flash above the public mesh. A fixed
    # terrain offset hid it inside tanks; no inferred private position.
    if top<ground-0.25 or top>ground+MAX_SURFACE_HEIGHT:
        return null
    var effect:Node3D=load("res://scripts/ui/A08PayloadImpact3D.gd").new()
    effect.name=CONTROLLER
    effect.set_meta("visual_only",true)
    effect.set_meta("tarvoka_a08_payload_effect",true)
    effect.position=Terrain.world_at(target)+Vector3(0,top+CLEARANCE,0)
    scene.add_child(effect)
    effect.call("_configure",primary_time*0.5)
    return effect

func _configure(delay:float) -> void:
    _delay=delay
    var sphere:=SphereMesh.new()
    sphere.radial_segments=8
    sphere.rings=4
    _flash=_part("Destello",sphere,Color("#FFC16D"),true)
    _smoke=_part("Humo",sphere,Color("#5C5754"),false)
    visible=false
    set_process(true)

func _part(label:String,mesh:SphereMesh,color:Color,unshaded:bool) -> MeshInstance3D:
    var part:=MeshInstance3D.new()
    part.name=label
    part.mesh=mesh
    var material:=StandardMaterial3D.new()
    material.albedo_color=color
    material.roughness=1.0
    if unshaded:
        material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
    part.material_override=material
    part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(part)
    return part

func advance(delta:float) -> void:
    if not is_finite(delta) or delta<0.0 or is_queued_for_deletion():
        return
    _elapsed+=delta
    if _elapsed<_delay:
        return
    var t:float=clampf((_elapsed-_delay)/PULSE_TIME,0.0,1.0)
    if t>=1.0:
        visible=false
        set_process(false)
        queue_free()
        return
    visible=true
    _flash.visible=t<0.55
    _flash.scale=Vector3.ONE*maxf(0.01,0.52*(0.75+1.2*t)*(1.0-t))
    _smoke.visible=t>0.08
    _smoke.position=Vector3.UP*(0.12+0.36*t)
    _smoke.scale=Vector3.ONE*maxf(0.01,0.36*(0.5+t)*(1.0-t))

func _process(delta:float) -> void:
    advance(delta)
