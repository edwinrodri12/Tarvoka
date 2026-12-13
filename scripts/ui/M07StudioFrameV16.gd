extends RefCounted
class_name TarvokaM07StudioFrameV16

# Inspection-only helper, not connected to the shared Studio yet.
# Captures a fresh D0 model once; never changes a live playing preview.
# Bounds contain continuous rigid rotations, and padded effect samples.
# No gameplay state, camera depth lease, new viewport or frame callback.
const Art=preload("res://scripts/ui/M07LandingShipV1.gd")
const PIVOTS:Array[String]=["Buque/Rampa","Buque/Radar","Buque/Propulsor_-1/Rotor","Buque/Propulsor_1/Rotor"]

static func _remember(points:PackedVector3Array,unique:Dictionary,p:Vector3)->void:
    if p.is_finite() and not unique.has(p):
        unique[p]=true
        points.append(p)

# A tangent polygon, rather than an inscribed sample polygon, encloses
# the complete continuous circular arc, including between keyframes.
# axis is normalized. Full circle and quarter-circle use the same math.
static func sweep_vertex(p:Vector3,axis:Vector3,angle:float,segments:int)->PackedVector3Array:
    var result:=PackedVector3Array()
    if not p.is_finite() or not axis.is_finite() or not is_equal_approx(axis.length(),1.0) or not is_finite(angle) or angle<=0.0 or angle>TAU or segments<2 or angle/float(segments)>=PI:
        return result
    var parallel:Vector3=axis*axis.dot(p)
    var radial:Vector3=p-parallel
    var delta:float=angle/float(segments)
    var factor:float=1.0/cos(delta*0.5)
    for i in range(segments+1):
        result.append(parallel+Basis(axis,delta*float(i))*radial)
        if i<segments:
            result.append(parallel+Basis(axis,delta*(float(i)+0.5))*radial*factor)
    return result

static func _append_rigid(model:Node3D,points:PackedVector3Array,unique:Dictionary)->bool:
    var inverse:Transform3D=model.global_transform.affine_inverse()
    var pivots:Array[Node3D]=[]
    for label in PIVOTS:
        var pivot:=model.get_node_or_null(label) as Node3D
        if pivot==null or not pivot.scale.is_equal_approx(Vector3.ONE):
            return false
        pivots.append(pivot)
    for item in model.find_children("*","MeshInstance3D",true,false):
        var part:=item as MeshInstance3D
        if part.mesh==null or not part.is_visible_in_tree():
            continue
        var pivot_index:int=-1
        for i in range(pivots.size()):
            if pivots[i].is_ancestor_of(part):
                pivot_index=i
                break
        if pivot_index<0:
            var xf:Transform3D=inverse*part.global_transform
            for vertex in part.mesh.get_faces():
                _remember(points,unique,xf*vertex)
            continue
        var pivot:Node3D=pivots[pivot_index]
        var local:Transform3D=pivot.global_transform.affine_inverse()*part.global_transform
        var parent:=pivot.get_parent() as Node3D
        var base:Transform3D=inverse*parent.global_transform*Transform3D(Basis.IDENTITY,pivot.position)
        var axis:Vector3=Vector3.RIGHT if pivot_index==0 else (Vector3.UP if pivot_index==1 else Vector3.BACK)
        var angle:float=PI*0.5 if pivot_index==0 else TAU
        var segments:int=8 if pivot_index==0 else 16
        for vertex in part.mesh.get_faces():
            for swept in sweep_vertex(local*vertex,axis,angle,segments):
                _remember(points,unique,base*swept)
    # Wake scale has independent extrema along X and Z. All intermediate
    # combinations lie inside this convex envelope; the wake is visual only.
    var wake:=model.get_node_or_null("Estela") as Node3D
    if wake==null:
        return false
    var wake_base:Transform3D=inverse*wake.global_transform
    for item in wake.find_children("*","MeshInstance3D",true,false):
        var part:=item as MeshInstance3D
        if part.mesh==null:
            continue
        var xf:Transform3D=wake.global_transform.affine_inverse()*part.global_transform
        for vertex in part.mesh.get_faces():
            var p:Vector3=xf*vertex
            for x in [0.92,1.08]:
                for z in [0.85,1.15]:
                    _remember(points,unique,wake_base*(p*Vector3(x,1.0,z)))
    return true

static func _padding(points:PackedVector3Array,unique:Dictionary,center:Vector3,half:Vector3)->void:
    for x in [-1.0,1.0]:
        for y in [-1.0,1.0]:
            for z in [-1.0,1.0]:
                _remember(points,unique,center+half*Vector3(x,y,z))

