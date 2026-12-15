extends SceneTree
## Isolated factory contract. Does not start a battle or publish the Studio.
const Models=preload("res://scripts/ui/UnitModels3D.gd")
const Art=preload("res://scripts/ui/A03LoiteringArtV1.gd")
const Arsenal=preload("res://scripts/core/ModernArsenal.gd")
var failures:int=0
var cases:int=0

func _initialize()->void:
    call_deferred("_run")

func check(ok:bool,label:String)->void:
    cases+=1
    if not ok:
        failures+=1
        push_error("A03 factory: "+label)

func _run()->void:
    check(Models.supports("loitering") and Models.ROLES.count("loitering")==1,"single factory role")
    check(Arsenal.profile("loitering").get("code")=="A03","catalog identity")
    check(Models.preview_frame_height("loitering")==3.9,"art framing")
    check(Models.build("loitering",8,true,13)==null,"reject invalid faction")
    for lod in [6,8,13]:
        for faction in range(-1,8):
            var actor:Node3D=Models.build("loitering",faction,true,lod)
            check(Art.has_model(actor),"native dispatch")
            if actor==null:
                quit(1)
                return
            check(actor.get_meta("a03_lod")==lod and actor.get_meta("a03_faction")==faction,"factory identity")
            var body:=actor.get_node("Airframe") as Node3D
            check(Models.pose_model("loitering",actor,"move",0.5) and body.position.y>0.1,"move dispatch")
            Models.restore_model_pose("loitering",actor)
            check(body.transform==Transform3D.IDENTITY and body.visible,"restore dispatch")
            check(Art.pose(actor,"idle",0.0,2),"damage fixture")
            check(Models.apply_faction_palette(actor,(faction+2)%8)==1 and actor.get_meta("a03_stage")==2,"damage-safe repaint")
            check(Models.pose_model("loitering",actor,"hit",0.5),"hit alias")
            check(not Models.pose_model("loitering",actor,"attack",0.5) and actor.get_meta("a03_stage")==2,"no implicit consumption")
            check(Models.pose_model("loitering",actor,"destroy",0.5) and not body.visible,"explicit consumption")
            Models.restore_model_pose("loitering",actor)
            check(not body.visible and actor.get_meta("a03_stage")==4,"no resurrection on generic restore")
            for child in actor.get_node("Effects").get_children():
                check(not (child as MeshInstance3D).visible,"clear effects on restore")
            actor.free()
    if failures==0:
        print("PASS A03 FACTORY: "+str(cases)+" checks")
    quit(0 if failures==0 else 1)
