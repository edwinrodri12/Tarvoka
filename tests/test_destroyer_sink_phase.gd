extends SceneTree
const Art=preload("res://scripts/ui/UnitModels3D.gd")
var failures:int=0
func _initialize()->void:
    call_deferred("_run")
func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        push_error("FAIL destroyer phase: "+label)
func _run()->void:
    var count:int=0
    for faction in range(-1,8):
        for phase in [0.0,0.37,1.0]:
            var first:Node3D=Art.build("destroyer",faction,true,13)
            var second:Node3D=Art.build("destroyer",faction,true,8)
            root.add_child(first)
            root.add_child(second)
            var rest_a:Vector3=first.get_node("CascoNaval").position
            var rest_b:Vector3=second.get_node("CascoNaval").position
            check(Art.set_destroyer_damage(first,4,phase),"D4 source")
            var saved:float=float(first.get_meta("destroyer_sink_phase",-1))
            check(is_equal_approx(saved,phase),"exact last applied phase")
            check(Art.set_destroyer_damage(second,4,saved),"same-state LOD replacement")
            check(is_equal_approx(float(second.get_meta("destroyer_sink_phase",-1)),phase),"replacement phase")
            var a:Vector3=first.get_node("CascoNaval").position-rest_a
            var b:Vector3=second.get_node("CascoNaval").position-rest_b
            var tilt:=Basis(Vector3.BACK,deg_to_rad(22.0*phase))
            var expected_a:Vector3=tilt*rest_a-rest_a+Vector3(0,-2.85*phase,0)
            var expected_b:Vector3=tilt*rest_b-rest_b+Vector3(0,-2.85*phase,0)
            check(a.is_equal_approx(expected_a) and b.is_equal_approx(expected_b),"same exact rigid-body descent")
            check(not Art.pose_destroyer(second,"attack",0.25),"late animation rejected")
            check(is_equal_approx(float(second.get_meta("destroyer_sink_phase",-1)),phase),"late action preserves descent")
            check(Art.set_destroyer_damage(second,0),"explicit repair")
            check(float(second.get_meta("destroyer_sink_phase",-1))==0.0 and second.get_node("CascoNaval").position.is_equal_approx(rest_b),"repair resets phase and hull")
            first.free()
            second.free()
            count+=1
    check(count==27,"27 faction/phase cases")
    if failures==0:print("PASS destroyer phase: 27 same-state LOD transitions and repairs")
    quit(int(failures>0))
