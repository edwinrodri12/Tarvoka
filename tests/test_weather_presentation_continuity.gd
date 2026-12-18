extends SceneTree
const Climate=preload("res://scripts/ui/BattleWeather3D.gd")
const Weather=preload("res://scripts/core/Weather.gd")
var failures:int=0
func _initialize()->void:
    call_deferred("_run")
func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        push_error("FAIL WEATHER CONTINUITY: "+label)
func build(origins:Array[Vector3],weights:Vector2,clock:Vector2)->Climate:
    var fx:=Climate.new()
    root.add_child(fx)
    fx.configure(origins,null,null,null,Color.WHITE,Weather.RAIN,weights,false,clock)
    return fx
func _run()->void:
    # 1200 public origins; no unobserved cell is passed to the effect.
    var origins:Array[Vector3]=[]
    for y in range(30):
        for x in range(40):
            origins.append(Vector3(float(x)*2.4,0,float(y)*2.4))
    var a:Climate=build(origins,Vector2(1,0),Vector2(17.5,0.02))
    var b:Climate=build(origins,Vector2(0.5,0.5),a.motion_state())
    check(a.motion_state().is_equal_approx(b.motion_state()),"same phase and pending step")
    var slots:int=b._rain.multimesh.visible_instance_count
    check(slots==72,"half intensity")
    var quarters:Dictionary={}
    for i in range(slots):
        var first:Transform3D=a._rain.multimesh.get_instance_transform(i)
        var second:Transform3D=b._rain.multimesh.get_instance_transform(i)
        check(first.is_equal_approx(second),"slot stable across intensity change")
        var at:Vector3=second.origin
        var index:int=int(Climate._origin_fraction(i)*origins.size())
        var origin:Vector3=origins[index]
        check(absf(at.x-origin.x)<=0.66 and absf(at.z-origin.z)<=0.66,"particle within public cell")
        quarters[int(index*4/origins.size())]=true
    check(quarters.size()==4,"partial fade distributed over all map quarters")
    check(a._slot_bases.size()==144 and a._slot_bases==b._slot_bases,
        "cached slot mapping identical at all intensities")
    for i in range(a._slot_bases.size()):
        check(a._slot_bases[i]==origins[int(Climate._origin_fraction(i)*origins.size())],
            "cached positions match the previous deterministic mapping")
    var saved:Vector2=a.motion_state()
    a.advance(0.0,true)
    check(a._rain.multimesh.visible_instance_count==0,"battery hides precipitation")
    a.advance(0.001,false)
    check(a._rain.multimesh.visible_instance_count==144,"sub-step resume immediately")
    check(is_equal_approx(a.motion_state().x,saved.x),"no phase jump")
    check(is_equal_approx(a.motion_state().y,saved.y+0.001),"sub-step retained")
    var before:Vector2=a.motion_state()
    a.advance(NAN,false)
    a.advance(-1.0,false)
    check(a.motion_state()==before,"invalid delta nonmutating")
    var seam_a:Climate=build(origins,Vector2(1,1),Vector2(93.999,0))
    var seam_b:Climate=build(origins,Vector2(1,1),Vector2(0.001,0))
    # Ignore particles legitimately wrapping from the ground back to the sky.
    var continuous:int=0
    for pair in [[seam_a._rain,seam_b._rain],[seam_a._snow,seam_b._snow]]:
        for i in range(144):
            var t1:Transform3D=pair[0].multimesh.get_instance_transform(i)
            var t2:Transform3D=pair[1].multimesh.get_instance_transform(i)
            if absf(t1.origin.y-t2.origin.y)>4.6:continue
            check(t1.origin.distance_to(t2.origin)<0.03 and t1.basis.x.distance_to(t2.basis.x)<0.01,"continuous periodic seam")
            continuous+=1
    check(continuous>=280,"seam checked across almost all particles")
    var empty:Array[Vector3]=[]
    var clear:Climate=build(empty,Vector2.ZERO,Vector2.ZERO)
    check(clear._rain==null and clear._snow==null,"clear without geometry allocation")
    # Reconfigure a live effect with a smaller public snapshot. Previous
    # precipitation must not remain visible or retain old origin data.
    var old_rain: MultiMeshInstance3D=a._rain
    var old_snow: MultiMeshInstance3D=a._snow
    var small:Array[Vector3]=[Vector3(24,0.4,48)]
    var surface_tool:=SurfaceTool.new()
    surface_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
    surface_tool.append_from(PlaneMesh.new(),0,Transform3D.IDENTITY)
    var surface:ArrayMesh=surface_tool.commit()
    a.configure(small,surface,null,null,Color.WHITE,Weather.SNOW,Vector2(0,1),false,Vector2(3,0.02))
    check(not is_instance_valid(old_rain) and not is_instance_valid(old_snow),
        "reconfigure frees both old particle draw nodes")
    check(a.get_child_count()==3 and a._snow.multimesh.instance_count==2
        and a._snow.multimesh.visible_instance_count==2,
        "one public origin creates two slots and exactly three visual nodes")
    var expected:Vector3=small[0]
    small[0]=Vector3(99,0,99)
    check(a._origins[0]==expected and a._slot_bases[0]==expected and a._slot_bases[1]==expected,
        "effect owns an isolated snapshot of public origins")
    a.advance(0.1,false)
    for i in range(2):
        var at:Vector3=a._snow.multimesh.get_instance_transform(i).origin
        check(absf(at.x-expected.x)<=0.66 and absf(at.z-expected.z)<=0.66,
            "no stale or externally mutated origin in visible precipitation")
    var old_surface:MeshInstance3D=a._surface
    a.configure(empty,null,null,null,Color.WHITE,Weather.CLEAR,Vector2.ZERO)
    check(not is_instance_valid(old_surface) and a.get_child_count()==0
        and a._rain==null and a._snow==null and a._surface==null
        and a._slot_bases.is_empty() and a._origins.is_empty(),
        "clear reconfiguration releases particle and surface resources")
    for fx in [a,b,seam_a,seam_b,clear]:fx.free()
    if failures==0:print("PASS WEATHER CONTINUITY: stable slots, 1200 public origins, phase, periodic seam, instant resume")
    quit(int(failures>0))
