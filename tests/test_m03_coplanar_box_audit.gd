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

func _run()->void:
    var args:PackedStringArray=OS.get_cmdline_user_args()
    if args.size()!=1 or not FileAccess.file_exists(args[0]):
        push_error("M03 coplanar audit: missing pinned baseline")
        quit(1)
        return
    var baseline:=GDScript.new()
    baseline.source_code=FileAccess.get_file_as_string(args[0]).replace("class_name TarvokaM03CorvetteV1\n","")
    if baseline.reload()!=OK:
        push_error("M03 coplanar audit: baseline compile failed")
        quit(1)
        return
    var old:Node3D=baseline.call("build",0,13)
    var candidate:Node3D=Art.build(0,13)
    root.add_child(old)
    root.add_child(candidate)
    var before:Dictionary=audit(old)
    var after:Dictionary=audit(candidate)
    check(before["revision"]=="1.33" and after["revision"]=="1.34","exact baseline and candidate revisions")
    check(before["window_corner_pairs"]==20 and before["window_corner_planes"]==48,"original twenty overlapping corner pairs and forty-eight same-facing planes")
    check(after["window_corner_pairs"]==0 and after["window_corner_planes"]==0,"candidate removes every window corner overlap")
    check(before["axis_aligned_opaque_boxes"]==after["axis_aligned_opaque_boxes"],"no added or removed rectangular meshes")
    var removed:Array[String]=[]
    var added:Array[String]=[]
    for key in before["pairs"]:
        if not after["pairs"].has(key):
            removed.append(key)
    for key in after["pairs"]:
        if not before["pairs"].has(key):
            added.append(key)
    removed.sort()
    added.sort()
    check(removed.size()==20 and added.is_empty(),"remove only the twenty known window pairs without introducing others")
    check(before["pairs"].size()==28 and after["pairs"].size()==8,"remaining deck candidates inventoried, not classified as visible defects")
    var folder:String=ProjectSettings.globalize_path("res://build/qa/m03-coplanar-audit")
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"audit output directory")
    var report:=FileAccess.open(folder+"/overlaps.json",FileAccess.WRITE)
    check(report!=null,"audit receipt")
    if report!=null:
        report.store_string(JSON.stringify({"before":before,"after":after,"removed_pairs":removed,"added_pairs":added,"scope":"same-facing coplanar axis-aligned opaque BoxMesh surfaces; candidates only, not visual defects","epsilon":EPS},"  "))
        report.close()
    print("M03 coplanar audit: ",before["pairs"].size()," -> ",after["pairs"].size()," candidate pairs; window corners ",before["window_corner_pairs"]," -> ",after["window_corner_pairs"])
    old.free()
    candidate.free()
    if failures==0:
        print("PASS M03 V1.34 coplanar audit: twenty window corner pairs eliminated, remaining candidates inventoried")
    quit(0 if failures==0 else 1)
