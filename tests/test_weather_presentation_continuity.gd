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
    for fx in [a,b,seam_a,seam_b,clear]:fx.free()
    if failures==0:print("PASS WEATHER CONTINUITY: stable slots, 1200 public origins, phase, periodic seam, instant resume")
    quit(int(failures>0))
