extends SceneTree
const Art=preload("res://scripts/ui/A03LoiteringArtV1.gd")
const Playback=preload("res://scripts/ui/A03InspectionPlaybackV1.gd")
var failures:int=0
var checks:int=0

func _initialize()->void:
    call_deferred("_run")

func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:
        failures+=1
        push_error("A03 playback: "+label)

func visible_fx(actor:Node3D)->int:
    var count:int=0
    for child in actor.get_node("Effects").get_children():
        if (child as MeshInstance3D).visible:
            count+=1
    return count

func frame(actor:Node3D)->Dictionary:
    var body:=actor.get_node("Airframe") as Node3D
    var result:Dictionary={"body":body.transform,"visible":body.visible}
    for child in actor.get_node("Effects").get_children():
        var fx:=child as MeshInstance3D
        result[str(fx.name)]=[fx.transform,fx.visible]
    return result

func _run()->void:
    var p=Playback.new()
    var a:Node3D=Art.build(0,13)
    var b:Node3D=Art.build(1,8)
    var body:=a.get_node("Airframe") as Node3D
    check(not p.trigger("move") and not p.bind(null),"unbound actions rejected")
    check(p.bind(a),"bind original")
    check(p.trigger("move"),"start move")
    check(p.advance(0.6),"advance move")
    var first:Dictionary=p.snapshot()
    check(is_equal_approx(first.progress,0.25) and first.playing and first.playback_id==1,"move phase and identity")
    var original:Dictionary=frame(a)
    check(p.trigger("move") and p.snapshot().paused,"pause")
    var paused:Dictionary=p.snapshot()
    check(not p.advance(1.0) and p.snapshot()==paused and frame(a)==original,"paused frame immutable")
    check(p.repaint(2) and is_equal_approx(p.snapshot().progress,0.25) and frame(a)==original,"repaint preserves pause and pose")
    check(p.bind(b),"replace LOD during pause")
    check(p.snapshot().paused and p.snapshot().playback_id==1 and is_equal_approx(p.snapshot().progress,0.25),"preserve paused playback")
    check(frame(b)==original,"matching transforms across LOD")
    check(p.trigger("move") and p.snapshot().resumes==1,"resume")
    check(p.advance(100.0) and not p.snapshot().playing and p.snapshot().completed_id==1,"natural completion")
    check(p.trigger("impact") and p.advance(0.4),"impact")
    check(visible_fx(b)>0,"impact effects")
    check(p.stop() and p.snapshot().completed_id==1 and visible_fx(b)==0,"stop is not completion")
    check(p.set_damage(3) and visible_fx(b)==3,"persistent D3 smoke")
    check(p.trigger("destroy"),"start destruction")
    var serial:int=p.snapshot().playback_id
    check((b.get_node("Airframe") as Node3D).visible and visible_fx(b)==0,"visible initial destruction pose")
    check(p.advance(0.18) and (b.get_node("Airframe") as Node3D).visible,"pre-consumption transition")
    check(p.advance(0.72) and not (b.get_node("Airframe") as Node3D).visible and visible_fx(b)>0,"consumed actor and active effects")
    check(p.trigger("destroy") and p.bind(a) and p.snapshot().paused,"destruction paused LOD replacement")
    check(not body.visible and visible_fx(a)>0 and p.snapshot().playback_id==serial,"destruction state restored on replacement")
    check(not p.trigger("move"),"cannot move consumed visual")
    check(p.trigger("destroy") and p.advance(100.0),"complete destruction")
    check(not body.visible and visible_fx(a)==0 and p.snapshot().completed_id==serial,"no lingering consumed FX")
    check(p.set_damage(0) and body.visible and visible_fx(a)==0,"explicit visual reset")
    check(p.trigger("destroy") and p.stop() and not body.visible and visible_fx(a)==0,"cancel destruction remains consumed")
    check(p.snapshot().completed_id==serial,"cancel does not falsely complete")
    check(p.set_damage(0) and p.trigger("move"),"replay after reset")
    var before:Dictionary=p.snapshot()
    for invalid in [-1.0,0.0,INF,NAN]:
        check(not p.advance(invalid) and p.snapshot()==before,"invalid delta immutable")
    check(not p.set_damage(5) and not p.repaint(8) and not p.trigger("unknown") and p.snapshot()==before,"invalid commands immutable")
    a.free()
    check(p.snapshot().actor_id==0 and not p.snapshot().playing and not p.advance(0.1),"freed actor safe")
    p.clear()
    check(p.bind(b) and p.snapshot().damage==0 and p.snapshot().action=="idle","fresh role reset")
    b.free()
    p.clear()
    var retired:Node3D=Art.build(0,6)
    check(Art.pose(retired,"idle",0.0,4),"retired fixture")
    var retired_frame:Dictionary=frame(retired)
    check(not Art.pose(retired,"move",0.5,4) and not Art.pose(retired,"impact",0.5,4) and not Art.pose(retired,"destroy",0.5,3) and frame(retired)==retired_frame,"invalid direct stage/action cannot mutate")
    retired.free()
    # Direct presentation matrix: exact phases across every LOD and faction.
    for lod in [6,8,13]:
        for faction in range(-1,8):
            var actor:Node3D=Art.build(faction,lod)
            for phase in [0.0,0.1,0.27,0.28,0.5,0.9,1.0]:
                check(Art.pose(actor,"destroy",phase,4),"valid consumption pose")
                var air:=actor.get_node("Airframe") as Node3D
                check(air.visible==(phase<Art.CONSUME_AT),"exact visual retirement phase")
                check(visible_fx(actor)==(4 if phase>0.28 and phase<1.0 else 0),"exact effect envelope")
                var f:Dictionary=frame(actor)
                check(Art.pose(actor,"destroy",phase,4) and frame(actor)==f,"idempotent presentation")
            check(Art.pose(actor,"idle",0.0,0) and (actor.get_node("Airframe") as Node3D).visible and visible_fx(actor)==0,"restored actor")
            actor.free()
    if failures==0:
        print("PASS A03 INSPECTION PLAYBACK: "+str(checks)+" checks")
    quit(0 if failures==0 else 1)
