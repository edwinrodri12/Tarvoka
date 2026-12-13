extends "res://tests/test_a08_combined_sculpt_studio.gd"
const CACHE_OUT:String="res://build/qa/a08-seam-cache"

func prepared_actor(faction:int)->Node3D:
    var actor:=Art.build(faction,13,true,true,true,true,true,true,true,true,true,true,true,true,true,true)
    check(Stack.set_level(actor,6) and Sculpt.Profile.apply(actor),"actual rounded profile predecessor")
    return actor

func _run()->void:
    var folder:String=ProjectSettings.globalize_path(CACHE_OUT)
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"cache evidence output")
    Sculpt.Seam.reset_geometry_cache()
    var first:=prepared_actor(0)
    var first_nose:=first.get_node("Airframe/NoseCap") as MeshInstance3D
    var source:Mesh=first_nose.mesh
    var hull:Mesh=(first.get_node("Airframe/Fuselage") as MeshInstance3D).mesh
    var source_payload:PackedByteArray=Sculpt.Seam._mesh_payload(source)
    var hull_payload:PackedByteArray=Sculpt.Seam._mesh_payload(hull)
    var start:int=Time.get_ticks_usec()
    check(Sculpt.Seam.apply(first),"cold seam")
    var cold_usec:int=Time.get_ticks_usec()-start
    var mesh:Mesh=first_nose.mesh
    var proof:Dictionary=Sculpt.Seam.evidence(first)
    var expected_payload:PackedByteArray=Sculpt.Seam._mesh_payload(mesh)
    var cold:Dictionary=Sculpt.Seam.geometry_cache_stats()
    check(cold["entries"]==1 and cold["misses"]==1 and cold["radial_builds"]==1 and cold["hits"]==0,"one cold geometry proof")
    check(Sculpt.Seam.restore(first) and Sculpt.Profile.restore(first),"exact cold restore")
    var released:WeakRef=weakref(first)
    first.free()
    check(released.get_ref()==null,"cache retains no actor")
    var second:=prepared_actor(7)
    var nose:=second.get_node("Airframe/NoseCap") as MeshInstance3D
    var panel:=second.get_node("Airframe/ReviewNoseService_-1") as MeshInstance3D
    panel.set_meta("a08_cockpit_support","invalid")
    var before:=resources(second)
    check(not Sculpt.Seam.apply(second) and resources(second)==before and not second.has_meta(Sculpt.Seam.BANK),"warm cache never bypasses live support")
    panel.set_meta("a08_cockpit_support","NoseCap")
    start=Time.get_ticks_usec()
    check(Sculpt.Seam.apply(second),"warm seam")
    var warm_usec:int=Time.get_ticks_usec()-start
    check(nose.mesh==mesh and Sculpt.Seam.evidence(second)==proof,"reuse identical immutable candidate and proof")
    check(nose.material_override!=null and Sculpt.Seam._mesh_payload(nose.mesh)==expected_payload,"unchanged actual render bytes")
    var warm:Dictionary=Sculpt.Seam.geometry_cache_stats()
    check(warm["hits"]==2 and warm["misses"]==1 and warm["radial_builds"]==1 and warm["entries"]==1,"two warm lookups, no duplicate radial build")
    check(Sculpt.Seam.restore(second) and Sculpt.Profile.restore(second),"warm restore")
    second.free()
    # Corrupt only the detached cached candidate, never the certified input
    # mesh or an actor still using it. Next lookup must rebuild.
    var raw:Dictionary=RenderingServer.mesh_get_surface(mesh.get_rid(),0)
    var format:int=raw["format"]
    var count:int=raw["vertex_count"]
    var offset:int=RenderingServer.mesh_surface_get_format_offset(format,count,Mesh.ARRAY_NORMAL)
    var vertex_data:PackedByteArray=raw["vertex_data"]
    var changed:=PackedByteArray([vertex_data[offset]^1])
    (mesh as ArrayMesh).surface_update_vertex_region(0,offset,changed)
    check(Sculpt.Seam._mesh_payload(mesh)!=expected_payload,"real cache corruption fixture")
    var third:=prepared_actor(3)
    var third_nose:=third.get_node("Airframe/NoseCap") as MeshInstance3D
    check(Sculpt.Seam.apply(third),"corrupted cache rebuilt")
    check(third_nose.mesh!=mesh and Sculpt.Seam._mesh_payload(third_nose.mesh)==expected_payload and Sculpt.Seam.evidence(third)==proof,"exact new mesh and proof")
    var recovered:Dictionary=Sculpt.Seam.geometry_cache_stats()
    check(recovered["invalid"]==1 and recovered["radial_builds"]==2 and recovered["misses"]==2 and recovered["entries"]==1,"corruption invalidated and recomputed")
    check(Sculpt.Seam._mesh_payload(source)==source_payload and Sculpt.Seam._mesh_payload(hull)==hull_payload,"source and hull untouched")
    check(Sculpt.Seam.restore(third) and Sculpt.Profile.restore(third),"recovered restore")
    third.free()
    var file:=FileAccess.open(folder+"/receipt.json",FileAccess.WRITE)
    check(file!=null,"cache receipt")
    if file!=null:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"cold":cold,"warm":warm,"recovered":recovered,"cold_usec":cold_usec,"warm_usec":warm_usec,"failures":failures},"  "))
        file.close()
    if failures==0:print("PASS A08 SEAM EXACT GEOMETRY CACHE")
    else:
        quit(1)
        return
    # Execute the entire certified native comparison on the optimized path.
    await super._run()
