extends SceneTree
const Art=preload("res://scripts/ui/M03CorvetteV1.gd")
const N:int=36
var failures:int=0
func _initialize()->void:
    call_deferred("_run")

func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        push_error("M03 cache: "+label)

func digest(value:Variant)->String:
    var hash:=HashingContext.new()
    hash.start(HashingContext.HASH_SHA256)
    hash.update(var_to_bytes(value))
    return hash.finish().hex_encode()

func batches(model:Node3D)->Dictionary:
    var result:Dictionary={}
    for item in model.find_children("*","MeshInstance3D",true,false):
        var part:=item as MeshInstance3D
        if not part.has_meta("m03_static_batch_sources"):
            continue
        var mat:=part.material_override as StandardMaterial3D
        var arrays:Array=part.mesh.surface_get_arrays(0)
        result[str(model.get_path_to(part))]={
            "mesh":digest(arrays),"bounds":part.get_aabb(),"transform":part.transform,
            "sources":part.get_meta("m03_static_batch_sources"),
            "color":mat.albedo_color,"roughness":mat.roughness,"metallic":mat.metallic,
            "glazing":mat.get_meta("m03_batch_uv_glazing",false)}
    return result

func make_group(delta:float,second_mesh:bool,uv:bool)->Node3D:
    var group:=Node3D.new()
    group.name="CacheRegression"
    var mat:=StandardMaterial3D.new()
    mat.albedo_color=Color(0.4,0.5,0.6)
    mat.set_meta("m03_batch_uv_glazing",uv)
    Art._box(group,"A",Vector3.ZERO,Vector3.ONE,mat)
    Art._box(group,"B",Vector3(2+delta,0,0),Vector3(1.2,1,1) if second_mesh else Vector3.ONE,mat)
    return group

func check_layout_invalidation()->void:
    var excluded:Array[String]=[]
    var first:=make_group(0.0,false,false)
    check(Art._compact_group(first,excluded)==Vector2i(2,1),"first layout batched")
    var original:Mesh=(first.get_child(0) as MeshInstance3D).mesh
    var again:=make_group(0.0,false,false)
    check(Art._compact_group(again,excluded)==Vector2i(2,1),"same layout batched")
    check((again.get_child(0) as MeshInstance3D).mesh==original,"exact layout reused")
    var moved:=make_group(0.25,false,false)
    check(Art._compact_group(moved,excluded)==Vector2i(2,1),"changed transform batched")
    var moved_mesh:Mesh=(moved.get_child(0) as MeshInstance3D).mesh
    check(moved_mesh!=original and moved_mesh.get_aabb().size.x>original.get_aabb().size.x,"transform invalidates old cache")
    var resized:=make_group(0.25,true,false)
    check(Art._compact_group(resized,excluded)==Vector2i(2,1),"changed mesh batched")
    var resized_mesh:Mesh=(resized.get_child(0) as MeshInstance3D).mesh
    check(resized_mesh!=moved_mesh and resized_mesh.get_aabb().size.x>moved_mesh.get_aabb().size.x,"mesh replacement invalidates cache")
    var glazed:=make_group(0.25,true,true)
    check(Art._compact_group(glazed,excluded)==Vector2i(2,1),"UV layout batched")
    var glazed_mesh:Mesh=(glazed.get_child(0) as MeshInstance3D).mesh
    check(glazed_mesh!=resized_mesh and glazed_mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]!=null,"UV flag invalidates cache")
    check((first.get_child(0) as MeshInstance3D).mesh==original,"live original remains immutable")
    for g in [first,again,moved,resized,glazed]:
        g.free()

# Permanent regression uses only the current authored source. A cold
# assembly is compared to a warm reuse of the same immutable geometry.
# Historical before/after timing stays in its separate pinned archive.
func time_build(faction:int,expected:Vector2i)->int:
    var start:int=Time.get_ticks_usec()
    var model:Node3D=Art.build(faction,13,true)
    var elapsed:int=Time.get_ticks_usec()-start
    check(Vector2i(int(model.get_meta("m03_static_batch_replaced")),int(model.get_meta("m03_static_batch_created")))==expected,"stable compact inventory")
    model.free()
    return elapsed

