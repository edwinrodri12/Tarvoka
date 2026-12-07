extends SceneTree

# G13 V16 GPU instancing acceptance: ensure actual rendered draw objects
# fall by 27, not merely renaming nodes or deleting important art pieces.
const Models=preload("res://scripts/ui/UnitModels3D.gd")
const G13=preload("res://scripts/ui/G13MobileAirDefenseV1.gd")
const Batches=preload("res://scripts/ui/G13StaticBatchV16.gd")
const G13AA = preload("res://scripts/ui/G13MobileAirDefenseV1.gd")
const G13DetailV2 = preload("res://scripts/ui/G13DetailV2.gd")
const G13UndercarriageV6 = preload("res://scripts/ui/G13UndercarriageV6.gd")
const G13SurfaceV8 = preload("res://scripts/ui/G13SurfaceFinishV8.gd")
const G13SilhouetteV10 = preload("res://scripts/ui/G13SilhouetteV10.gd")
const G13CabRearV11 = preload("res://scripts/ui/G13CabRearFinishV11.gd")
const G13BodyFinishV11 = preload("res://scripts/ui/G13BodyFinishV11.gd")
const G13MechanicalV12 = preload("res://scripts/ui/G13MechanicalFinishV12.gd")
const G13SurfaceV13 = preload("res://scripts/ui/G13SurfaceFinishV13.gd")
const G13SensorsV14 = preload("res://scripts/ui/G13SensorSculptV14.gd")
const G13TurretV15 = preload("res://scripts/ui/G13TurretFinishV15.gd")
const G13BatchesV16 = preload("res://scripts/ui/G13StaticBatchV16.gd")
const V69=preload("res://scripts/ui/G13MuzzleMountFinishV69.gd")
var failures:int=0

func check(ok:bool,reason:String)->void:
    if not ok:
        failures+=1
        push_error("G13 V16: "+reason)

func _visible_draws(node:Node,parent_visible:bool=true)->int:
    var visible_here:bool=parent_visible
    if node is Node3D:
        visible_here=visible_here and (node as Node3D).visible
    if not visible_here:
        return 0
    var draws:int=1 if node is MeshInstance3D or node is MultiMeshInstance3D else 0
    for child in node.get_children():
        draws+=_visible_draws(child,visible_here)
    return draws

func _triangles(mesh:Mesh)->int:
    if mesh==null:
        return 0
    var value:int=0
    for i in range(mesh.get_surface_count()):
        var a:Array=mesh.surface_get_arrays(i)
        var ix:Variant=a[Mesh.ARRAY_INDEX]
        var vs:Variant=a[Mesh.ARRAY_VERTEX]
        if ix is PackedInt32Array and ix.size()>0:
            value+=int(ix.size()/3)
        elif vs is PackedVector3Array:
            value+=int(vs.size()/3)
    return value

func _visible_triangles(node:Node,parent_visible:bool=true)->int:
    var visible_here:bool=parent_visible
    if node is Node3D:
        visible_here=visible_here and (node as Node3D).visible
    if not visible_here:
        return 0
    var count:int=0
    if node is MeshInstance3D:
        count+=_triangles((node as MeshInstance3D).mesh)
    elif node is MultiMeshInstance3D:
        var mm:MultiMesh=(node as MultiMeshInstance3D).multimesh
        if mm!=null:
            count+=_triangles(mm.mesh)*mm.instance_count
    for child in node.get_children():
        count+=_visible_triangles(child,visible_here)
    return count

func _initialize()->void:
    call_deferred("_run")

