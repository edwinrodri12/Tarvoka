extends RefCounted
class_name TarvokaM03StudioFrameV1

# Pure presentation helper. Host owns the single existing camera, model and viewport.
const Art=preload("res://scripts/ui/M03CorvetteV1.gd")

static func _append_visible(model:Node3D,points:PackedVector3Array)->PackedVector3Array:
    var inverse:Transform3D=model.global_transform.affine_inverse()
    for item in model.find_children("*","MeshInstance3D",true,false):
        var part:=item as MeshInstance3D
        if part.mesh==null or not part.is_visible_in_tree():
            continue
        var local:Transform3D=inverse*part.global_transform
        var bounds:AABB=part.get_aabb()
        if part.get_meta("m03_smoke_billboard",false) or part.get_meta("m03_flame_billboard",false) or part.get_meta("m03_impact_billboard",false):
            # Conservative envelope for a quad rotating toward the camera.
            var radius:float=bounds.size.length()*0.5
            bounds=AABB(Vector3.ONE*(-radius),Vector3.ONE*(radius*2.0))
        for i in range(8):
            var p:Vector3=local*bounds.get_endpoint(i)
            if p.is_finite():
                points.append(p)
    return points

# The intersection of tangent planes of a unit sphere at the 26
# axis/diagonal directions has 48 vertices: signed permutations of
# (1,sqrt(2)-1,sqrt(3)-sqrt(2)). It contains the complete sphere yet
# is strictly tighter than a cube in oblique views.
static func _billboard_envelope(local:Transform3D,bounds:AABB)->PackedVector3Array:
    var points:=PackedVector3Array()
    var scale:Vector3=local.basis.get_scale().abs()
    var half:Vector3=bounds.size*scale*0.5
    var radius:float=half.length()
    var center:Vector3=local*bounds.get_center()
    var a:float=1.0
    var b:float=sqrt(2.0)-1.0
    var c:float=sqrt(3.0)-sqrt(2.0)
    var permutations:Array[Vector3]=[Vector3(a,b,c),Vector3(a,c,b),Vector3(b,a,c),Vector3(b,c,a),Vector3(c,a,b),Vector3(c,b,a)]
    for p in permutations:
        for x in [-1.0,1.0]:
            for y in [-1.0,1.0]:
                for z in [-1.0,1.0]:
                    points.append(center+Vector3(p.x*x,p.y*y,p.z*z)*radius)
    return points

# Use actual physical vertices and cache unchanged local transforms
# across all sampled animation phases. Billboards use a conservative
# rotational envelope, rather than their planar mesh vertices.
static func _append_precise(model:Node3D,points:PackedVector3Array,seen:Dictionary,unique:Dictionary)->PackedVector3Array:
    var inverse:Transform3D=model.global_transform.affine_inverse()
    for item in model.find_children("*","MeshInstance3D",true,false):
        var part:=item as MeshInstance3D
        if part.mesh==null or not part.is_visible_in_tree():
            continue
        var local:Transform3D=inverse*part.global_transform
        var id:int=part.get_instance_id()
        if not seen.has(id):
            seen[id]=[]
        var history:Array=seen[id]
        if local in history:
            continue
        history.append(local)
        var vertices:PackedVector3Array
        if part.get_meta("m03_smoke_billboard",false) or part.get_meta("m03_flame_billboard",false) or part.get_meta("m03_impact_billboard",false):
            vertices=_billboard_envelope(local,part.get_aabb())
        else:
            vertices=PackedVector3Array()
            for v in part.mesh.get_faces():
                vertices.append(local*v)
        for p in vertices:
            if p.is_finite() and not unique.has(p):
                unique[p]=true
                points.append(p)
    return points

# Studio-only impact placement. The battle renderer keeps the original
# authored anchor. Mirror the preview around the ship centerline and
# rotate local sparks outward, retaining their existing mesh inventory.
static func set_preview_impact_side(model:Node3D,side:int)->bool:
    if not is_instance_valid(model) or not model.has_meta("m03_art_revision") or side not in [-1,1]:
        return false
    var hit:=model.get_node_or_null("Buque/Impacto") as Node3D
    if hit==null:
        return false
    hit.position.x=absf(hit.position.x)*float(side)
    hit.rotation.y=PI if side<0 else 0.0
    return true

