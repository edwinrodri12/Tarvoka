extends SceneTree

# Narrow geometry diagnostic: axis-aligned, opaque, visible BoxMesh
# surfaces in ship space only. Reports candidates, not proven visible
# defects. Shared internal seating faces and rotated/non-box parts are
# outside the scope of this audit.
const Art=preload("res://scripts/ui/M03CorvetteV1.gd")
const EPS:float=0.000001
var failures:int=0

func _initialize()->void:
    call_deferred("_run")

func check(ok:bool,message:String)->void:
    if not ok:
        failures+=1
        push_error("M03 coplanar audit: "+message)

func meshes(node:Node,out:Array[MeshInstance3D])->void:
    if node is MeshInstance3D:
        out.append(node as MeshInstance3D)
    for child in node.get_children():
        meshes(child,out)

func axis_aligned(basis:Basis)->bool:
    for direction in [basis.x,basis.y,basis.z]:
        if direction.length_squared()<EPS:
            return false
        var n:Vector3=direction.normalized()
        var components:int=0
        for i in range(3):
            if absf(n[i])>EPS:
                components+=1
        if components!=1:
            return false
    return true

func opacity(part:MeshInstance3D)->bool:
    var material:Material=part.material_override
    if material==null:
        material=part.get_surface_override_material(0)
    if material==null:
        material=part.mesh.surface_get_material(0)
    return material is StandardMaterial3D and (material as StandardMaterial3D).transparency==BaseMaterial3D.TRANSPARENCY_DISABLED

func rectangle_overlap(a:AABB,b:AABB,axis:int)->float:
    var area:float=1.0
    for i in range(3):
        if i==axis:
            continue
        var width:float=minf(a.end[i],b.end[i])-maxf(a.position[i],b.position[i])
        if width<=EPS:
            return 0.0
        area*=width
    return area

func window_corner(a:String,b:String)->bool:
    var left:String=a.get_file()
    var right:String=b.get_file()
    for group in ["Frente","Lateral"]:
        var h:String="Marco"+group+"H_"
        var v:String="Marco"+group+"V_"
        if left.begins_with(v) and right.begins_with(h):
            var swap:String=left
            left=right
            right=swap
        if left.begins_with(h) and right.begins_with(v):
            return left.trim_prefix(h).get_slice("_",0)==right.trim_prefix(v).get_slice("_",0)
    return false

func audit(model:Node3D)->Dictionary:
    var ship:Node3D=model.get_node("Buque")
    var parts:Array[MeshInstance3D]=[]
    meshes(ship,parts)
    var visible:int=0
    var rotated:int=0
    var nonopaque:int=0
    var nonbox:int=0
    var boxes:Array[Dictionary]=[]
    var inverse:Transform3D=ship.global_transform.affine_inverse()
    for part in parts:
        if not part.is_visible_in_tree():
            continue
        visible+=1
        if not part.mesh is BoxMesh:
            nonbox+=1
            continue
        if not opacity(part):
            nonopaque+=1
            continue
        var transform:Transform3D=inverse*part.global_transform
        if not axis_aligned(transform.basis):
            rotated+=1
            continue
        var bounds:AABB=transform*part.get_aabb()
        boxes.append({"path":str(ship.get_path_to(part)),"bounds":bounds})
    var pairs:Dictionary={}
    var corner_pairs:int=0
    var corner_planes:int=0
    for i in range(boxes.size()):
        var left:Dictionary=boxes[i]
        var a:AABB=left["bounds"]
        for j in range(i+1,boxes.size()):
            var right:Dictionary=boxes[j]
            var b:AABB=right["bounds"]
            var planes:Array[Dictionary]=[]
            for axis in range(3):
                var area:float=rectangle_overlap(a,b,axis)
                if area<=EPS*EPS:
                    continue
                # Same-facing min/min or max/max planes only; opposite
                # mating faces at a butt joint are intentionally ignored.
                if absf(a.position[axis]-b.position[axis])<=EPS:
                    planes.append({"axis":axis,"sign":-1,"area":area})
                if absf(a.end[axis]-b.end[axis])<=EPS:
                    planes.append({"axis":axis,"sign":1,"area":area})
            if planes.is_empty():
                continue
            var names:Array[String]=[left["path"],right["path"]]
            names.sort()
            var corner:bool=window_corner(names[0],names[1])
            pairs[names[0]+" | "+names[1]]={"parts":names,"planes":planes,"window_corner":corner}
            if corner:
                corner_pairs+=1
                corner_planes+=planes.size()
    check(visible==boxes.size()+rotated+nonopaque+nonbox,"complete diagnostic scope accounting")
    return {"revision":model.get_meta("m03_art_revision"),"visible_meshes":visible,"axis_aligned_opaque_boxes":boxes.size(),"excluded_rotated":rotated,"excluded_nonopaque":nonopaque,"excluded_nonbox":nonbox,"window_corner_pairs":corner_pairs,"window_corner_planes":corner_planes,"pairs":pairs}

const AREA_EPS:float=0.00000001
const NORMAL_EPS:float=0.000001