# Use actual visible D3 meshes. The damage motion is sampled more
# densely than the native animation preview. Effect padding is explicit;
# this is not a mathematical proof of arbitrary future effect motion.
static func _append_effects(model:Node3D,points:PackedVector3Array,unique:Dictionary,pad:float)->void:
    var inverse:Transform3D=model.global_transform.affine_inverse()
    var damage:=model.get_node("Buque/Dano") as Node3D
    var impacts:=model.get_node("Buque/Impactos") as Node3D
    for branch in [damage,impacts]:
        for item in branch.find_children("*","MeshInstance3D",true,false):
            var part:=item as MeshInstance3D
            if part.mesh==null or not part.is_visible_in_tree():
                continue
            var xf:Transform3D=inverse*part.global_transform
            # Effects may have many repeated triangles. A transformed
            # eight-corner AABB is sufficient here, avoiding per-vertex
            # padding allocations. Physical D0 geometry stays precise.
            var bounds:AABB=part.get_aabb()
            var envelope:=AABB(xf*bounds.get_endpoint(0),Vector3.ZERO)
            for i in range(1,8):
                envelope=envelope.expand(xf*bounds.get_endpoint(i))
            _padding(points,unique,envelope.get_center(),envelope.size*0.5+Vector3.ONE*pad)
        for item in branch.find_children("*","Sprite3D",true,false):
            var sprite:=item as Sprite3D
            if sprite.texture==null or not sprite.is_visible_in_tree():
                continue
            # The candidate sprites are centered. A sphere encloses
            # every camera-facing orientation. The maximum absolute
            # Gram-matrix row sum bounds the squared operator norm, even
            # with shear, without the excessive sqrt(3) uniform-scale margin.
            var xf:Transform3D=inverse*sprite.global_transform
            var size:Vector2=Vector2(sprite.texture.get_size())*sprite.pixel_size
            var x:Vector3=xf.basis.x
            var y:Vector3=xf.basis.y
            var z:Vector3=xf.basis.z
            var xy:float=absf(x.dot(y))
            var xz:float=absf(x.dot(z))
            var yz:float=absf(y.dot(z))
            var scale_bound:float=sqrt(maxf(x.length_squared()+xy+xz,maxf(y.length_squared()+xy+yz,z.length_squared()+xz+yz)))
            var radius:float=size.length()*0.5*scale_bound
            _padding(points,unique,xf.origin,Vector3.ONE*(radius+pad))

static func capture_new_model(model:Node3D)->PackedVector3Array:
    if not is_instance_valid(model) or not model.is_inside_tree() or not model.has_meta("m07_art_revision") or int(model.get_meta("m07_damage",-1))!=0:
        return PackedVector3Array()
    if not model.global_transform.is_finite() or absf(model.global_transform.basis.determinant())<0.000001:
        return PackedVector3Array()
    # Reject obvious in-progress navigation, deployment and impact
    # before changing anything. The caller must still own a fresh model.
    var ramp:=model.get_node_or_null("Buque/Rampa") as Node3D
    var radar:=model.get_node_or_null("Buque/Radar") as Node3D
    var wake:=model.get_node_or_null("Estela") as Node3D
    var impact:=model.get_node_or_null("Buque/Impactos") as Node3D
    if ramp==null or radar==null or wake==null or impact==null or wake.visible or impact.visible or not is_equal_approx(ramp.rotation.x,PI*0.5) or not is_zero_approx(radar.rotation.y):
        return PackedVector3Array()
    var points:=PackedVector3Array()
    var unique:Dictionary={}
    Art.set_damage(model,0)
    if not _append_rigid(model,points,unique):
        return PackedVector3Array()
    Art.set_damage(model,3)
    for i in range(16):
        Art.animate_damage(model,float(i)/16.0)
        _append_effects(model,points,unique,0.025)
    Art.set_damage(model,0)
    for side in [-1,1]:
        # The original effect size is piecewise linear in phase. Include
        # each visibility boundary just before expiration and small padding.
        for phase in [0.0,0.10,0.1999,0.25,0.3499]:
            Art.pose_impact(model,"bullet",phase,side)
            _append_effects(model,points,unique,0.005)
        for phase in [0.0,0.0501,0.10,0.1999,0.25,0.4499,0.75,0.9999]:
            Art.pose_impact(model,"explosive",phase,side)
            _append_effects(model,points,unique,0.005)
    Art.set_damage(model,0)
    return points

