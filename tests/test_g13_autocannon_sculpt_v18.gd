extends SceneTree

# Final G13 approved weapon identity: twin recoil-capable autocannons,
# native open muzzles, independent radar. No missile launcher at any angle.
const Models=preload("res://scripts/ui/UnitModels3D.gd")
const Sculpt=preload("res://scripts/ui/G13AutocannonSculptV18.gd")
const V12=preload("res://scripts/ui/G13MechanicalFinishV12.gd")
const V66=preload("res://scripts/ui/G13CannonMountFinishV66.gd")
const V69=preload("res://scripts/ui/G13MuzzleMountFinishV69.gd")
var failures:int=0

func _old_mesh(model:Node3D,key:String,name:String)->Mesh:
    var state:Dictionary=model.get_meta(key,{})
    var before:Dictionary=state.get("before_meshes",{})
    return before.get(name) as Mesh

func _active_mesh(model:Node3D,key:String,node:MeshInstance3D)->bool:
    var state:Dictionary=model.get_meta(key,{})
    var after:Dictionary=state.get("after_meshes",{})
    var before:Dictionary=state.get("before_meshes",{})
    return node.mesh!=null and node.mesh==after.get(str(node.name)) and (
        before.has(str(node.name))) and node.mesh!=before.get(str(node.name))

func check(ok:bool,detail:String)->void:
    if not ok:
        failures+=1
        push_error("G13 V18 twin cannon: "+detail)

func _weapon_mesh_names(root:Node)->Array[String]:
    var names:Array[String]=[]
    if root is MeshInstance3D or root is MultiMeshInstance3D:
        names.append(root.name)
    for child in root.get_children():
        names.append_array(_weapon_mesh_names(child))
    return names

func _initialize()->void:
    call_deferred("_run")