func face(bounds:AABB,transform:Transform3D,axis:int,side:int)->Dictionary:
    var u:int=(axis+1)%3
    var v:int=(axis+2)%3
    var points:=PackedVector3Array()
    for corner in [Vector2i(0,0),Vector2i(1,0),Vector2i(1,1),Vector2i(0,1)]:
        var p:Vector3=bounds.position
        p[axis]=bounds.end[axis] if side>0 else bounds.position[axis]
        p[u]+=bounds.size[u]*corner.x
        p[v]+=bounds.size[v]*corner.y
        points.append(transform*p)
    var n:Vector3=(points[1]-points[0]).cross(points[3]-points[0]).normalized()
    var center:Vector3=(points[0]+points[2])*0.5
    if n.dot(center-transform*bounds.get_center())<0.0:
        n=-n
    return {"points":points,"normal":n,"axis":axis,"side":side}

func signed_area(poly:PackedVector2Array)->float:
    var result:float=0.0
    for i in range(poly.size()):
        result+=poly[i].cross(poly[(i+1)%poly.size()])
    return result*0.5

# Convex polygon clipping in the first actual face's local plane.
# No AABB intersection is used as evidence of a surface overlap.
func clip_convex(subject:PackedVector2Array,cutter:PackedVector2Array)->PackedVector2Array:
    var output:PackedVector2Array=subject
    var orientation:float=1.0 if signed_area(cutter)>0.0 else -1.0
    for i in range(cutter.size()):
        if output.is_empty():
            break
        var a:Vector2=cutter[i]
        var edge:Vector2=cutter[(i+1)%cutter.size()]-a
        var input:PackedVector2Array=output
        output=PackedVector2Array()
        var previous:Vector2=input[input.size()-1]
        var pd:float=edge.cross(previous-a)*orientation
        for current in input:
            var cd:float=edge.cross(current-a)*orientation
            if (pd>=0.0)!=(cd>=0.0):
                var denom:float=pd-cd
                if absf(denom)>0.000000000001:
                    output.append(previous.lerp(current,clampf(pd/denom,0.0,1.0)))
            if cd>=0.0:
                output.append(current)
            previous=current
            pd=cd
    return output

func face_overlap(a:Dictionary,b:Dictionary)->float:
    var n:Vector3=a["normal"]
    var other:Vector3=b["normal"]
    if n.dot(other)<=0.0 or n.cross(other).length()>NORMAL_EPS:
        return 0.0
    var ap:PackedVector3Array=a["points"]
    var bp:PackedVector3Array=b["points"]
    var origin:Vector3=ap[0]
    for p in bp:
        if absf(n.dot(p-origin))>EPS:
            return 0.0
    var u:Vector3=(ap[1]-origin).normalized()
    var v:Vector3=n.cross(u).normalized()
    var pa:=PackedVector2Array()
    var pb:=PackedVector2Array()
    for p in ap:
        pa.append(Vector2(u.dot(p-origin),v.dot(p-origin)))
    for p in bp:
        pb.append(Vector2(u.dot(p-origin),v.dot(p-origin)))
    var overlap:PackedVector2Array=clip_convex(pa,pb)
    if overlap.size()<3:
        return 0.0
    var area:float=absf(signed_area(overlap))
    return area if area>AREA_EPS else 0.0

func self_test()->void:
    var box:=AABB(Vector3.ZERO,Vector3.ONE)
    var original:Dictionary=face(box,Transform3D.IDENTITY,2,1)
    var moved:=Transform3D(Basis.IDENTITY,Vector3(0.5,0.25,0))
    check(absf(face_overlap(original,face(box,moved,2,1))-0.375)<0.000001,"positive partial overlap area")
    check(face_overlap(original,face(box,Transform3D(Basis.IDENTITY,Vector3(1,0,0)),2,1))==0.0,"shared edge has no area")
    check(face_overlap(original,face(box,Transform3D(Basis.IDENTITY,Vector3(0,0,0.0002)),2,1))==0.0,"separated depth planes")
    check(face_overlap(original,face(box,Transform3D(Basis.IDENTITY,Vector3(0,0,1)),2,-1))==0.0,"opposite seating faces")
    var rotated:=Transform3D(Basis(Vector3(1,1,0).normalized(),0.43),Vector3(0.3,-0.2,0.1))
    var first:Dictionary=face(box,rotated,2,1)
    var second:Dictionary=face(box,rotated*moved,2,1)
    check(absf(face_overlap(first,second)-0.375)<0.000001,"rotated partial overlap area")
    check(absf(face_overlap(second,first)-0.375)<0.000001,"symmetric area")
    var scaled:=Transform3D(Basis.from_scale(Vector3(2,0.5,1)),Vector3.ZERO)
    check(absf(face_overlap(face(box,scaled,2,1),face(box,scaled*moved,2,1))-0.375)<0.000001,"nonuniform scale")
    var tilted:=Transform3D(Basis(Vector3.RIGHT,0.02),Vector3.ZERO)
    check(face_overlap(original,face(box,tilted,2,1))==0.0,"intersecting but noncoplanar surfaces")