func median(values:Array[int])->float:
    values.sort()
    return (float(values[N/2-1])+float(values[N/2]))*0.5

func batch_resources(model:Node3D)->Dictionary:
    var result:Dictionary={}
    for item in model.find_children("*","MeshInstance3D",true,false):
        var part:=item as MeshInstance3D
        if part.has_meta("m03_static_batch_sources"):
            result[str(model.get_path_to(part))]=part.mesh
    return result

func _run()->void:
    check_layout_invalidation()
    Art._batch_cache.clear()
    # Derive the number of batches from the actual neutral model, not an
    # earlier art revision. Exact V1.30 inventory is still gated elsewhere.
    var seed:Node3D=Art.build(-1,13,true)
    var expected:=Vector2i(int(seed.get_meta("m03_static_batch_replaced")),int(seed.get_meta("m03_static_batch_created")))
    check(expected.y>0 and expected.x>expected.y,"actual compaction reduces meshes")
    check(Art._batch_cache.size()==expected.y,"bounded authored cache inventory")
    seed.free()
    for faction in range(-1,8):
        Art._batch_cache.clear()
        var cold:Node3D=Art.build(faction,13,true)
        var signature:Dictionary=batches(cold)
        var resources:Dictionary=batch_resources(cold)
        var hits_before:int=Art._batch_cache_hits
        var misses_before:int=Art._batch_cache_misses
        var warm:Node3D=Art.build(faction,13,true)
        check(signature.size()==expected.y and signature==batches(warm),"cold/warm exact arrays, bounds, labels and materials faction %d"%faction)
        check(resources==batch_resources(warm),"actual mesh resource reuse faction %d"%faction)
        check(Art._batch_cache_hits-hits_before==expected.y and Art._batch_cache_misses==misses_before,"warm reuse without assembly")
        # Invalidate cache while both models are alive. The next cold
        # build must preserve the geometry of already attached models.
        Art._batch_cache.clear()
        var rebuilt:Node3D=Art.build(faction,13,true)
        check(signature==batches(rebuilt) and signature==batches(cold) and signature==batches(warm),"cache eviction cannot mutate live models")
        cold.free()
        warm.free()
        rebuilt.free()
    var cold_times:Array[int]=[]
    var warm_times:Array[int]=[]
    var warm_hits:int=0
    var warm_misses:int=0
    # Pair and alternate order. Seed a warm layout before each pair so
    # warming never counts as a timed cold or warm observation.
    for i in range(N):
        var faction:int=i%9-1
        var ready:Node3D=Art.build(faction,13,true)
        ready.free()
        if i%2==0:
            Art._batch_cache.clear()
            cold_times.append(time_build(faction,expected))
        var hits_before:int=Art._batch_cache_hits
        var misses_before:int=Art._batch_cache_misses
        warm_times.append(time_build(faction,expected))
        warm_hits+=Art._batch_cache_hits-hits_before
        warm_misses+=Art._batch_cache_misses-misses_before
        if i%2!=0:
            Art._batch_cache.clear()
            cold_times.append(time_build(faction,expected))
        check(Art._batch_cache.size()==expected.y,"bounded cache after repeated rebuild")
    check(warm_hits==N*expected.y and warm_misses==0,"all warm batches reuse exact resources")
    var result:Dictionary={"mode":"same-source-cold-vs-warm","pairs":N,"cold_median_us":median(cold_times),"warm_median_us":median(warm_times),"warm_hits":warm_hits,"warm_misses":warm_misses,"factions":9,"batches_per_faction":expected.y,"replaced":expected.x}
    print("M03 CACHE REGRESSION ",JSON.stringify(result))
    var folder:String=ProjectSettings.globalize_path("res://build/qa/m03-cache")
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"evidence directory")
    var file:=FileAccess.open(folder+"/benchmark.json",FileAccess.WRITE)
    check(file!=null,"benchmark evidence file")
    if file!=null:
        file.store_string(JSON.stringify(result,"  "))
        file.close()
    if failures==0:
        print("PASS M03 self-contained cache: nine exact cold/warm factions, bounded resources, zero warm misses and live model isolation")
    quit(0 if failures==0 else 1)
