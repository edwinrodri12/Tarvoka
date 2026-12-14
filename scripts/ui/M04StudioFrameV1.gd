extends RefCounted
class_name TarvokaM04StudioFrameV1

# Reuse the validated orthographic camera/depth solver. The new envelope
# is computed once for a fresh D0 model and does not mutate any scene node.
const CameraMath=preload("res://scripts/ui/M07StudioFrameV16.gd")

static func _add(points:PackedVector3Array,seen:Dictionary,p:Vector3)->void:
    if p.is_finite() and not seen.has(p):
        seen[p]=true
        points.append(p)

static func _extent(p:Vector3,lo:Vector3,hi:Vector3)->PackedVector3Array:
    var points:=PackedVector3Array()
    for x in [lo.x,hi.x]:
        for y in [lo.y,hi.y]:
            for z in [lo.z,hi.z]:
                points.append(p*Vector3(x,y,z))
    return points

static func _valid(model:Node3D)->bool:
    return is_instance_valid(model) and int(model.get_meta("m04_lod",-1)) in [6,8,13] and model.get_meta("m04_art_revision","")==("1.3" if int(model.get_meta("m04_lod",-1))==13 else "1.2")

static func capture_new_model(model:Node3D)->PackedVector3Array:
    var empty:=PackedVector3Array()
    if not _valid(model) or not model.is_inside_tree() or int(model.get_meta("m04_damage",-1))!=0:
        return empty
    if not model.global_transform.is_finite() or absf(model.global_transform.basis.determinant())<0.000001:
        return empty
    var body:=model.get_node_or_null("Buque") as Node3D
    var sensor:=model.get_node_or_null("Buque/Sensor") as Node3D
    var flame:=model.get_node_or_null("Buque/Damage/Flame") as Node3D
    var smoke:=model.get_node_or_null("Buque/Damage/Smoke") as Node3D
    var impact:=model.get_node_or_null("Buque/Impact") as Node3D
    var wake:=model.get_node_or_null("Wake") as Node3D
    for pivot in [body,sensor,flame,smoke,impact,wake]:
        if pivot==null or not pivot.rotation.is_zero_approx() or not pivot.scale.is_equal_approx(Vector3.ONE):
            return empty
    if not body.position.is_zero_approx() or wake.visible or impact.visible:
        return empty
    var inverse:Transform3D=model.global_transform.affine_inverse()
    var points:=PackedVector3Array()
    var seen:Dictionary={}
    for item in model.find_children("*","MeshInstance3D",true,false):
        var part:=item as MeshInstance3D
        if part.mesh==null:
            continue
        var bounds:AABB=part.get_aabb()
        var pivot:Node3D=null
        for node in [sensor,flame,smoke,wake]:
            if node.is_ancestor_of(part):
                pivot=node
                break
        for i in range(8):
            var local:Vector3=bounds.get_endpoint(i)
            var base_points:=PackedVector3Array()
            if pivot==null:
                var xf:Transform3D=inverse*part.global_transform
                if impact.is_ancestor_of(part):
                    # Impact mesh scale is absolute, up to 1.35 times.
                    var parent:=part.get_parent() as Node3D
                    xf=inverse*parent.global_transform*Transform3D(Basis.IDENTITY,part.position)
                    for q in _extent(local,Vector3.ZERO,Vector3.ONE*1.35):
                        base_points.append(xf*q)
                else:
                    base_points.append(xf*local)
            else:
                var xf:Transform3D=pivot.global_transform.affine_inverse()*part.global_transform
                var base:Transform3D=inverse*pivot.global_transform
                var p:Vector3=xf*local
                if pivot==sensor:
                    for q in CameraMath.sweep_vertex(p,Vector3.UP,TAU,12):
                        base_points.append(base*q)
                elif pivot==flame:
                    for q in _extent(p,Vector3(.91,.86,.93),Vector3(1.09,1.14,1.07)):
                        base_points.append(base*q)
                elif pivot==smoke:
                    # Independent scale extrema plus a conservative full
                    # rotation bound for the small animated yaw.
                    for scaled in _extent(p,Vector3(.91,.90,.92),Vector3(1.09,1.10,1.08)):
                        var radius:float=Vector2(scaled.x,scaled.z).length()
                        for x in [-radius,radius]:
                            for z in [-radius,radius]:
                                base_points.append(base*Vector3(x,scaled.y,z))
                else:
                    for q in _extent(p,Vector3(1,1,.70),Vector3.ONE):
                        base_points.append(base*q)
            for p in base_points:
                _add(points,seen,p)
                if body.is_ancestor_of(part):
                    # Convex enclosure of continuous roll, with independent
                    # translation extrema covering every intermediate sink.
                    for q in CameraMath.sweep_vertex(p,Vector3.BACK,0.25,3):
                        _add(points,seen,q)
                        _add(points,seen,q+Vector3(0,-.36,0))
    # Billboard orientation may depend on the camera. Bound the complete
    # texture by a sphere and the moving center by a yaw-independent box.
    var smoke_base:Transform3D=inverse*smoke.global_transform
    for item in smoke.find_children("*","Sprite3D",true,false):
        var sprite:=item as Sprite3D
        if sprite.texture==null:
            return empty
        var local:Transform3D=smoke.global_transform.affine_inverse()*sprite.global_transform
        var dim:Vector2=Vector2(sprite.texture.get_size())*sprite.pixel_size
        var radius:float=dim.length()*0.5*1.10*maxf(local.basis.x.length(),maxf(local.basis.y.length(),local.basis.z.length()))
        var radial:float=0.0
        var low:float=INF
        var high:float=-INF
        for center in _extent(local.origin,Vector3(.91,.90,.92),Vector3(1.09,1.10,1.08)):
            radial=maxf(radial,Vector2(center.x,center.z).length())
            low=minf(low,center.y)
            high=maxf(high,center.y)
        for x in [-radial-radius,radial+radius]:
            for y in [low-radius,high+radius]:
                for z in [-radial-radius,radial+radius]:
                    var p:Vector3=smoke_base*Vector3(x,y,z)
                    _add(points,seen,p)
                    for q in CameraMath.sweep_vertex(p,Vector3.BACK,0.25,3):
                        _add(points,seen,q)
                        _add(points,seen,q+Vector3(0,-.36,0))
    return points

static func fit(camera:Camera3D,model:Node3D,viewport:SubViewport,points:PackedVector3Array,zoom:float=1.0)->bool:
    if not _valid(model):
        return false
    return CameraMath.fit(camera,model,viewport,points,zoom)