# Native factory prefix reproduced in #1374, not a mocked mesh.
func _historical_v16(faction:int)->Node3D:
    var model:=Node3D.new()
    model.name="Modelo3D_aa_mobile"
    var paint:Color=Models.faction_paint_color(faction)
    if not G13AA.build(model,paint,true):
        push_error("G13 V16 fixture base failed")
        model.free()
        return null
    if not G13DetailV2.apply(model,paint):
        push_error("G13 V16 fixture stage failed: G13DetailV2")
        model.free()
        return null
    if not G13UndercarriageV6.install(model):
        push_error("G13 V16 fixture stage failed: G13UndercarriageV6")
        model.free()
        return null
    if not G13SurfaceV8.apply(model,paint):
        push_error("G13 V16 fixture stage failed: G13SurfaceV8")
        model.free()
        return null
    if not G13SilhouetteV10.apply(model):
        push_error("G13 V16 fixture stage failed: G13SilhouetteV10")
        model.free()
        return null
    if not G13CabRearV11.install(model):
        push_error("G13 V16 fixture stage failed: G13CabRearV11")
        model.free()
        return null
    if not G13BodyFinishV11.apply(model):
        push_error("G13 V16 fixture stage failed: G13BodyFinishV11")
        model.free()
        return null
    if not G13MechanicalV12.install(model):
        push_error("G13 V16 fixture stage failed: G13MechanicalV12")
        model.free()
        return null
    if not G13SurfaceV13.apply(model):
        push_error("G13 V16 fixture stage failed: G13SurfaceV13")
        model.free()
        return null
    if not G13SensorsV14.apply(model):
        push_error("G13 V16 fixture stage failed: G13SensorsV14")
        model.free()
        return null
    if not G13TurretV15.apply(model):
        push_error("G13 V16 fixture stage failed: G13TurretV15")
        model.free()
        return null
    if not G13BatchesV16.apply(model):
        push_error("G13 V16 fixture stage failed: G13BatchesV16")
        model.free()
        return null
    return model

func _check_current_factory(faction:int)->void:
    var current:=Models.build("aa_mobile",faction,true,13)
    check(current!=null,"current factory hero exists")
    if current==null:
        return
    check(bool(current.get_meta(Batches.FLAG,false)) and bool(current.get_meta(V69.FLAG,false)),
        "current factory retains V16 lineage and latest V69 finish")
    var sources:Array=current.get_meta(Batches.META_SOURCES,[])
    var groups:Array=current.get_meta(Batches.META_GROUPS,[])
    check(sources.size()==44 and groups.size()==17 and
        int(current.get_meta(Batches.META_SAVED,0))==27,
        "original V16 receipt retained on current hero")
    for name in groups:
        var group:=current.find_child(str(name),true,false) as MultiMeshInstance3D
        check(group!=null and group.multimesh!=null,
            "current hero retains original GPU batch resource "+str(name))
    var draws:int=Models.inspect_meshes(current)
    for kind in ["move","scan","attack_air","attack_ground"]:
        check(Models.pose_model("aa_mobile",current,kind,0.43,Vector2i(1,0)),
            "current factory animation "+kind)
        check(Models.inspect_meshes(current)==draws,"current animation does not allocate geometry")
    Models.restore_model_pose("aa_mobile",current)
    check(Models.inspect_meshes(current)==draws,"current restore preserves mesh count")
    current.free()

