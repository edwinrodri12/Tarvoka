extends SceneTree
# Diagnostic only: export actual opaque triangle coordinates in ship space.
# Do not claim visible defects or change production geometry.
const Art=preload("res://scripts/ui/M03CorvetteV1.gd")
var failures:int=0

func _initialize()->void:
    call_deferred("_run")

func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        push_error("M03 triangle inventory: "+label)

func opaque(part:MeshInstance3D)->bool:
    if part.mesh==null or part.mesh.get_surface_count()==0:
        return false
    for s in range(part.mesh.get_surface_count()):
        var mat:Material=part.get_active_material(s)
        if not mat is StandardMaterial3D or (mat as StandardMaterial3D).transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED:
            return false
    return true

func inventory(model:Node3D)->Dictionary:
    var ship:Node3D=model.get_node("Buque")
    var inverse:Transform3D=ship.global_transform.affine_inverse()
    var parts:Array[Dictionary]=[]
    var excluded:Array[Dictionary]=[]
    var visible:int=0
    var triangles:int=0
    for node in ship.find_children("*","MeshInstance3D",true,false):
        var part:=node as MeshInstance3D
        if not part.is_visible_in_tree():
            continue
        visible+=1
        var path:String=str(ship.get_path_to(part))
        if not opaque(part):
            excluded.append({"path":path,"reason":"not entirely opaque standard material or missing mesh"})
            continue
        var faces:PackedVector3Array=part.mesh.get_faces()
        if faces.is_empty() or faces.size()%3!=0:
            excluded.append({"path":path,"reason":"no triangle faces"})
            continue
        var transform:Transform3D=inverse*part.global_transform
        var coords:Array[Array]=[]
        for p in faces:
            var actual:Vector3=transform*p
            check(actual.is_finite(),"finite ship coordinate "+path)
            coords.append([actual.x,actual.y,actual.z])
        triangles+=int(coords.size()/3)
        parts.append({"path":path,"box":part.mesh is BoxMesh,"type":part.mesh.get_class(),"vertices":coords})
    check(visible==parts.size()+excluded.size(),"complete visible ship coverage")
    return {"visible":visible,"included":parts.size(),"triangles":triangles,"excluded":excluded,"parts":parts}

func _run()->void:
    var groups:Dictionary={}
    var variants:Array[Dictionary]=[]
    for faction in range(-1,8):
        var model:Node3D=Art.build(faction,13)
        root.add_child(model)
        check(str(model.get_meta("m03_art_revision"))=="1.39","authored V1.39")
        var actual:Dictionary=inventory(model)
        var payload:String=JSON.stringify(actual,"",true,true)
        var key:String=payload.sha256_text()
        if not groups.has(key):
            groups[key]=payload
        variants.append({"faction":faction,"revision":model.get_meta("m03_art_revision"),"geometry_sha256":key})
        model.free()
    check(variants.size()==9,"neutral and eight factions")
    var folder:String=ProjectSettings.globalize_path("res://build/qa/m03-nonbox-coplanar")
    check(DirAccess.dir_exists_absolute(folder) or DirAccess.make_dir_recursive_absolute(folder)==OK,"output directory")
    var report:=FileAccess.open(folder+"/triangle-inventory.json",FileAccess.WRITE)
    check(report!=null,"report file")
    if report!=null:
        report.store_string(JSON.stringify({"schema":1,"scope":"LOD13 D0 visible Buque, actual opaque triangle geometry, no effects or compact batching","variants":variants,"groups":groups}))
        report.close()
    if failures==0:
        print("PASS M03 actual triangle inventory: nine variants, ",groups.size()," unique geometries")
    quit(0 if failures==0 else 1)
