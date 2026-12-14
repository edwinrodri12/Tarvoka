extends SceneTree
## Native verification of the actual batched geometry, material identity and
## animation visibility. It must not certify an unexecuted GPU optimization.
const Art=preload("res://scripts/ui/A06TransportHelicopterV1.gd")
const Batch=preload("res://scripts/ui/A06TacticalBatch.gd")
var failures:int=0
func _initialize()->void:
    _run.call_deferred()
func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        push_error("A06 tactical batch: "+label)
func visible_parts(actor:Node3D)->Array[MeshInstance3D]:
    var result:Array[MeshInstance3D]=[]
    for node in actor.find_children("*","MeshInstance3D",true,false):
        var p:=node as MeshInstance3D
        if p.is_visible_in_tree():result.append(p)
    return result
func inventory(actor:Node3D)->Dictionary:
    var result:Dictionary={}
    var inverse:Transform3D=actor.global_transform.affine_inverse()
    for p in visible_parts(actor):
        var material:=p.material_override as StandardMaterial3D
        var id:int=material.get_instance_id()
        var tr:Transform3D=inverse*p.global_transform
        if not result.has(id):result[id]=[]
        for v in p.mesh.get_faces():
            var w:Vector3=tr*v
            result[id].append(Vector3i(roundi(w.x*10000),roundi(w.y*10000),roundi(w.z*10000)))
    for id in result:result[id].sort_custom(func(a:Vector3i,b:Vector3i)->bool:return a.x<b.x if a.x!=b.x else (a.y<b.y if a.y!=b.y else a.z<b.z))
    return result
func same_geometry(before:Dictionary,after:Dictionary)->bool:
    if before.size()!=after.size():return false
    for id in before:
        if not after.has(id) or before[id].size()!=after[id].size():return false
        for i in range(before[id].size()):
            var d:Vector3i=before[id][i]-after[id][i]
            if absi(d.x)>1 or absi(d.y)>1 or absi(d.z)>1:return false
    return true
func dynamic_contract(actor:Node3D)->void:
    var body:=actor.get_node("Airframe") as Node3D
    for path in ["MainRotor","TailRotor","CargoRamp","Effects"]:
        for node in body.get_node(path).find_children("*","MeshInstance3D",true,false):
            check(not node.has_meta("a06_batch_source"),"animated geometry excluded "+path)
    if actor.get_meta("a06_lod")==8:
        for side in [-1,1]:
            var p:=body.get_node("FactionPanel_%d"%side) as MeshInstance3D
            check(p.visible and not p.has_meta("a06_batch_source"),"textured panel independent")
    var ramp:=body.get_node("CargoRamp") as Node3D
    var rotor:=body.get_node("MainRotor") as Node3D
    var smoke:=body.get_node("Effects/Smoke") as Node3D
    check(Art.pose(actor,"load",0.5,0) and ramp.rotation.x>1.0,"ramp remains articulated")
    check(Art.pose(actor,"move",0.37,2) and absf(rotor.rotation.y)>0.1 and smoke.visible,"rotor and smoke independent")
    check(Art.pose(actor,"destroy",0.6,4) and not (rotor.get_node("Blade_2") as Node3D).visible,"destruction hides actual blade")
    check(Art.pose(actor,"idle",0.0,0) and is_zero_approx(ramp.rotation.x) and not smoke.visible,"exact channel restoration")
func _run()->void:
    for lod in [6,8]:
        var shared:Dictionary={}
        for faction in range(-1,8):
            var actor:=Art.build(faction,lod)
            root.add_child(actor)
            var before:=inventory(actor)
            var count:int=visible_parts(actor).size()
            var saved:int=Batch.apply(actor)
            check(saved>=15 and count-visible_parts(actor).size()==saved,"actual mesh draw-slot decrease")
            check(same_geometry(before,inventory(actor)),"geometry and material ownership unchanged")
            check(Batch.apply(actor)==0,"batching idempotent")
            for node in actor.get_node("Airframe").get_children():
                if not node.has_meta("a06_batch"):continue
                var batch:=node as MeshInstance3D
                if shared.has(str(batch.name)):
                    var old:Dictionary=shared[str(batch.name)]
                    check(batch.mesh==old["mesh"] and batch.material_override!=old["material"],"immutable cache and actor-owned materials")
                else:shared[str(batch.name)]={"mesh":batch.mesh,"material":batch.material_override}
            dynamic_contract(actor)
            check(same_geometry(before,inventory(actor)),"geometry restored after animation")
            var paint:=actor.get_meta(Art.PAINT) as StandardMaterial3D
            check(Art.repaint(actor,(faction+2)%8) and paint.albedo_color.is_equal_approx(Art._enamel((faction+2)%8)),"repaint reaches rigid batches")
            actor.free()
    var hero:=Art.build(0,13)
    root.add_child(hero)
    check(Batch.apply(hero)==0 and not hero.has_meta(Batch.FLAG),"hero untouched")
    hero.free()
    check(Batch.cached_batches()>0 and Batch.cached_batches()<=Batch.MAX_CACHE,"bounded shared mesh cache")
    if failures==0:print("PASS A06 TACTICAL BATCH: 18 variants, geometry parity, isolated materials, animated channels and bounded cache")
    quit(0 if failures==0 else 1)