func _run()->void:
    var expected_reduction:int=27
    var first_faction:Color=Color.WHITE
    for faction in range(8):
        _check_current_factory(faction)
        var model:=_historical_v16(faction)
        check(model!=null,"hero construction faction "+str(faction))
        if model==null:
            continue
        check(bool(model.get_meta(Batches.FLAG,false)),
            "real V16 batch is installed for faction "+str(faction))
        var source_names:Array=model.get_meta(Batches.META_SOURCES,[])
        var batches:Array=model.get_meta(Batches.META_GROUPS,[])
        check(source_names.size()==44 and batches.size()==17,
            "V16 covers exactly 44 repeated parts in 17 GPU MultiMeshes")
        check(int(model.get_meta(Batches.META_SAVED,0))==expected_reduction,
            "GPU draw-object savings should be exactly 27")
        var rendered:int=_visible_draws(model)
        var triangles:int=_visible_triangles(model)
        for spec in Batches._specs():
            var name:String=str(spec["name"])
            var mm_node:=model.find_child(name,true,false) as MultiMeshInstance3D
            check(mm_node!=null and mm_node.visible and mm_node.multimesh!=null,
                "all 17 batches are real visible GPU MultiMeshes")
            if mm_node==null or mm_node.multimesh==null:
                continue
            var mm:MultiMesh=mm_node.multimesh
            var entries:Array=spec["parts"]
            check(mm.instance_count==entries.size(),
                "instance count matches every original GPU source")
            for i in range(entries.size()):
                var original:=model.find_child(str(entries[i]),true,false) as MeshInstance3D
                check(original!=null and not original.visible,
                    "original named part retained but hidden after batching")
                if original!=null:
                    check(original.get_parent()==mm_node.get_parent(),
                        "batch remains on exact same local animated pivot")
                    check(original.transform.is_equal_approx(mm.get_instance_transform(i)),
                        "batching retains full original 3D transform")
                    var shared:=mm.mesh as PrimitiveMesh
                    check(shared!=null and Batches._same_primitive(
                            original.mesh as PrimitiveMesh,shared),
                        "GPU instance still draws identical source geometry")
                    if shared!=null:
                        check(Batches._same_material(
                            original.material_override as StandardMaterial3D,
                            shared.material as StandardMaterial3D),
                            "materials, emission, faction enamel and roughness survive batching")
        check(Batches.set_legacy_comparison(model,true),
            "can reproduce exact legacy V15 source meshes for visual QA")
        var legacy:int=_visible_draws(model)
        var old_triangles:int=_visible_triangles(model)
        check(legacy-rendered==expected_reduction,
            "actual visible render-object reduction is 27 vs legacy V15")
        check(old_triangles==triangles,
            "same original triangle count, no geometry lost or invented")
        check(Batches.set_legacy_comparison(model,false),
            "return to optimized V16 without destroying named meshes")
        check(_visible_draws(model)==rendered,
            "enable/disable reference is reversible")
        check(not Batches.apply(model),"batching is idempotent")
        var color_node:=model.find_child("G13_V2_TurretInsignia_1",
            true,false) as MeshInstance3D
        if color_node!=null:
            var enamel:Color=(color_node.material_override as StandardMaterial3D).albedo_color
            if faction==0:
                first_faction=enamel
            else:
                check(not enamel.is_equal_approx(first_faction),
                    "unique faction paint is not replaced by fixed V16 color")
        var radar:=model.find_child(G13.RADAR,true,false) as Node3D
        var turret:=model.find_child(G13.TURRET,true,false) as Node3D
        var pitch:=model.find_child(G13.GUNS,true,false) as Node3D
        check(radar!=null and turret!=null and pitch!=null,
            "original independent aim and radar pivots present")
        for kind in ["move","scan","attack_air","attack_ground"]:
            check(Models.pose_model("aa_mobile",model,kind,0.43,Vector2i(1,0)),
                "V16 batching does not alter animation "+kind)
            # V4 firing legitimately shows/hides muzzle flashes and smoke,
            # so comparing attack draws to an IDLE count was a false error.
            # Compare the exact same V4 pose in V15 and V16 instead.
            var optimized_now:int=_visible_draws(model)
            check(Batches.set_legacy_comparison(model,true),
                "old V15 meshes can be displayed during "+kind)
            check(_visible_draws(model)-optimized_now==expected_reduction,
                "the same animated pose still saves exactly 27 GPU draws")
            check(Batches.set_legacy_comparison(model,false),
                "restore V16 instancing after "+kind)
            check(_visible_draws(model)==optimized_now,
                "identical animated geometry restored after batch toggle")
        Models.restore_model_pose("aa_mobile",model)
        model.free()
        var light:=Models.build("aa_mobile",faction,true,8)
        check(light!=null,"G13 lightweight Android profile survives")
        if light!=null:
            check(not bool(light.get_meta(Batches.FLAG,false)) and
                light.find_child("G13_V16_Fenders",true,false)==null,
                "lightweight Android LOD8 stays unchanged")
            light.free()
    if failures>0:
        quit(1)
        return
    print("PASS G13 V16 lineage: eight native historical batches and eight current V69 factories")
    print("PASS G13 V16: 8 factions x 44 originals batched into 17 GPU groups, -27 visible draw objects, unchanged visible triangles, same faction materials, moving pivots, air/ground fire and mobile LOD8")
    quit(0)
