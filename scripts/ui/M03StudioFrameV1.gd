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
        for i in range(8):
            var p:Vector3=local*bounds.get_endpoint(i)
            if p.is_finite():
                points.append(p)
    return points

# Measure only a fresh, unattached-to-controls model. Do not measure a
# descending D4 wreck or alter a currently playing inspection animation.
static func capture_new_model(model:Node3D)->PackedVector3Array:
    if not is_instance_valid(model) or not model.is_inside_tree() or not model.has_meta("m03_art_revision") or int(model.get_meta("m03_damage",-1))!=0:
        return PackedVector3Array()
    var points:=PackedVector3Array()
    Art.set_damage(model,0)
    for phase in [0.0,0.25,0.5,0.75]:
        Art.pose(model,"move",phase)
        points=_append_visible(model,points)
    for phase in [0.18,0.25,0.36]:
        Art.pose(model,"attack",phase)
        points=_append_visible(model,points)
    Art.pose(model,"idle",0.0)
    for phase in [0.10,0.25,0.50]:
        Art.pose_impact(model,"explosive",phase)
        points=_append_visible(model,points)
    Art.set_damage(model,3)
    for phase in [0.0,0.25,0.5,0.75]:
        Art.animate_damage(model,phase)
        points=_append_visible(model,points)
    Art.set_damage(model,0)
    return points

static func projected(camera:Camera3D,model:Node3D,points:PackedVector3Array)->Rect2:
    if not is_instance_valid(camera) or not is_instance_valid(model) or points.is_empty():
        return Rect2()
    var projection:Transform3D=camera.global_transform.affine_inverse()*model.global_transform
    var lo:=Vector2(INF,INF)
    var hi:=Vector2(-INF,-INF)
    for point in points:
        if not point.is_finite():
            return Rect2()
        var p:Vector3=projection*point
        lo=lo.min(Vector2(p.x,p.y))
        hi=hi.max(Vector2(p.x,p.y))
    return Rect2(lo,hi-lo)

static func fit(camera:Camera3D,model:Node3D,viewport:SubViewport,points:PackedVector3Array,zoom:float=1.0)->bool:
    if not is_instance_valid(camera) or not is_instance_valid(model) or not is_instance_valid(viewport) or not camera.is_inside_tree() or not model.is_inside_tree() or model.get_parent()!=viewport or viewport.size.x<=0 or viewport.size.y<=0 or points.is_empty() or not is_finite(zoom):
        return false
    for p in points:
        if not p.is_finite():
            return false
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    var focus:Vector3=model.global_position+Vector3(0,0.75,0)
    camera.global_position=focus+Vector3(5,3.8,-6.2)
    camera.look_at(focus,Vector3.UP)
    var bounds:Rect2=projected(camera,model,points)
    if not bounds.has_area():
        return false
    var center:Vector2=bounds.get_center()
    camera.global_position+=camera.global_transform.basis*Vector3(center.x,center.y,0.0)
    var aspect:float=maxf(0.1,float(viewport.size.x)/float(viewport.size.y))
    var height:float=maxf(bounds.size.y/0.76,bounds.size.x/(0.84*aspect))
    var frame:float=height*aspect if camera.keep_aspect==Camera3D.KEEP_WIDTH else height
    camera.size=maxf(0.5,frame)/clampf(zoom,0.65,2.8)
    return true