static func preview_impact_side(model:Node3D,camera:Camera3D)->int:
    if not is_instance_valid(model) or not is_instance_valid(camera) or not model.is_inside_tree() or not camera.is_inside_tree() or model.get_viewport()!=camera.get_viewport():
        return 1
    var ship:=model.get_node_or_null("Buque") as Node3D
    if ship==null or absf(ship.global_transform.basis.determinant())<0.000001:
        return 1
    var direction:Vector3=ship.global_transform.basis.inverse()*camera.global_transform.basis.z if camera.projection==Camera3D.PROJECTION_ORTHOGONAL else ship.to_local(camera.global_position)
    return -1 if direction.is_finite() and direction.x<0.0 else 1

# Measure only a fresh, unattached-to-controls model. Do not measure a
# descending D4 wreck or alter a currently playing inspection animation.
static func capture_new_model(model:Node3D,precise:bool=true)->PackedVector3Array:
    if not is_instance_valid(model) or not model.is_inside_tree() or not model.has_meta("m03_art_revision") or int(model.get_meta("m03_damage",-1))!=0:
        return PackedVector3Array()
    var points:=PackedVector3Array()
    var seen:Dictionary={}
    var unique:Dictionary={}
    Art.set_damage(model,0)
    for phase in [0.0,0.25,0.5,0.75]:
        Art.pose(model,"move",phase)
        points=_append_precise(model,points,seen,unique) if precise else _append_visible(model,points)
    for phase in [0.18,0.25,0.36]:
        Art.pose(model,"attack",phase)
        points=_append_precise(model,points,seen,unique) if precise else _append_visible(model,points)
    Art.pose(model,"idle",0.0)
    # Frame both visible-side preview anchors, not just the tactical
    # starboard impact. Restore the canonical anchor before any other pose.
    for side in [-1,1]:
        set_preview_impact_side(model,side)
        for phase in [0.10,0.25,0.50]:
            Art.pose_impact(model,"explosive",phase)
            points=_append_precise(model,points,seen,unique) if precise else _append_visible(model,points)
    set_preview_impact_side(model,1)
    Art.set_damage(model,3)
    for phase in [0.0,0.25,0.5,0.75]:
        Art.animate_damage(model,phase)
        points=_append_precise(model,points,seen,unique) if precise else _append_visible(model,points)
    Art.set_damage(model,0)
    return points

static func _project_points(projection:Transform3D,points:PackedVector3Array)->Rect2:
    if not projection.is_finite() or points.is_empty():
        return Rect2()
    var lo:=Vector2(INF,INF)
    var hi:=Vector2(-INF,-INF)
    for point in points:
        if not point.is_finite():
            return Rect2()
        var p:Vector3=projection*point
        if not p.is_finite():
            return Rect2()
        lo=lo.min(Vector2(p.x,p.y))
        hi=hi.max(Vector2(p.x,p.y))
    return Rect2(lo,hi-lo)

static func projected(camera:Camera3D,model:Node3D,points:PackedVector3Array)->Rect2:
    if not is_instance_valid(camera) or not is_instance_valid(model) or not camera.is_inside_tree() or not model.is_inside_tree() or points.is_empty():
        return Rect2()
    var transform:Transform3D=camera.global_transform
    if not transform.is_finite() or absf(transform.basis.determinant())<0.000001:
        return Rect2()
    return _project_points(transform.affine_inverse()*model.global_transform,points)

# Preview-only depth precision. Keep the host's original far plane and
# release it when the owning model exits. A stale exit from an earlier
# replacement must not release the incoming model's lease.
const DEPTH_LEASE:StringName=&"m03_preview_depth_lease"
const PREVIEW_FAR:float=20.0
const DEPTH_MARGIN:float=3.0

