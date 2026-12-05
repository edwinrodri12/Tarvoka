extends SceneTree
const Anchor=preload("res://scripts/ui/A08PayloadAnchor.gd")
const Art=preload("res://scripts/ui/A08BomberV1.gd")
const Terrain=preload("res://scripts/ui/BattleTerrain3D.gd")
const Payload=preload("res://scripts/ui/A08PayloadImpact3D.gd")
const FxArt=preload("res://scripts/ui/A08PayloadFxArt.gd")
var failures:int=0
var checks:int=0

func _initialize() -> void:
    call_deferred("_run")

func check(ok:bool,label:String) -> void:
    checks+=1
    if not ok:
        failures+=1
        push_error("A08 anchor: "+label)

func box(parent:Node3D,at:Vector3,dimensions:Vector3) -> MeshInstance3D:
    var part:=MeshInstance3D.new()
    var mesh:=BoxMesh.new()
    mesh.size=dimensions
    part.mesh=mesh
    parent.add_child(part)
    part.position=at
    return part

func _check_fx_mesh(mesh:ArrayMesh,triangles:int,label:String) -> void:
    check(mesh!=null and mesh.get_surface_count()==1,"one surface "+label)
    if mesh==null or mesh.get_surface_count()!=1:
        return
    var data:Array=mesh.surface_get_arrays(0)
    var vertices:PackedVector3Array=data[Mesh.ARRAY_VERTEX]
    var normals:PackedVector3Array=data[Mesh.ARRAY_NORMAL]
    var colors:PackedColorArray=data[Mesh.ARRAY_COLOR]
    check(vertices.size()==triangles*3 and normals.size()==vertices.size() and colors.size()==vertices.size(),"bounded complete vertex attributes "+label)
    var edges:Dictionary={}
    var valid:bool=true
    var palette:Dictionary={}
    for i in range(0,vertices.size(),3):
        var a:Vector3=vertices[i]
        var b:Vector3=vertices[i+1]
        var c:Vector3=vertices[i+2]
        var cross:Vector3=(b-a).cross(c-a)
        valid=valid and a.is_finite() and b.is_finite() and c.is_finite() and cross.length_squared()>0.0000001 and cross.dot(normals[i])<0.0
        palette[colors[i]]=true
        for pair in [[a,b],[b,c],[c,a]]:
            var u:Vector3i=Vector3i((pair[0]*100000.0).round())
            var v:Vector3i=Vector3i((pair[1]*100000.0).round())
            var left:String=str(u)
            var right:String=str(v)
            var key:String=left+"|"+right if left<right else right+"|"+left
            edges[key]=int(edges.get(key,0))+1
    check(valid,"finite nondegenerate clockwise faces "+label)
    check(palette.size()>=3,"faceted vertex palette "+label)
    var closed:bool=true
    for count in edges.values():
        closed=closed and count==2
    check(closed,"closed mesh edges "+label)
    check(mesh.get_aabb().size.x<=1.25 and mesh.get_aabb().size.y<=1.0 and mesh.get_aabb().size.z<=1.25,"bounded physical envelope "+label)

