extends RefCounted
class_name TarvokaM08StudioFrameV1

# Reuse the validated pure camera/depth solver from the M07 inspection.
# Own only the M08 animation envelope; no extra viewport or camera lease.
const Art=preload("res://scripts/ui/M08SurfaceDroneV1.gd")
const CameraMath=preload("res://scripts/ui/M07StudioFrameV16.gd")
const PIVOTS:Array[String]=["Buque/SensorGiratorio","Buque/Propulsor_-1/Rotor","Buque/Propulsor_1/Rotor"]

# Keep the approved foam geometry and shared mesh immutable. The studio
# water plane is higher than the canonical effect; lift only its two
# instance transforms before measuring the full animation envelope.
static func align_wake_to_water(model:Node3D,local_water_y:float)->bool:
    if not is_instance_valid(model) or not is_finite(local_water_y) or absf(local_water_y)>1.0 or int(model.get_meta("m08_damage",-1))!=0:
        return false
    var wake:=model.get_node_or_null("Estela") as Node3D
    if wake==null or wake.visible or not wake.transform.is_equal_approx(Transform3D.IDENTITY) or wake.get_child_count()!=2:
        return false
    var foam_parts:Array[MeshInstance3D]=[]
    for side in [-1,1]:
        var foam:=wake.get_node_or_null("Espuma_%d"%side) as MeshInstance3D
        if foam==null or foam.mesh==null or not foam.transform.basis.is_equal_approx(Basis.IDENTITY) or not foam.get_aabb().is_finite():
            return false
        foam_parts.append(foam)
    for foam in foam_parts:
        foam.position.y=local_water_y+.012-foam.get_aabb().position.y
    return true

static func _remember(points:PackedVector3Array,seen:Dictionary,p:Vector3)->void:
    if p.is_finite() and not seen.has(p):
        seen[p]=true
        points.append(p)

static func _scale_envelope(model:Node3D,pivot:Node3D,points:PackedVector3Array,seen:Dictionary,lo:Vector3,hi:Vector3,anchor:Vector3=Vector3.ZERO)->void:
    var base:Transform3D=model.global_transform.affine_inverse()*pivot.global_transform
    for item in pivot.find_children("*","MeshInstance3D",true,false):
        var part:=item as MeshInstance3D
        if part.mesh==null:
            continue
        var local:Transform3D=pivot.global_transform.affine_inverse()*part.global_transform
        for vertex in part.mesh.get_faces():
            var p:Vector3=local*vertex
            # Each coordinate is affine in its corresponding scale, so
            # the eight extrema contain every intermediate combination.
            for x in [lo.x,hi.x]:
                for y in [lo.y,hi.y]:
                    for z in [lo.z,hi.z]:
                        _remember(points,seen,base*(anchor+(p-anchor)*Vector3(x,y,z)))

