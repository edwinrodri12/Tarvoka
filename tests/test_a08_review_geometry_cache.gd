extends SceneTree
const Art=preload("res://scripts/ui/A08BomberV1.gd")
const Finish=preload("res://scripts/ui/A08InspectionFinishV110.gd")
var failures:int=0
func _initialize() -> void:
    call_deferred("_run")
func check(ok:bool,label:String) -> void:
    if not ok:
        failures+=1
        push_error("A08 review cache: "+label)
func build(faction:int,lod:int,mode:int) -> Node3D:
    return Art.build(faction,lod,true,true,true,true,mode>0,mode>0,mode>0,mode>0,mode>0,mode>1)
func details(root:Node3D) -> Dictionary:
    var result:Dictionary={}
    for n in root.find_children("*","MeshInstance3D",true,false):
        var part:=n as MeshInstance3D
        if part.has_meta("a08_structure_support") or part.has_meta("a08_cockpit_support"):
            result[str(root.get_path_to(part))]=part
    return result
func compare(a:Node3D,b:Node3D,expected:int,shared:bool) -> void:
    var x:Dictionary=details(a)
    var y:Dictionary=details(b)
    check(x.size()==expected and y.size()==expected,"exact detail inventory")
    for k in x:
        check(y.has(k),"same path "+k)
        if not y.has(k): continue
        var p:MeshInstance3D=x[k]
        var q:MeshInstance3D=y[k]
        check(p!=q and p.material_override!=q.material_override,"instance-local nodes/materials")
        check(p.mesh.get_aabb()==q.mesh.get_aabb() and p.mesh.get_faces()==q.mesh.get_faces(),"exact face and bounds parity")
        check(p.mesh.surface_get_arrays(0)==q.mesh.surface_get_arrays(0),"exact arrays, including normals")
        if shared: check(p.mesh==q.mesh,"actual resource reuse")
        check(p.transform==q.transform and p.visible==q.visible,"exact local transform and visibility")
func _run() -> void:
    Finish.clear_review_geometry_cache()
    for lod in [6,8,13]:
        var model:=build(0,lod,0)
        model.free()
    for lod in [6,8]:
        var model:=build(0,lod,2)
        model.free()
    check(Finish.review_geometry_cache_stats()=={"entries":0,"hits":0,"misses":0},"default/tactical bypass")
    var a:=build(0,13,2)
    var cold:Dictionary=Finish.review_geometry_cache_stats()
    check(cold.entries>0 and cold.entries<=23 and cold.misses==cold.entries,"bounded cold population")
    var b:=build(7,13,2)
    var warm:Dictionary=Finish.review_geometry_cache_stats()
    check(warm.entries==cold.entries and warm.misses==cold.misses and warm.hits-cold.hits==23,"all 23 warm details reuse")
    compare(a,b,23,true)
    for damage in range(5):
        for action in ["idle","move","attack","impact","destroy"]:
            check(Art.pose(a,action,0.35,damage) and Art.pose(b,action,0.35,damage),"pose")
            compare(a,b,23,true)
    check(Art.repaint(a,2) and Art.repaint(b,7),"independent repaint")
    check(a.get_meta("a08_faction")==2 and b.get_meta("a08_faction")==7,"independent faction state")
    a.free()
    b.free()
    var old:=build(0,13,1)
    var later:=Finish.review_geometry_cache_stats()
    check(later.hits-warm.hits==17 and later.misses==warm.misses,"structural shares only its 17 details")
    old.free()
    # Exact transformed geometry must invalidate the previous cache key.
    var support:=MeshInstance3D.new()
    var box:=BoxMesh.new()
    box.size=Vector3(1,0.2,1)
    support.mesh=box
    var m1:=Finish._structural_panel_mesh(support,Vector2.ZERO,Vector2(0.1,0.2),1.0)
    var m2:=Finish._structural_panel_mesh(support,Vector2.ZERO,Vector2(0.1,0.2),1.0)
    check(m1!=null and m1==m2,"identical support cached")
    support.position.y=0.1
    var shifted:=Finish._structural_panel_mesh(support,Vector2.ZERO,Vector2(0.1,0.2),1.0)
    check(shifted!=null and shifted!=m1 and shifted.get_faces()!=m1.get_faces(),"transform invalidation")
    box.size.y=0.4
    var resized:=Finish._structural_panel_mesh(support,Vector2.ZERO,Vector2(0.1,0.2),1.0)
    check(resized!=null and resized!=shifted and resized.get_faces()!=shifted.get_faces(),"geometry invalidation")
    for i in range(40):
        var extra:=Finish._structural_panel_mesh(support,Vector2(-0.2+float(i)*0.01,0),Vector2(0.1,0.2),1.0)
        check(extra!=null,"bounded cache still builds uncached meshes")
    check(Finish.review_geometry_cache_stats().entries==Finish.MAX_REVIEW_GEOMETRY,"hard capacity")
    support.free()
    # Clearing the cache must release ownership, not invalidate live models.
    Finish.clear_review_geometry_cache()
    var live:=build(0,13,2)
    var live_parts:Dictionary=details(live)
    Finish.clear_review_geometry_cache()
    check(Finish.review_geometry_cache_stats()=={"entries":0,"hits":0,"misses":0},"clear while model is live")
    var fresh:=build(0,13,2)
    compare(live,fresh,23,false)
    var fresh_parts:Dictionary=details(fresh)
    for k in live_parts:
        if not fresh_parts.has(k): continue
        var live_part:MeshInstance3D=live_parts[k]
        var fresh_part:MeshInstance3D=fresh_parts[k]
        check(live_part.mesh!=fresh_part.mesh,"new resource after clear")
    check(Art.pose(live,"attack",0.35,2) and Art.pose(fresh,"attack",0.35,2),"live model still usable after clear")
    compare(live,fresh,23,false)
    live.free()
    fresh.free()
    # Record actual elapsed build times; no timing-dependent correctness gate.
    # Warm other native loft/texture caches first to isolate the new cache.
    var sample:=build(0,13,2)
    sample.free()
    var cold_times:Array[int]=[]
    var warm_times:Array[int]=[]
    for i in range(8):
        Finish.clear_review_geometry_cache()
        var start:int=Time.get_ticks_usec()
        var uncached:=build(i,13,2)
        cold_times.append(Time.get_ticks_usec()-start)
        start=Time.get_ticks_usec()
        var cached:=build(i,13,2)
        warm_times.append(Time.get_ticks_usec()-start)
        compare(uncached,cached,23,true)
        uncached.free()
        cached.free()
    cold_times.sort()
    warm_times.sort()
    print("A08 REVIEW CACHE METRICS ",JSON.stringify({"cold_usec":cold_times,"warm_usec":warm_times,"cold_median_usec":(cold_times[3]+cold_times[4])/2.0,"warm_median_usec":(warm_times[3]+warm_times[4])/2.0,"stats":Finish.review_geometry_cache_stats()}))
    Finish.clear_review_geometry_cache()
    check(Finish.review_geometry_cache_stats()=={"entries":0,"hits":0,"misses":0},"explicit release")
    if failures==0: print("PASS A08 REVIEW GEOMETRY CACHE: exact resource reuse, invalidation, bounded capacity, tactical isolation")
    quit(0 if failures==0 else 1)