func _run() -> void:
    _check_fx_mesh(FxArt.flash_mesh(),72,"flash")
    _check_fx_mesh(FxArt.smoke_mesh(),96,"smoke")
    check(is_same(FxArt.flash_mesh(),FxArt.flash_mesh()) and is_same(FxArt.smoke_mesh(),FxArt.smoke_mesh()),"shared immutable geometry")
    check(is_same(FxArt.material(true),FxArt.material(true)) and is_same(FxArt.material(false),FxArt.material(false)),"shared materials")
    check(FxArt.material(true).vertex_color_use_as_albedo and FxArt.material(false).vertex_color_use_as_albedo,"vertex palettes enabled")
    var origin:=Vector2i(3,3)
    var target:=Vector2i(2,3)
    var cells:Dictionary={}
    for cell in [origin,target]:
        cells[cell]={"seen":true,"visible":true,"kind":"plain"}
    var scene:=Node3D.new()
    root.add_child(scene)
    scene.position=Vector3(1,0.5,2)
    scene.set_meta("visual_only",true)
    scene.set_meta("viewer",0)
    scene.set_meta("public_cells",cells)
    var actor:Node3D=Art.build(1,6)
    actor.name="Unidad3D_bomber"
    actor.set_meta("faction",1)
    actor.set_meta("cell",origin)
    actor.set_meta("visual_layer","air")
    actor.set_meta("tarvoka_a08_live_action","attack")
    scene.add_child(actor)
    actor.position=Terrain.world_at(origin)+Vector3.UP*2.45
    var model:=Node3D.new()
    model.name="Unidad3D_target"
    model.set_meta("cell",target)
    model.set_meta("faction",0)
    model.set_meta("visual_layer","surface")
    scene.add_child(model)
    var ground:float=Terrain.height_at(cells,target)
    model.position=Terrain.world_at(target)+Vector3.UP*(ground+0.4)
    var pivot:=Node3D.new()
    model.add_child(pivot)
    pivot.position.y=0.30
    pivot.rotation.z=PI*0.5
    pivot.scale=Vector3(1.5,0.5,1)
    box(pivot,Vector3.ZERO,Vector3(0.8,0.2,0.2))
    var hidden:=box(model,Vector3.UP*8,Vector3.ONE)
    hidden.hide()
    var discarded:=box(model,Vector3.UP*10,Vector3.ONE)
    discarded.queue_free()
    var top:float=ground+0.4+0.3+0.6
    var receipt:Dictionary=Anchor.capture(scene,"target",target,0,0)
    check(not receipt.is_empty() and is_equal_approx(float(receipt.get("top",-999)),top),"rotated scaled nested visible mesh in scene coordinates, hidden and queued excluded")
    check(Anchor.capture(scene,"target",origin,0,0).is_empty(),"wrong cell rejected")
    check(Anchor.capture(scene,"target",target,1,0).is_empty(),"wrong side rejected")
    check(Anchor.capture(scene,"target",target,0,1).is_empty(),"wrong viewer rejected")
    check(Anchor.capture(scene,"missing",target,0,0).is_empty(),"missing model rejected")
    check(Anchor.capture(scene,"bomber",origin,1,0).is_empty(),"air layer cannot become surface anchor")
    model.hide()
    check(Anchor.capture(scene,"target",target,0,0).is_empty(),"hidden actor rejected")
    model.show()
    cells[target]["visible"]=false
    check(Anchor.capture(scene,"target",target,0,0).is_empty(),"fog rejects model even if visible flag retained")
    cells[target]["visible"]=true
    cells[target]["seen"]=false
    check(Anchor.capture(scene,"target",target,0,0).is_empty(),"unexplored tile rejected")
    cells[target]["seen"]=true
    scene.set_meta("visual_only",false)
    check(Anchor.capture(scene,"target",target,0,0).is_empty(),"nonpresentation scene rejected")
    scene.set_meta("visual_only",true)
    receipt["after_hp"]=5
    var invalid:Dictionary=receipt.duplicate(true)
    invalid["top"]=NAN
    check(Payload.start(scene,"bomber",origin,target,"ground",0.55,invalid)==null,"nonfinite anchor rejected")
    invalid=receipt.duplicate(true)
    invalid["top"]=ground+100.0
    check(Payload.start(scene,"bomber",origin,target,"ground",0.55,invalid)==null,"oversized anchor rejected")
    invalid=receipt.duplicate(true)
    invalid["side"]=1
    check(Payload.start(scene,"bomber",origin,target,"ground",0.55,invalid)==null,"wrong target side rejected")
    invalid=receipt.duplicate(true)
    invalid["after_hp"]=0
    check(Payload.start(scene,"bomber",origin,target,"ground",0.55,invalid)==null,"defeat fact cannot coexist with live target model")
    # The rebuilt actor can be taller than the old public pose.
    pivot.position.y+=0.2
    var effect:=Payload.start(scene,"bomber",origin,target,"ground",0.55,receipt)
    check(effect!=null and is_equal_approx(effect.position.y,top+0.2+0.24),"surviving target clears greater of previous and rebuilt geometry")
    if effect!=null:
        effect.free()
    pivot.position.y+=1.45
    var tall:Dictionary=Anchor.capture(scene,"target",target,0,0)
    check(float(tall.get("top",0.0))>ground+Terrain.CELL,"tall public model exceeds previous fixed limit")
    effect=Payload.start(scene,"bomber",origin,target,"ground",0.55,receipt)
    check(effect!=null and is_equal_approx(effect.position.y,float(tall.get("top",0.0))+Payload.CLEARANCE),"tall actual model still gets bounded impact")
    if effect!=null:
        effect.free()
    scene.remove_child(model)
    check(Payload.start(scene,"bomber",origin,target,"ground",0.55,receipt)==null,"missing surviving target rejects effect")
    receipt["after_hp"]=0
    effect=Payload.start(scene,"bomber",origin,target,"ground",0.55,receipt)
    check(effect!=null and is_equal_approx(effect.position.y,top+0.24),"confirmed defeat uses previous public surface height")
    if effect!=null:
        effect.free()
    cells[target]["visible"]=false
    check(Payload.start(scene,"bomber",origin,target,"ground",0.55,receipt)==null,"post-defeat hidden cell rejects effect")
    cells[target]["visible"]=true
    # A slow first render must show the flash if the visual window has
    # not expired; it cannot extend the authoritative presentation clock.
    effect=Payload.start(scene,"bomber",origin,target,"ground",0.55,receipt)
    check(effect!=null,"slow-frame fixture")
    if effect!=null:
        effect.set_process(false)
        effect.call("_process",0.43)
        var flash:=effect.get_node("Destello") as MeshInstance3D
        var smoke:=effect.get_node("Humo") as MeshInstance3D
        check(effect.get_child_count()==2 and is_same(flash.mesh,FxArt.flash_mesh()) and is_same(smoke.mesh,FxArt.smoke_mesh()),"real pulse uses exactly two shared mesh instances")
        check(effect.visible and flash.visible and is_equal_approx(float(effect.get("_elapsed")),0.43),"late first frame remains readable without rewinding time")
        effect.call("_process",0.046)
        check(not effect.visible and effect.is_queued_for_deletion(),"late first frame preserves original expiry")
        effect.free()
    effect=Payload.start(scene,"bomber",origin,target,"ground",0.55,receipt)
    if effect!=null:
        effect.set_process(false)
        effect.call("_process",0.50)
        check(not effect.visible and effect.is_queued_for_deletion(),"expired frame never resurrects old flash")
        effect.free()
    effect=Payload.start(scene,"bomber",origin,target,"ground",0.55,receipt)
    if effect!=null:
        effect.set_process(false)
        cells[origin]["visible"]=false
        effect.call("_process",0.30)
        check(not effect.visible and effect.is_queued_for_deletion(),"source hidden before release retires pulse")
        effect.free()
        cells[origin]["visible"]=true
    effect=Payload.start(scene,"bomber",origin,target,"ground",0.55,receipt)
    if effect!=null:
        effect.set_process(false)
        effect.call("_process",0.30)
        check(effect.visible,"public active pulse")
        cells[target]["visible"]=false
        effect.call("_process",0.01)
        check(not effect.visible and effect.is_queued_for_deletion(),"target hidden during pulse retires immediately")
        effect.free()
        cells[target]["visible"]=true
    model.free()
    scene.free()
    await process_frame
    if failures==0:
        print("PASS A08 PAYLOAD ANCHOR: ",checks," checks")
    quit(0 if failures==0 else 1)