func _run()->void:
    for faction in range(8):
        var hero:=Models.build("aa_mobile",faction,true,13)
        check(hero!=null,"build approved 3D hero for faction %d" % faction)
        if hero==null:
            continue
        check(bool(hero.get_meta(Sculpt.FLAG,false)),
            "V18 sculpt installed on the production hero")
        check(str(hero.get_meta("tarvoka_g13_v18_weapon_configuration",""))==
            Sculpt.CONFIG and int(hero.get_meta(
            "tarvoka_g13_v18_autocannon_count",0))==2 and (
            int(hero.get_meta("tarvoka_g13_v18_launcher_count",-1))==0),
            "only two cannon barrels, zero rocket or missile launchers")
        var pivot:=hero.find_child("G13_ElevacionCanones",true,false) as Node3D
        var turret:=hero.find_child("G13_TorretaAzimut",true,false) as Node3D
        var radar:=hero.find_child("G13_RadarAzimut",true,false) as Node3D
        var receiver:=hero.find_child(Sculpt.RECEIVER,
            true,false) as MeshInstance3D
        check(pivot!=null and turret!=null and radar!=null,
            "original gun elevation, turret yaw, independent scanning radar")
        check(receiver!=null and receiver.mesh is ArrayMesh and (
            receiver.get_parent()==pivot),
            "original box missile-pack-looking receiver replaced in place by beveled sealed sculpt")
        if receiver!=null and receiver.mesh is ArrayMesh:
            var a:Array=receiver.mesh.surface_get_arrays(0)
            var corners:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
            check(corners.size()>=140 and corners.size()<=185,
                "genuine four-section faceted closed breech topology")
            var smallest:float=INF
            var biggest:float=-INF
            for pt in corners:
                smallest=minf(smallest,pt.z)
                biggest=maxf(biggest,pt.z)
            check(smallest< -0.25 and biggest>0.26,
                "new receiver preserves barrel emergence and aft shoulder depth")
        for side in [-1,1]:
            var cannon:=hero.find_child("G13_Autocannon_%d" % side,
                true,false) as MeshInstance3D
            var muzzle:=hero.find_child("G13_RealMuzzle_%d" % side,
                true,false) as MeshInstance3D
            var collar:=hero.find_child(Sculpt.COLLAR % side,
                true,false) as MeshInstance3D
            var eject:=hero.find_child(Sculpt.EJECTION % side,
                true,false) as MeshInstance3D
            var feed:=hero.find_child(Sculpt.FEED % side,
                true,false) as MeshInstance3D
            check(cannon!=null and muzzle!=null and collar!=null and
                eject!=null and feed!=null,
                "two authentic cannon breeches, feed slots, clamps, and muzzle bores")
            if cannon!=null and muzzle!=null and collar!=null and (
                    eject!=null and feed!=null):
                check(cannon.get_parent()==pivot and muzzle.get_parent()==pivot
                    and collar.get_parent()==pivot and eject.get_parent()==pivot
                    and feed.get_parent()==pivot,
                    "all modeled cannon hardware follows original pitch pivot")
                check(muzzle.mesh is ArrayMesh,
                    "V12 hollow muzzle retained; never replaced by missile tip")
                # V66/V69 replace these original resources in-place.
                # Validate both preserved historical meshes and active machined ones.
                var old_barrel:=_old_mesh(hero,V69.SAVED,str(cannon.name)) as CylinderMesh
                var old_collar:=_old_mesh(hero,V66.SAVED,str(collar.name)) as CylinderMesh
                check(old_barrel!=null and old_barrel.top_radius<=0.065,
                    "historical authentic thin cannon barrel, not a launcher tube")
                check(old_collar!=null and absf(old_collar.top_radius-0.075)<0.001,
                    "historical short support collar wraps each cannon, not a missile cell")
                check(_active_mesh(hero,V69.SAVED,cannon) and cannon.mesh is ArrayMesh
                    and cannon.mesh.get_faces().size()==28*V69.HERO_SECTORS*3,
                    "active V69 stepped barrel exact mesh and triangle count")
                check(_active_mesh(hero,V66.SAVED,collar) and collar.mesh is ArrayMesh
                    and collar.mesh.get_faces().size()==V66.HERO_BARREL_TRIANGLES*3,
                    "active V66 hollow collar exact mesh and triangle count")
        var fasteners:=hero.find_child(Sculpt.RIVETS,
            true,false) as MultiMeshInstance3D
        check(fasteners!=null and fasteners.multimesh!=null and (
            fasteners.multimesh.instance_count==4),
            "four metal fasteners grouped into one real native GPU instance")
        for name in _weapon_mesh_names(hero):
            var lower:=name.to_lower()
            check(not ("missile" in lower or "rocket" in lower or
                "launcher" in lower or "lanzamisil" in lower or
                "sam_tube" in lower),
                "no physical part ever named as a rocket or missile launcher: "+name)
        var before_count:int=Models.inspect_meshes(hero)
        check(not Sculpt.apply(hero),
            "cannot accidentally add a second receiver or weapon pod")
        check(Models.inspect_meshes(hero)==before_count,
            "no duplicate geometry on repeated call")
        for pose in ["move","scan","aim_air","attack_air",
                "aim_ground","attack_ground"]:
            check(Models.pose_model("aa_mobile",hero,pose,0.42,
                Vector2i(1,0)),"preserve original motion "+pose)
            check(Models.inspect_meshes(hero)==before_count,
                "no spawned missile meshes or geometry during "+pose)
            if pose in ["attack_air","attack_ground"]:
                check(pivot.rotation_degrees.x>0.0,
                    "both domains still pitch the real two cannons")
        Models.restore_model_pose("aa_mobile",hero)
        hero.free()
        var light:=Models.build("aa_mobile",faction,true,8)
        check(light!=null,"LOD8 lightweight mobile G13 build")
        if light!=null:
            check(not bool(light.get_meta(Sculpt.FLAG,false)) and
                light.find_child(Sculpt.RIVETS,true,false)==null,
                "no added V18 art cost on Android LOD8")
            var simple:=light.find_child(Sculpt.RECEIVER,true,false) as MeshInstance3D
            # The lightweight V26 armor pass reuses the original V1 gun
            # receiver NODE and pivot, replacing only its 12-triangle box
            # with a closed, 48-triangle faceted ArrayMesh. V18 hero parts
            # are still forbidden on LOD8; no receiver node is duplicated.
            var mobile_v26:bool=bool(light.get_meta(
                "tarvoka_g13_v26_mobile_faceted_armor",false))
            check(simple!=null and (
                (mobile_v26 and simple.mesh is ArrayMesh) or
                (not mobile_v26 and simple.mesh is BoxMesh)),
                "LOD8 keeps same real gun receiver, V26 changes only mesh")
            if mobile_v26 and simple!=null and simple.mesh is ArrayMesh:
                var receiver_verts:PackedVector3Array=(
                    simple.mesh as ArrayMesh).surface_get_arrays(0)[
                        Mesh.ARRAY_VERTEX]
                check(receiver_verts.size()==144,
                    "V26 receiver is 48 genuine closed polygon triangles")
            light.free()
    if failures>0:
        quit(1)
        return
    print("PASS G13 V18 lineage: sixteen historical cylinders and collars, exact active V66/V69 geometry")
    print("PASS G13 V18: 8 faction hero sculptures, twin real autocannon bores, 0 missile launchers, physically faceted gun breech, 4 batched bolts, full animations and unchanged Android LOD8")
    quit(0)