static func projected(transform:Transform3D,points:PackedVector3Array)->Rect2:
    if not transform.is_finite() or points.is_empty():
        return Rect2()
    var lo:=Vector2(INF,INF)
    var hi:=Vector2(-INF,-INF)
    for p in points:
        if not p.is_finite():
            return Rect2()
        var q:Vector3=transform*p
        if not q.is_finite():
            return Rect2()
        lo=lo.min(Vector2(q.x,q.y))
        hi=hi.max(Vector2(q.x,q.y))
    return Rect2(lo,hi-lo)

# Return an uncommitted fit. Invalid input cannot modify the shared camera.
static func solve(model_transform:Transform3D,points:PackedVector3Array,viewport_size:Vector2i,keep_width:bool,zoom:float=1.0)->Dictionary:
    if not model_transform.is_finite() or absf(model_transform.basis.determinant())<0.000001 or viewport_size.x<=0 or viewport_size.y<=0 or points.is_empty() or not is_finite(zoom):
        return {}
    var focus:Vector3=model_transform.origin+Vector3(0,0.75,0)
    # The existing host starts at yaw -32 degrees. Opposite forward
    # quarter shows the long loading deck and articulated bow together.
    var next:=Transform3D(Basis.IDENTITY,focus+Vector3(-3.8,3.4,-6.0)).looking_at(focus,Vector3.UP)
    var bounds:Rect2=projected(next.affine_inverse()*model_transform,points)
    if not bounds.has_area() or not bounds.is_finite():
        return {}
    var center:Vector2=bounds.get_center()
    next.origin+=next.basis*Vector3(center.x,center.y,0.0)
    var aspect:float=float(viewport_size.x)/float(viewport_size.y)
    var height:float=maxf(bounds.size.y/0.84,bounds.size.x/(0.90*aspect))
    var frame:float=height*aspect if keep_width else height
    var size:float=maxf(0.5,frame)/clampf(zoom,0.65,2.8)
    if not next.is_finite() or not is_finite(size) or size<=0.0:
        return {}
    return {"transform":next,"size":size}

# Project the complete inspection envelope onto the optical depth axis.
# The camera looks along local -Z. Positive distance means in front.
static func depth_interval(view:Transform3D,model_transform:Transform3D,points:PackedVector3Array)->Vector2:
    if not view.is_finite() or absf(view.basis.determinant())<0.000001 or not model_transform.is_finite() or points.is_empty():
        return Vector2(INF,-INF)
    var xf:Transform3D=view.affine_inverse()*model_transform
    var low:float=INF
    var high:float=-INF
    for p in points:
        var distance:float=-(xf*p).z
        if not is_finite(distance):
            return Vector2(INF,-INF)
        low=minf(low,distance)
        high=maxf(high,distance)
    return Vector2(low,high)

# Preserve the shared camera near/far lease. Moving the orthographic
# camera along its own Z changes depth only, not projected XY or zoom.
# If the lease is too short, fail before writing any camera property.
static func fit_depth(view:Transform3D,model_transform:Transform3D,points:PackedVector3Array,near_clip:float,far_clip:float)->Dictionary:
    if not is_finite(near_clip) or not is_finite(far_clip) or near_clip<=0.0 or far_clip<=near_clip:
        return {}
    var depths:Vector2=depth_interval(view,model_transform,points)
    if not depths.is_finite() or depths.x>depths.y:
        return {}
    var margin:float=minf(0.01,(far_clip-near_clip)*0.05)
    var lower:float=near_clip+margin-depths.x
    var upper:float=far_clip-margin-depths.y
    if lower>upper:
        return {}
    var shift:float=clampf(0.0,lower,upper)
    var next:Transform3D=view
    next.origin+=next.basis.z*shift
    # Check again after Vector3 storage/rounding, not just scalar math.
    var actual:Vector2=depth_interval(next,model_transform,points)
    if not actual.is_finite() or actual.x<=near_clip or actual.y>=far_clip:
        return {}
    return {"transform":next,"depths":actual}

static func fit(camera:Camera3D,model:Node3D,viewport:SubViewport,points:PackedVector3Array,zoom:float=1.0)->bool:
    if not is_instance_valid(camera) or not is_instance_valid(model) or not is_instance_valid(viewport) or not camera.is_inside_tree() or not model.is_inside_tree() or camera.get_viewport()!=viewport or model.get_parent()!=viewport:
        return false
    var result:Dictionary=solve(model.global_transform,points,viewport.size,camera.keep_aspect==Camera3D.KEEP_WIDTH,zoom)
    if result.is_empty():
        return false
    var depth:Dictionary=fit_depth(result["transform"],model.global_transform,points,camera.near,camera.far)
    if depth.is_empty():
        return false
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.global_transform=depth["transform"]
    camera.size=result["size"]
    return true
