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
        var faces:PackedVector3Array=p.mesh.get_faces()
        for i in range(0,faces.size(),3):
            result[id].append(PackedVector3Array([tr*faces[i],tr*faces[i+1],tr*faces[i+2]]))
    return result
func triangle_key(tri:PackedVector3Array)->Vector3i:
    var c:Vector3=(tri[0]+tri[1]+tri[2])/3.0
    return Vector3i(roundi(c.x*10000),roundi(c.y*10000),roundi(c.z*10000))
func same_triangle(a:PackedVector3Array,b:PackedVector3Array)->bool:
    for shift in range(3):
        var matched:bool=true
        for i in range(3):
            if a[i].distance_squared_to(b[(i+shift)%3])>0.00000001:
                matched=false
                break
        if matched:return true
    return false
func consume_triangle(tri:PackedVector3Array,buckets:Dictionary)->bool:
    var key:=triangle_key(tri)
    for x in range(-1,2):
        for y in range(-1,2):
            for z in range(-1,2):
                var near_key:=key+Vector3i(x,y,z)
                if not buckets.has(near_key):continue
                var candidates:Array=buckets[near_key]
                for i in range(candidates.size()):
                    if same_triangle(tri,candidates[i]):
                        candidates.remove_at(i)
                        if candidates.is_empty():buckets.erase(near_key)
                        return true
    return false
func same_geometry(before:Dictionary,after:Dictionary)->bool:
    if before.size()!=after.size():return false
    for id in before:
        if not after.has(id) or before[id].size()!=after[id].size():return false
        var buckets:Dictionary={}
        for tri:PackedVector3Array in after[id]:
            var key:=triangle_key(tri)
            if not buckets.has(key):buckets[key]=[]
            buckets[key].append(tri)
        for tri:PackedVector3Array in before[id]:
            if not consume_triangle(tri,buckets):return false
        if not buckets.is_empty():return false
    return true
func matching_contract()->void:
    var a:=PackedVector3Array([Vector3.ZERO,Vector3.RIGHT,Vector3.UP])
    var b:=PackedVector3Array([Vector3.ONE,Vector3.ONE+Vector3.RIGHT,Vector3.ONE+Vector3.UP])
    var cycle:=PackedVector3Array([a[1],a[2],a[0]])
    var reversed:=PackedVector3Array([a[0],a[2],a[1]])
    var displaced:=PackedVector3Array([a[0]+Vector3(0.001,0,0),a[1],a[2]])
    var tiny:=PackedVector3Array([a[0]+Vector3(0.00001,0,0),a[1],a[2]])
    check(same_geometry({1:[a,b]},{1:[b,cycle]}),"order independent; cyclic winding preserved")
    check(same_geometry({1:[a]},{1:[tiny]}),"sub-tolerance numerical noise")
    check(not same_geometry({1:[a]},{1:[reversed]}),"reversed winding rejected")
    check(not same_geometry({1:[a]},{1:[displaced]}),"displacement rejected")
    check(not same_geometry({1:[a,a]},{1:[a,b]}),"triangle multiplicity preserved")
    check(not same_geometry({1:[a]},{2:[a]}),"material identity preserved")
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
    matching_contract()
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
