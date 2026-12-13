extends SceneTree
# Physical meshes only; animated fire, smoke, wake and impact are excluded.
# Record exact authored coordinates before the ship-level sinking transform.
const Art=preload("res://scripts/ui/M03CorvetteV1.gd")
const OUT:="res://build/qa/m03-physical-lod-matrix/"
var failures:int=0
var expected_revision:String=""
var groups:Dictionary={}
var geometry_rows:Array[Dictionary]=[]

func _initialize()->void:
    call_deferred("_run")

func check(ok:bool,message:String)->void:
    if not ok:
        failures+=1
        push_error("M03 physical LOD matrix: "+message)

func effect(path:String)->bool:
    return path.begins_with("Dano/Fuego/") or path.begins_with("Dano/Humo/") or path.begins_with("Impacto/") or path.begins_with("TorreProa/DestelloProa/")

func ship_transform(part:MeshInstance3D,ship:Node3D)->Transform3D:
    var result:Transform3D=part.transform
    var parent:Node=part.get_parent()
    while parent!=ship:
        if not parent is Node3D:
            check(false,"physical mesh lacks ship ancestry")
            return Transform3D.IDENTITY
        result=(parent as Node3D).transform*result
        parent=parent.get_parent()
    return result

func inventory(model:Node3D)->Dictionary:
    var ship:Node3D=model.get_node("Buque")
    var parts:Array[Dictionary]=[]
    var excluded:Array[Dictionary]=[]
    var visible:int=0
    var triangles:int=0
    for child in ship.find_children("*","MeshInstance3D",true,false):
        var part:=child as MeshInstance3D
        if not part.is_visible_in_tree():
            continue
        visible+=1
        var path:String=str(ship.get_path_to(part))
        if effect(path):
            excluded.append({"path":path,"reason":"animated effect"})
            continue
        var opaque:bool=part.mesh!=null and part.mesh.get_surface_count()>0
        if opaque:
            for surface in range(part.mesh.get_surface_count()):
                var mat:=part.get_active_material(surface) as StandardMaterial3D
                if mat==null or mat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED:
                    opaque=false
                    break
        if not opaque:
            excluded.append({"path":path,"reason":"unexpected nonopaque physical mesh"})
            check(false,"nonopaque physical mesh "+path)
            continue
        var faces:PackedVector3Array=part.mesh.get_faces()
        if faces.is_empty() or faces.size()%3!=0:
            excluded.append({"path":path,"reason":"missing triangle faces"})
            check(false,"missing physical triangle faces "+path)
            continue
        var transform:Transform3D=ship_transform(part,ship)
        var coords:Array[Array]=[]
        for p in faces:
            var actual:Vector3=transform*p
            check(actual.is_finite(),"finite physical coordinate "+path)
            coords.append([actual.x,actual.y,actual.z])
        triangles+=int(coords.size()/3)
        parts.append({"path":path,"box":part.mesh is BoxMesh,"type":part.mesh.get_class(),"vertices":coords})
    check(visible==parts.size()+excluded.size(),"complete visible mesh inventory")
    return {"visible":visible,"included":parts.size(),"triangles":triangles,"excluded":excluded,"parts":parts}

func record(model:Node3D,faction:int,lod:int,compact:bool,label:String,stage:int,phase:float)->String:
    check(Art.set_damage(model,stage,phase),"actual authored damage transition")
    var ship:Node3D=model.get_node("Buque")
    var data:Dictionary=inventory(model)
    var payload:String=JSON.stringify(data,"",true,true)
    var key:String=payload.sha256_text()
    if not groups.has(key):
        groups[key]=payload
    check(int(model.get_meta("m03_damage"))==stage,"damage receipt")
    check(ship.visible==(stage!=4 or phase<1.0),"actual sink visibility")
    if stage==4:
        check(is_equal_approx(ship.position.y,-2.1*smoothstep(0.0,1.0,phase)) and is_equal_approx(ship.rotation.z,0.32*phase) and is_equal_approx(ship.rotation.x,0.18*phase),"actual sink transform")
    else:
        check(ship.position==Vector3.ZERO and ship.rotation==Vector3.ZERO,"restored ship transform")
    check((model.get_node("Estela") as Node3D).visible==false,"idle wake")
    geometry_rows.append({"faction":faction,"lod":lod,"compact":compact,"label":label,"stage":stage,"phase":phase,
        "revision":model.get_meta("m03_art_revision"),"geometry_sha256":key,"triangles":data["triangles"],"physical_meshes":data["included"],"visible":data["visible"]})
    return key

func _run()->void:
    expected_revision=OS.get_environment("M03_EXPECTED_REVISION")
    if expected_revision.is_empty():
        push_error("M03 physical LOD matrix: missing independent authored revision")
        quit(1)
        return
    for faction in range(-1,8):
        for lod in [6,8,13]:
            for compact in ([false,true] if lod==13 else [false]):
                var model:Node3D=Art.build(faction,lod,compact)
                root.add_child(model)
                check(model.get_meta("m03_art_revision")==expected_revision and int(model.get_meta("m03_lod"))==lod and int(model.get_meta("m03_faction"))==faction,"actual factory identity")
                var initial:String=record(model,faction,lod,compact,"D0",0,0.0)
                record(model,faction,lod,compact,"D1",1,0.0)
                record(model,faction,lod,compact,"D2",2,0.0)
                record(model,faction,lod,compact,"D3",3,0.0)
                var wreck:String=record(model,faction,lod,compact,"D4-start",4,0.0)
                check(record(model,faction,lod,compact,"D4-mid",4,0.5)==wreck,"sink pose does not mutate physical local geometry")
                record(model,faction,lod,compact,"D4-end",4,1.0)
                check(record(model,faction,lod,compact,"D0-restored",0,0.0)==initial,"exact physical damage restoration")
                model.free()
    check(geometry_rows.size()==288,"36 models x 8 states")
    var path:String=ProjectSettings.globalize_path(OUT)
    check(DirAccess.dir_exists_absolute(path) or DirAccess.make_dir_recursive_absolute(path)==OK,"output directory")
    var f:=FileAccess.open(OUT+"matrix.json",FileAccess.WRITE)
    check(f!=null,"report")
    if f!=null:
        f.store_string(JSON.stringify({"schema":1,"scope":"M03 V%s physical opaque ship coordinates, FX excluded, ordinary and compact; three LODs and natural damage states"%expected_revision,"rows":geometry_rows,"groups":groups}))
        f.close()
    if failures==0:
        print("PASS M03 physical matrix: 288 states, 36 exact damage restorations, ",groups.size()," unique inventories")
    quit(0 if failures==0 else 1)
