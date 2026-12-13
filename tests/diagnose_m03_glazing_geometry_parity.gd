extends SceneTree
# Actual factory geometry parity, independent of the raster comparison.
const Art=preload("res://scripts/ui/M03CorvetteV1.gd")
const OUT:="res://build/qa/m03-tactical-glazing-geometry/"
const TARGETS:=["Ventana_-1","Ventana_0","Ventana_1","CristalLateral_-1","CristalLateral_1"]
var failures:int=0
var rows:Array[Dictionary]=[]

func _initialize()->void:
    call_deferred("_run")

func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        push_error("M03 glazing geometry: "+label)

func expected_geometry(ship:Node3D,labels:Array)->Dictionary:
    var vertices:=PackedVector3Array()
    var normals:=PackedVector3Array()
    var faces:=PackedVector3Array()
    for label in labels:
        var part:=ship.get_node_or_null(str(label)) as MeshInstance3D
        if part==null or part.mesh==null:
            check(false,"missing ordinary source "+str(label))
            continue
        var arrays:Array=part.mesh.surface_get_arrays(0)
        var v:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
        var n:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
        var idx:PackedInt32Array=arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
        var count:int=v.size() if idx.is_empty() else idx.size()
        check(n.size()==v.size() and count%3==0,"ordinary source triangles and normals")
        for i in range(count):
            var k:int=i if idx.is_empty() else idx[i]
            vertices.append(part.transform*v[k])
            # These five authored boxes are translated only: no lossy
            # rotation, shear, scaling or normal transformation is needed.
            check(part.transform.basis==Basis.IDENTITY,"glazing source is translation only")
            normals.append(n[k])
        for vertex in part.mesh.get_faces():
            faces.append(part.transform*vertex)
    return {"vertices":vertices,"normals":normals,"faces":faces}

func retained(model:Node3D)->Dictionary:
    var result:Dictionary={}
    for child in model.find_children("*","MeshInstance3D",true,false):
        var part:=child as MeshInstance3D
        var path:String=str(model.get_path_to(part))
        if path=="Buque/LoteEstatico_0" or (path.begins_with("Buque/") and path.count("/")==1 and str(part.name) in TARGETS):
            continue
        # Comparing separate real factories: resource IDs can differ;
        # exact local geometry and visibility may not.
        if part.mesh==null:
            check(false,"missing retained mesh")
            continue
        result[path]=[part.mesh.get_faces(),part.transform,part.visible,part.is_visible_in_tree()]
    return result

func _run()->void:
    var model_pairs:Array[Node3D]=[]
    var meshes:Dictionary={}
    var materials:Dictionary={}
    for faction in range(-1,8):
        for lod in [6,8]:
            var ordinary:Node3D=Art.build(faction,lod)
            var tactical:Node3D=Art.build_tactical(faction,lod)
            root.add_child(ordinary)
            root.add_child(tactical)
            model_pairs.append(ordinary)
            model_pairs.append(tactical)
            var ordinary_ship:Node3D=ordinary.get_node("Buque")
            var tactical_ship:Node3D=tactical.get_node("Buque")
            var batch:=tactical_ship.get_node_or_null("LoteEstatico_0") as MeshInstance3D
            check(tactical.get_meta("m03_tactical_glazing_batched",false)==true and batch!=null and batch.mesh!=null,"actual tactical factory batch")
            if batch==null or batch.mesh==null:
                continue
            var labels:Array=batch.get_meta("m03_static_batch_sources",[])
            check(labels.size()==5 and TARGETS.all(func(n):return n in labels),"exact source set")
            var expected:Dictionary=expected_geometry(ordinary_ship,labels)
            var actual:Array=batch.mesh.surface_get_arrays(0)
            var actual_v:PackedVector3Array=actual[Mesh.ARRAY_VERTEX]
            var actual_n:PackedVector3Array=actual[Mesh.ARRAY_NORMAL]
            check(batch.transform==Transform3D.IDENTITY and actual_v==expected["vertices"],"exact ship-local vertex order")
            check(actual_n==expected["normals"],"exact authored normals")
            check(batch.mesh.get_faces()==expected["faces"] and actual_v.size()==180,"exact oriented triangle positions")
            check(batch.material_override!=null and batch.material_override is StandardMaterial3D,"model local glass material")
            meshes[batch.mesh.get_instance_id()]=true
            if batch.material_override!=null:
                materials[batch.material_override.get_instance_id()]=true
            var ordinary_material:StandardMaterial3D=(ordinary_ship.get_node("Ventana_0") as MeshInstance3D).material_override as StandardMaterial3D
            var batch_material:StandardMaterial3D=batch.material_override as StandardMaterial3D
            if batch_material!=null and ordinary_material!=null:
                check(batch_material.albedo_color==ordinary_material.albedo_color and batch_material.roughness==ordinary_material.roughness and batch_material.metallic==ordinary_material.metallic,"authored glass finish exact")
            var initial:Dictionary=retained(tactical)
            var modes:Array=[[0,0.0],[1,0.0],[2,0.0],[3,0.0],[4,0.0],[4,0.5],[4,1.0],[0,0.0]]
            for index in range(modes.size()):
                var state:Array=modes[index]
                check(Art.set_damage(ordinary,state[0],state[1]) and Art.set_damage(tactical,state[0],state[1]),"damage transition")
                check(ordinary_ship.transform==tactical_ship.transform and ordinary_ship.visible==tactical_ship.visible,"exact sink and restore transform")
                check(retained(ordinary)==retained(tactical),"all non-glazing physical and FX geometry/visibility exact")
                check(batch.mesh.get_faces()==expected["faces"],"immutable batch through damage")
                check(batch.is_visible_in_tree()==ordinary_ship.is_visible_in_tree(),"batch inherits ship visibility")
                if index==7:
                    check(retained(tactical)==initial,"exact tactical restoration")
                rows.append({"faction":faction,"lod":lod,"index":index,"stage":state[0],"phase":state[1],"batch_vertices":actual_v.size(),"triangles":int(actual_v.size()/3),"ship_visible":tactical_ship.visible})
    check(rows.size()==144,"18 actual model pairs x eight states")
    check(meshes.size()==1,"one immutable geometry resource across all faction and LOD variants")
    check(materials.size()==18,"separate per-model glass materials")
    var path:String=ProjectSettings.globalize_path(OUT)
    check(DirAccess.dir_exists_absolute(path) or DirAccess.make_dir_recursive_absolute(path)==OK,"output directory")
    var f:=FileAccess.open(OUT+"receipt.json",FileAccess.WRITE)
    check(f!=null,"report")
    if f!=null:
        f.store_string(JSON.stringify({"revision":"1.39","states":rows,"model_pairs":18,"shared_batch_meshes":meshes.size(),"model_local_materials":materials.size(),"failures":failures},"  "))
        f.close()
    for model in model_pairs:
        model.free()
    if failures==0:
        print("PASS M03 glazing exact geometry: 18 model pairs, 144 states, exact vertices and normals, one shared mesh and 18 local materials")
    quit(0 if failures==0 else 1)
