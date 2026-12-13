extends "res://tests/test_a08_integral_bastion_matrix.gd"
const Production=preload("res://scripts/ui/A08ProductionArt.gd")
const PROBES:Dictionary={"bottom":[[444,179],[585,317],[564,328]],"front":[[425,444],[540,444],[425,447],[540,449]],"left":[[282,348],[384,374],[182,382]],"rear":[[425,444],[540,444],[425,447],[540,449]],"right":[[726,352],[595,400]],"top":[[314,350],[651,350],[289,361],[676,361],[264,372],[701,372],[240,563]]}
func hits(actor:Node3D,camera:Camera3D,pixel:Vector2)->Array[Dictionary]:
    var origin:Vector3=camera.project_ray_origin(pixel)
    var direction:Vector3=camera.project_ray_normal(pixel)
    var rows:Array[Dictionary]=[]
    for node in actor.find_children("*","MeshInstance3D",true,false):
        var part:=node as MeshInstance3D
        if not part.is_visible_in_tree() or part.mesh==null:continue
        for surface in range(part.mesh.get_surface_count()):
            var arrays:Array=part.mesh.surface_get_arrays(surface)
            var verts:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
            var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
            var count:int=indices.size() if not indices.is_empty() else verts.size()
            for i in range(0,count,3):
                var a:Vector3=part.to_global(verts[indices[i] if not indices.is_empty() else i])
                var b:Vector3=part.to_global(verts[indices[i+1] if not indices.is_empty() else i+1])
                var c:Vector3=part.to_global(verts[indices[i+2] if not indices.is_empty() else i+2])
                var normal:Vector3=(c-a).cross(b-a).normalized()
                if normal.dot(direction)>=0:continue
                var point:Variant=Geometry3D.ray_intersects_triangle(origin,direction,a,b,c)
                if point==null:continue
                var ab:Vector3=b-a
                var ac:Vector3=c-a
                var ap:Vector3=point-a
                var denom:float=ab.dot(ab)*ac.dot(ac)-ab.dot(ac)*ab.dot(ac)
                if denom<=0.0:continue
                var u:float=(ac.dot(ac)*ap.dot(ab)-ab.dot(ac)*ap.dot(ac))/denom
                var v:float=(ab.dot(ab)*ap.dot(ac)-ab.dot(ac)*ap.dot(ab))/denom
                rows.append({"path":str(actor.get_path_to(part)),"triangle":i/3,"distance":origin.distance_to(point),"min_barycentric":minf(1.0-u-v,minf(u,v)),"position":[point.x,point.y,point.z],"normal":[normal.x,normal.y,normal.z]})
    rows.sort_custom(func(a:Dictionary,b:Dictionary)->bool:return a["distance"]<b["distance"])
    return rows.slice(0,6)
func _run()->void:
    root.size=Vector2i(1280,720)
    var folder:String=ProjectSettings.globalize_path("res://build/qa/a08-production-depth")
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"output")
    var studio:=load("res://scenes/UnitArtStudioWeb.tscn").instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    var roles:=studio.get("role_picker") as OptionButton
    roles.select(Models.ROLES.find("bomber"))
    roles.item_selected.emit(roles.selected)
    await process_frame
    studio.set_process(false)
    var actor:=studio.get("model_root") as Node3D
    actor.rotation_degrees.y=0
    check(Production.valid(actor) and actor.has_meta(Production.FLAG),"actual official model")
    var viewport:=studio.get("preview") as SubViewport
    var camera:=studio.get("camera") as Camera3D
    var reference:=_world_corners(actor)
    var bounds:=AABB(reference[0],Vector3.ZERO)
    for p in reference:bounds=bounds.expand(p)
    var center:Vector3=bounds.get_center()
    var distance:float=maxf(8.0,bounds.size.length()*3.0)
    var aspect:float=float(viewport.size.x)/float(viewport.size.y)
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.keep_aspect=Camera3D.KEEP_HEIGHT
    camera.current=true
    camera.near=0.05
    camera.far=maxf(100.0,distance*3.0)
    var report:Dictionary={}
    for i in range(ANGLES.size()):
        var angle:String=ANGLES[i]
        if not PROBES.has(angle):continue
        var direction:Vector3=DIRS[i].normalized()
        camera.global_position=center+direction*distance
        camera.look_at(center,Vector3.FORWARD if absf(direction.y)>0.99 else Vector3.UP)
        var half_x:float=0.0
        var half_y:float=0.0
        for p in reference:
            var local:Vector3=camera.to_local(p)
            half_x=maxf(half_x,absf(local.x))
            half_y=maxf(half_y,absf(local.y))
        camera.size=2.0*maxf(half_y,half_x/aspect)*1.18
        var samples:Array[Dictionary]=[]
        for pixel in PROBES[angle]:
            for shift in [Vector2(0.5,0.5),Vector2(0.25,0.25),Vector2(0.75,0.75),Vector2(0.25,0.75),Vector2(0.75,0.25)]:
                var p:Vector2=Vector2(pixel[0],pixel[1])+Vector2(shift)
                samples.append({"pixel":pixel,"shift":[shift.x,shift.y],"hits":hits(actor,camera,p)})
        report[angle]={"camera":str(camera.global_transform),"size":camera.size,"samples":samples}
    var f:=FileAccess.open(folder+"/receipt.json",FileAccess.WRITE)
    check(f!=null,"receipt")
    if f!=null:
        f.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"viewport":[viewport.size.x,viewport.size.y],"angles":report,"failures":failures},"  "))
        f.close()
    studio.queue_free()
    await process_frame
    if failures==0:print("PASS A08 DEPTH PROBE: actual rays and exact surface array intersections")
    quit(0 if failures==0 else 1)