func oriented_audit(model:Node3D)->Dictionary:
    var ship:Node3D=model.get_node("Buque")
    var parts:Array[MeshInstance3D]=[]
    meshes(ship,parts)
    var inverse:Transform3D=ship.global_transform.affine_inverse()
    var boxes:Array[Dictionary]=[]
    var visible:int=0
    var nonbox:int=0
    var nonopaque:int=0
    var rotated:int=0
    for part in parts:
        if not part.is_visible_in_tree():
            continue
        visible+=1
        if not part.mesh is BoxMesh:
            nonbox+=1
            continue
        if not opacity(part):
            nonopaque+=1
            continue
        var transform:Transform3D=inverse*part.global_transform
        var aligned:bool=axis_aligned(transform.basis)
        rotated+=int(not aligned)
        var faces:Array[Dictionary]=[]
        for axis in range(3):
            for side in [-1,1]:
                faces.append(face(part.get_aabb(),transform,axis,side))
        boxes.append({"path":str(ship.get_path_to(part)),"faces":faces,"aligned":aligned,"bounds":transform*part.get_aabb()})
    var pairs:Dictionary={}
    var aligned_pairs:int=0
    for i in range(boxes.size()):
        var left:Dictionary=boxes[i]
        var lbox:AABB=left["bounds"]
        for j in range(i+1,boxes.size()):
            var right:Dictionary=boxes[j]
            var rbox:AABB=right["bounds"]
            # Inclusive broad phase only; face clipping determines evidence.
            if not lbox.grow(EPS).intersects(rbox.grow(EPS)):
                continue
            var planes:Array[Dictionary]=[]
            for a in left["faces"]:
                for b in right["faces"]:
                    var area:float=face_overlap(a,b)
                    if area>0.0:
                        planes.append({"left_axis":a["axis"],"left_side":a["side"],"right_axis":b["axis"],"right_side":b["side"],"area":area})
            if planes.is_empty():
                continue
            var both_aligned:bool=left["aligned"] and right["aligned"]
            aligned_pairs+=int(both_aligned)
            var names:Array[String]=[left["path"],right["path"]]
            pairs[names[0]+" | "+names[1]]={"parts":names,"both_aligned":both_aligned,"planes":planes}
    check(visible==boxes.size()+nonbox+nonopaque,"complete extended box coverage accounting")
    return {"revision":model.get_meta("m03_art_revision"),"visible_meshes":visible,"opaque_boxes":boxes.size(),"rotated_boxes":rotated,"excluded_nonbox":nonbox,"excluded_nonopaque":nonopaque,"aligned_pairs":aligned_pairs,"pairs":pairs}

func _run()->void:
    self_test()
    var folder:String=ProjectSettings.globalize_path("res://build/qa/m03-coplanar-audit")
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"audit output directory")
    var variants:Array[Dictionary]=[]
    for faction in range(-1,8):
        var model:Node3D=Art.build(faction,13)
        root.add_child(model)
        var aligned:Dictionary=audit(model)
        var oriented:Dictionary=oriented_audit(model)
        check(str(aligned["revision"]).length()>0 and aligned["revision"]==oriented["revision"],"actual authored revision")
        check(int(aligned["axis_aligned_opaque_boxes"])>=182 and int(oriented["opaque_boxes"])>=212,"preserve audited box coverage; review legitimate changes explicitly")
        check(aligned["pairs"].is_empty() and oriented["aligned_pairs"]==0,"aligned regression guard remains clean")
        check(oriented["pairs"].is_empty(),"no same-facing coplanar candidate pairs in faction %d: %s"%[faction,str(oriented["pairs"].keys())])
        check(aligned["window_corner_pairs"]==0 and aligned["window_corner_planes"]==0,"no recurrent window corner overlaps")
        check(oriented["opaque_boxes"]==aligned["axis_aligned_opaque_boxes"]+aligned["excluded_rotated"] and oriented["rotated_boxes"]==aligned["excluded_rotated"],"aligned and oriented coverage reconciled")
        if aligned["revision"]=="1.35":
            check(aligned["axis_aligned_opaque_boxes"]==182 and oriented["opaque_boxes"]==212 and oriented["visible_meshes"]==297 and oriented["rotated_boxes"]==30 and oriented["excluded_nonbox"]==85 and oriented["excluded_nonopaque"]==0,"exact V1.35 scope")
        variants.append({"faction":faction,"aligned":aligned,"oriented":oriented})
        model.free()
    check(variants.size()==9,"neutral and all eight factions")
    var report:=FileAccess.open(folder+"/overlaps.json",FileAccess.WRITE)
    check(report!=null,"audit receipt")
    if report!=null:
        report.store_string(JSON.stringify({"variants":variants,"plane_epsilon":EPS,"normal_epsilon":NORMAL_EPS,"area_epsilon":AREA_EPS,"scope":"actual oriented opaque BoxMesh faces in LOD13; positive-area same-facing coplanar surfaces only; nonbox excluded; aligned and oriented checks run in one process"},"  "))
        report.close()
    if failures==0:
        print("PASS M03 coplanar regression: nine factions, 212 or more audited boxes each, eight geometric controls and no overlapping same-facing planes")
    quit(0 if failures==0 else 1)
