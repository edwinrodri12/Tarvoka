extends SceneTree
const Art=preload("res://scripts/ui/A04CombatDroneV1.gd")
const Playback=preload("res://scripts/ui/A04InspectionPlaybackV1.gd")
var failures:int=0
var cases:int=0
func _initialize()->void:
    call_deferred("_run")
func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        push_error("A04 PLAYBACK QA: "+label)
func _run()->void:
    var control:=Playback.new()
    check(not control.trigger("move") and not control.advance(1.0),"unbound actions denied")
    check(Art.build(-2,8)==null and Art.build(8,8)==null,"invalid factions denied")
    for lod in [6,8,13]:
        for stage in range(4):
            for action in ["move","attack","impact"]:
                var actor:=Art.build(0,lod)
                var replacement:=Art.build(1,13 if lod!=13 else 6)
                root.add_child(actor)
                root.add_child(replacement)
                check(control.bind(actor) and control.set_damage(stage),"bind existing model")
                check(control.trigger(action) and control.advance(0.22),"start and advance")
                var before:Dictionary=control.snapshot()
                check(before.playing and before.progress>0.0 and before.progress<1.0,"active phase")
                check(control.trigger(action),"pause same action")
                var paused:Dictionary=control.snapshot()
                check(paused.paused and not paused.playing and paused.playback_id==before.playback_id,"pause preserves identity")
                check(not control.advance(100.0) and control.snapshot()==paused,"pause held")
                check(not control.advance(NAN) and not control.advance(-1.0),"bad delta rejected")
                var old_body:=actor.get_node("Airframe") as Node3D
                var old_transform:Transform3D=old_body.transform
                check(control.bind(replacement),"replace model while paused")
                var swapped:Dictionary=control.snapshot()
                var new_body:=replacement.get_node("Airframe") as Node3D
                check(swapped.actor_id==replacement.get_instance_id() and swapped.progress==paused.progress and swapped.playback_id==paused.playback_id and swapped.paused,"same playback after swap")
                check(new_body.transform.is_equal_approx(old_transform),"same real pose")
                check(Art.repaint(replacement,7),"repaint while damaged")
                check(replacement.get_meta("a04_faction")==7 and replacement.get_meta("a04_damage")==stage,"paint preserves stage")
                check(new_body.transform==old_transform and control.snapshot()==swapped,"paint preserves phase")
                check(not Art.repaint(replacement,8) and replacement.get_meta("a04_faction")==7,"invalid paint leaves state")
                check(control.trigger(action),"resume same action")
                var resumed:Dictionary=control.snapshot()
                check(resumed.playback_id==before.playback_id and resumed.resumes==1 and resumed.playing,"no restart")
                check(control.advance(1000000.0),"complete long frame")
                var done:Dictionary=control.snapshot()
                check(done.completed_id==before.playback_id and done.playback_id==before.playback_id and not done.playing and not done.paused and done.progress==0.0,"natural completion")
                check(old_body.transform==old_transform,"released actor unaffected")
                check(control.set_damage(4),"wreck stage")
                var dead:Dictionary=control.snapshot()
                check(not control.trigger("attack") and not control.trigger("move") and not control.set_damage(5) and control.snapshot()==dead,"wreck and invalid inputs denied")
                check(control.set_damage(0) and new_body.position==Vector3.ZERO and new_body.rotation==Vector3.ZERO,"repair")
                check(control.trigger(action) and control.advance(0.1) and control.stop(),"explicit cancellation")
                check(control.snapshot().completed_id==done.completed_id and not control.snapshot().playing,"cancel not false completion")
                replacement.free()
                check(not control.trigger(action) and not control.advance(0.1),"freed actor denied")
                actor.free()
                control.clear()
                cases+=1
    check(cases==36,"coverage")
    for lod in [6,8,13]:
        var actor:=Art.build(0,lod)
        var replacement:=Art.build(1,13 if lod!=13 else 6)
        root.add_child(actor)
        root.add_child(replacement)
        check(control.bind(actor) and control.trigger("wreck"),"destruction begins from intact model")
        var body:=actor.get_node("Airframe") as Node3D
        var start:Transform3D=body.transform
        var first:Dictionary=control.snapshot()
        check(first.damage==4 and first.playing and first.action=="wreck","destruction owns inspection D4 only")
        check(control.advance(1.1) and body.position.y<start.origin.y,"real fall descends")
        check(control.trigger("wreck"),"fall pauses")
        var held:Dictionary=control.snapshot()
        var held_pose:Transform3D=body.transform
        check(held.paused and held.progress>0.0 and not control.advance(10.0),"fall phase remains held")
        check(control.bind(replacement),"paused destruction LOD replacement")
        var new_body:=replacement.get_node("Airframe") as Node3D
        check(new_body.transform.is_equal_approx(held_pose) and control.snapshot().playback_id==first.playback_id,"fall phase and identity preserved")
        check(not control.trigger("attack") and not control.trigger("move"),"destroyed cannot fight")
        check(control.trigger("wreck") and control.advance(10.0),"fall resumes and completes")
        var complete:Dictionary=control.snapshot()
        var settled:Transform3D=new_body.transform
        check(complete.completed_id==first.playback_id and not complete.playing and complete.damage==4,"D4 remains after completion")
        check(control.set_damage(4) and new_body.transform.is_equal_approx(settled),"static D4 equals completed fall")
        check(control.trigger("wreck") and control.advance(0.2) and control.stop(),"explicit stop settles wreck")
        check(new_body.transform.is_equal_approx(settled) and control.snapshot().completed_id==complete.completed_id,"stop does not fabricate completion")
        check(control.set_damage(0) and new_body.transform.is_equal_approx(Transform3D.IDENTITY),"D0 restores intact pose")
        replacement.free()
        actor.free()
        control.clear()
    if failures==0:
        print("PASS A04 INSPECTION PLAYBACK: 36 cases plus 3 destruction replays, pause/resume, LOD transfer, paint, wreck and cancellation")
    quit(0 if failures==0 else 1)