static func capture_new_model(model:Node3D)->PackedVector3Array:
    var empty:=PackedVector3Array()
    if not is_instance_valid(model) or not model.is_inside_tree() or not model.has_meta("m08_art_revision") or int(model.get_meta("m08_damage",-1))!=0:
        return empty
    if not model.global_transform.is_finite() or absf(model.global_transform.basis.determinant())<.000001:
        return empty
    var wake:=model.get_node_or_null("Estela") as Node3D
    var damage:=model.get_node_or_null("Buque/Dano") as Node3D
    var impact:=model.get_node_or_null("Buque/Impacto") as Node3D
    if wake==null or damage==null or impact==null or wake.visible or impact.visible:
        return empty
    var smoke:=damage.get_node_or_null("Humo") as Node3D
    var flame:=damage.get_node_or_null("Fuego") as Node3D
    if smoke==null or flame==null:
        return empty
    var ship:=model.get_node_or_null("Buque") as Node3D
    if ship==null or not ship.transform.is_equal_approx(Transform3D.IDENTITY) or not wake.transform.is_equal_approx(Transform3D.IDENTITY) or not smoke.scale.is_equal_approx(Vector3.ONE) or not flame.scale.is_equal_approx(Vector3.ONE) or not impact.scale.is_equal_approx(Vector3.ONE):
        return empty
    var pivots:Array[Node3D]=[]
    for path in PIVOTS:
        var n:=model.get_node_or_null(path) as Node3D
        if n==null or not n.scale.is_equal_approx(Vector3.ONE) or not n.rotation.is_zero_approx():
            return empty
        pivots.append(n)
    var points:=PackedVector3Array()
    var seen:Dictionary={}
    var inverse:Transform3D=model.global_transform.affine_inverse()
    for item in model.find_children("*","MeshInstance3D",true,false):
        var part:=item as MeshInstance3D
        if part.mesh==null or not part.is_visible_in_tree():
            continue
        var rotating:int=-1
        for i in range(pivots.size()):
            if pivots[i].is_ancestor_of(part):
                rotating=i
                break
        if rotating<0:
            var xf:Transform3D=inverse*part.global_transform
            for vertex in part.mesh.get_faces():
                _remember(points,seen,xf*vertex)
        else:
            var pivot:Node3D=pivots[rotating]
            var local:Transform3D=pivot.global_transform.affine_inverse()*part.global_transform
            var base:Transform3D=inverse*pivot.global_transform
            var axis:Vector3=Vector3.UP if rotating==0 else Vector3.BACK
            for vertex in part.mesh.get_faces():
                for p in CameraMath.sweep_vertex(local*vertex,axis,TAU,16):
                    _remember(points,seen,base*p)
    # No mutation: even hidden meshes are measured from their canonical D0
    # transforms. Continuous rotations use circumscribed tangent polygons.
    _scale_envelope(model,wake,points,seen,Vector3(1,1,.76),Vector3.ONE,Vector3(0,0,1.18))
    _scale_envelope(model,smoke,points,seen,Vector3(.92,.90,.92),Vector3(1.08,1.10,1.08))
    _scale_envelope(model,flame,points,seen,Vector3(1,.82,1),Vector3(1,1.18,1))
    _scale_envelope(model,impact,points,seen,Vector3.ONE*.3,Vector3.ONE)
    # Smoke billboards can face any camera orientation. Bound every
    # scaled center by a sphere in model-local space, not a fixed quad.
    var smoke_base:Transform3D=inverse*smoke.global_transform
    for item in smoke.find_children("*","Sprite3D",true,false):
        var sprite:=item as Sprite3D
        if sprite.texture==null:
            continue
        var local:Transform3D=smoke.global_transform.affine_inverse()*sprite.global_transform
        var dim:Vector2=Vector2(sprite.texture.get_size())*sprite.pixel_size
        var extent:float=dim.length()*.5*maxf(local.basis.x.length(),maxf(local.basis.y.length(),local.basis.z.length()))*1.10
        for sx in [.92,1.08]:
            for sy in [.90,1.10]:
                for sz in [.92,1.08]:
                    var center:Vector3=smoke_base*(local.origin*Vector3(sx,sy,sz))
                    for x in [-1,1]:
                        for y in [-1,1]:
                            for z in [-1,1]:
                                _remember(points,seen,center+Vector3(x,y,z)*extent)
    var wreck:=damage.get_node_or_null("Restos") as Node3D
    if wreck!=null:
        _scale_envelope(model,wreck,points,seen,Vector3.ONE,Vector3.ONE)
    var mark:=damage.get_node_or_null("Marca") as MeshInstance3D
    if mark!=null and mark.mesh!=null:
        var xf:Transform3D=inverse*mark.global_transform
        for vertex in mark.mesh.get_faces():
            _remember(points,seen,xf*vertex)
    return points

static func fit(camera:Camera3D,model:Node3D,viewport:SubViewport,points:PackedVector3Array,zoom:float=1.0)->bool:
    if not is_instance_valid(model) or not model.has_meta("m08_art_revision"):
        return false
    return CameraMath.fit(camera,model,viewport,points,zoom)
