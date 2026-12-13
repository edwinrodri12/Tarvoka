extends "res://tests/test_guard_face_battle.gd"
const Body=preload("res://scripts/ui/InfantryGuardBodyPreset.gd")
const BODY_OUT="res://build/qa/guard-selected-body-battle"

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(BODY_OUT))==OK,"output")
    var fixture:Dictionary=_fixture()
    var saved:Dictionary=fixture.duplicate(true)
    var state:Dictionary=fixture["state"]
    var cells:Dictionary=fixture["cells"]
    var baseline:=Node3D.new()
    var candidate:=Node3D.new()
    root.add_child(baseline)
    root.add_child(candidate)
    var old:Dictionary=Battle._make_units(baseline,state,cells,"guard_0",0,true,true,true,true,true,true)
    var report:Dictionary=Battle._make_units(candidate,state,cells,"guard_0",0,true,true,true,true,true,true,true)
    check(report["guard_selected_body_count"]==1 and report["guard_selected_body_rejected"]==0 and old["guard_selected_body_count"]==0,"explicit selected-only finish")
    check(report["detailed"]==old["detailed"] and report["visible"]==old["visible"] and report["hidden_enemies"]==old["hidden_enemies"],"same detail cap and fog")
    check(not candidate.has_node("Unidad3D_hidden") and not candidate.has_node("Unidad3D_dead"),"hidden dead excluded")
    var actor:Node3D=candidate.get_node("Unidad3D_guard_0") as Node3D
    var prior:Node3D=baseline.get_node("Unidad3D_guard_0") as Node3D
    check(Body.mask(actor)==Body.FULL and Body.mask(prior)==0,"selected full and legacy baseline")
    var inventory:Dictionary=Body.part_evidence(actor)
    check(inventory.get("unique_textures")==39 and inventory.get("parts",[]).size()==29,"one full texture inventory")
    check(_geometry(actor)==Vector2i(68,5720) and _ground(actor,cells) and _contact(actor),"selected geometry and contact")
    for i in range(1,9):
        var a:Node3D=baseline.get_node("Unidad3D_guard_%d"%i) as Node3D
        var b:Node3D=candidate.get_node("Unidad3D_guard_%d"%i) as Node3D
        check(Body.mask(b)==0 and _geometry(a)==_geometry(b),"unselected unchanged "+str(i))
        check(_snapshot(a)==_snapshot(b),"unselected exact resources "+str(i))
    # Verify selected actor can restore after the battle factory has shared
    # base geometry. Banks must not point at pre-sharing resources.
    check(Body.toggle(actor) and Body.mask(actor)==0 and _geometry(actor)==_geometry(prior),"restore after sharing")
    check(_snapshot(actor)==_snapshot(prior),"exact previous tactical appearance")
    check(Body.toggle(actor) and Body.mask(actor)==Body.FULL,"warm selected activation")
    check(Body.part_evidence(actor)==inventory,"warm identities")
    baseline.free()
    candidate.free()
    for selected in ["","hidden","dead","guard_8"]:
        var parent:=Node3D.new()
        root.add_child(parent)
        var result:Dictionary=Battle._make_units(parent,state,cells,selected,0,true,true,true,true,true,true,true)
        check(result["guard_selected_body_count"]==0,"no eligible selected Guard "+selected)
        parent.free()
    var parent:=Node3D.new()
    root.add_child(parent)
    var no_face:Dictionary=Battle._make_units(parent,state,cells,"guard_0",0,true,true,true,true,true,false,true)
    check(no_face["guard_selected_body_count"]==0,"prerequisite preserved")
    parent.free()
    check(fixture==saved,"no simulation mutation")
    var file:FileAccess=FileAccess.open(BODY_OUT+"/receipt.json",FileAccess.WRITE)
    if file==null:check(false,"receipt")
    else:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"report":report,"parts":inventory.get("parts",[]).size(),"textures":inventory.get("unique_textures",-1),"failures":failures},"  "))
        file.close()
    if failures==0:print("PASS GUARD SELECTED BODY BATTLE")
    quit(0 if failures==0 else 1)
