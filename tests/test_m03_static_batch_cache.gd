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

func time_build(script:GDScript,faction:int)->int:
    var start:int=Time.get_ticks_usec()
    var model:Node3D=script.call("build",faction,13,true)
    var elapsed:int=Time.get_ticks_usec()-start
    check(int(model.get_meta("m03_static_batch_replaced"))==76 and int(model.get_meta("m03_static_batch_created"))==12,"exact compact inventory")
    model.free()
    return elapsed

func median(values:Array[int])->float:
    values.sort()
    return (float(values[N/2-1])+float(values[N/2]))*0.5

func _run()->void:
    var args:=OS.get_cmdline_user_args()
    if args.size()!=1 or not FileAccess.file_exists(args[0]):
        quit(1)
        return
    var baseline:=GDScript.new()
    baseline.source_code=FileAccess.get_file_as_string(args[0]).replace("class_name TarvokaM03CorvetteV1\n","")
    if baseline.reload()!=OK:
        quit(1)
        return
    check_layout_invalidation()
    # Warm all immutable textures and source meshes before measurements.
    for faction in range(-1,8):
        var old:Node3D=baseline.call("build",faction,13,true)
        var current:Node3D=Art.build(faction,13,true)
        var a:Dictionary=batches(old)
        var b:Dictionary=batches(current)
        check(a.size()==12 and a==b,"exact batch arrays, labels and material parity faction %d"%faction)
        old.free()
        current.free()
    var hits:int=Art._batch_cache_hits
    var misses:int=Art._batch_cache_misses
    var old_times:Array[int]=[]
    var new_times:Array[int]=[]
    # Interleave paired measurements to reduce machine drift. The timing
    # is informational; the structural cache/geometry assertions gate.
    for i in range(N):
        var faction:int=i%9-1
        if i%2==0:
            old_times.append(time_build(baseline,faction))
            new_times.append(time_build(Art,faction))
        else:
            new_times.append(time_build(Art,faction))
            old_times.append(time_build(baseline,faction))
    var hit_delta:int=Art._batch_cache_hits-hits
    var miss_delta:int=Art._batch_cache_misses-misses
    check(hit_delta==N*12 and miss_delta==0,"all warm compact batches reuse validated mesh without vertex assembly")
    var old_median:float=median(old_times)
    var new_median:float=median(new_times)
    var result:Dictionary={"pairs":N,"old_median_us":old_median,"new_median_us":new_median,"warm_hits":hit_delta,"warm_misses":miss_delta,"factions":9,"exact_batches_per_faction":12}
    print("M03 CACHE BENCHMARK ",JSON.stringify(result))
    var folder:String=ProjectSettings.globalize_path("res://build/qa/m03-cache")
    DirAccess.make_dir_recursive_absolute(folder)
    var file:=FileAccess.open(folder+"/benchmark.json",FileAccess.WRITE)
    if file!=null:
        file.store_string(JSON.stringify(result,"  "))
        file.close()
    if failures==0:
        print("PASS M03 warm batch cache: exact arrays across nine factions, 432 hits, zero misses, transform/mesh/UV invalidation")
    quit(0 if failures==0 else 1)