static func release_depth(camera:Camera3D,owner:int=0)->void:
    if not is_instance_valid(camera) or not camera.has_meta(DEPTH_LEASE):
        return
    var lease:Dictionary=camera.get_meta(DEPTH_LEASE)
    if owner!=0 and int(lease["owner"])!=owner:
        return
    # Respect an explicit external camera change during the lease.
    if is_equal_approx(camera.far,float(lease["applied"])):
        camera.far=float(lease["original"])
    camera.remove_meta(DEPTH_LEASE)

static func _fit_depth(camera:Camera3D,model:Node3D,points:PackedVector3Array)->void:
    if not model.has_meta("m03_art_revision"):
        release_depth(camera)
        return
    # A sphere about the model origin conservatively covers any yaw of
    # the captured physical/effect envelope. Reserve room for D4 descent
    # and unsampled intermediate poses; keep the near plane unchanged.
    var local:Transform3D=camera.global_transform.affine_inverse()*model.global_transform
    var center_depth:float=-local.origin.z
    var radius:float=0.0
    for point in points:
        radius=maxf(radius,(local.basis*point).length())
    if not is_finite(center_depth) or not is_finite(radius) or center_depth+radius+DEPTH_MARGIN>=PREVIEW_FAR or center_depth-radius<=camera.near or camera.near>=PREVIEW_FAR:
        release_depth(camera)
        return
    var owner:int=model.get_instance_id()
    var original:float=camera.far
    if camera.has_meta(DEPTH_LEASE):
        var lease:Dictionary=camera.get_meta(DEPTH_LEASE)
        if is_equal_approx(camera.far,float(lease["applied"])):
            original=float(lease["original"])
            if int(lease["owner"])==owner:
                return
        else:
            camera.remove_meta(DEPTH_LEASE)
    if original<=PREVIEW_FAR:
        return
    camera.set_meta(DEPTH_LEASE,{"owner":owner,"original":original,"applied":PREVIEW_FAR})
    camera.far=PREVIEW_FAR
    model.tree_exiting.connect(func(): release_depth(camera,owner),Object.CONNECT_ONE_SHOT)

static func fit(camera:Camera3D,model:Node3D,viewport:SubViewport,points:PackedVector3Array,zoom:float=1.0)->bool:
    if not is_instance_valid(camera) or not is_instance_valid(model) or not is_instance_valid(viewport) or not camera.is_inside_tree() or not model.is_inside_tree() or camera.get_viewport()!=viewport or model.get_parent()!=viewport or viewport.size.x<=0 or viewport.size.y<=0 or points.is_empty() or not is_finite(zoom):
        return false
    var model_transform:Transform3D=model.global_transform
    if not model_transform.is_finite() or absf(model_transform.basis.determinant())<0.000001:
        return false
    # Compute the complete candidate off-camera. Invalid bounds must never
    # alter the shared camera (not even its projection or zoom).
    var focus:Vector3=model_transform.origin+Vector3(0,0.75,0)
    # The host starts the model at yaw -32 degrees. Looking from +X
    # aligns nearly with the bow and hides the hull length; use the
    # opposite forward quarter to show both bow and flank at rest.
    var next:=Transform3D(Basis.IDENTITY,focus+Vector3(-3.6,3.6,-6.4))
    next=next.looking_at(focus,Vector3.UP)
    var bounds:Rect2=_project_points(next.affine_inverse()*model_transform,points)
    if not bounds.has_area() or not bounds.is_finite():
        return false
    var center:Vector2=bounds.get_center()
    next.origin+=next.basis*Vector3(center.x,center.y,0.0)
    var aspect:float=maxf(0.1,float(viewport.size.x)/float(viewport.size.y))
    var height:float=maxf(bounds.size.y/0.84,bounds.size.x/(0.90*aspect))
    var frame:float=height*aspect if camera.keep_aspect==Camera3D.KEEP_WIDTH else height
    var size:float=maxf(0.5,frame)/clampf(zoom,0.65,2.8)
    if not next.is_finite() or not is_finite(size) or size<=0.0:
        return false
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.global_transform=next
    camera.size=size
    _fit_depth(camera,model,points)
    return true
