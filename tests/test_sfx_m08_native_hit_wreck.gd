extends SceneTree
# Focused real native M08 model/controller + board receipt boundary.
# Full committed battle and visibility provenance remain in original live-map suites.
const Art=preload("res://scripts/ui/M08SurfaceDroneV1.gd")
const Motion=preload("res://scripts/ui/M08BattleMotionV1.gd")
const Board=preload("res://scripts/ui/TouchBoard.gd")
const Mixer=preload("res://scripts/audio/SfxMixerV1.gd")
var checks:int=0
var failures:int=0
var cues:Array[String]=[]
var board:Board
var owner:Control
var audio:Node
var cells:Dictionary
var cell:=Vector2i(1,0)
var origin:=Vector2i(0,0)

func _initialize()->void:
    call_deferred("_run")

func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:
        failures+=1
        push_error("M08 native hit/wreck: "+label)

func make_scene()->Node3D:
    var scene:=Node3D.new()
    scene.set_meta("visual_only",true)
    scene.set_meta("viewer",0)
    scene.set_meta("public_cells",cells)
    root.add_child(scene)
    return scene

func controller(scene:Node3D)->Motion:
    var ctrl:=Motion.new()
    ctrl.cell_span=1.0
    scene.add_child(ctrl)
    ctrl.set_process(false)
    return ctrl

func actor(scene:Node3D,id:String,stage:int)->Node3D:
    var m:=Art.build(0,8)
    m.name="Unidad3D_"+id
    m.position=Vector3(1,0,0)
    m.set_meta("cell",cell)
    m.set_meta("faction",0)
    m.set_meta("tarvoka_m08_game_role","usv")
    Art.set_damage(m,stage)
    scene.add_child(m)
    return m

func reset()->void:
    audio.stop_all()
    cues.clear()

func receipt(id:String,fatal:bool=false)->void:
    board._route_sfx_receipt({"kind":"attack","id":"","role":"","target_id":id,"effect":{"origin":Vector2i(-1,-1),"target":cell,"attacker_role":"","defender_role":"usv","damage":1,"destroyed":fatal}})

func voices(cue:String)->int:
    var n:int=0
    for v in audio.get("_voices"):
        if v.playing and v.get_meta("cue","")==cue:
            n+=1
    return n

func _run()->void:
    if DisplayServer.get_name()=="headless":
        push_error("M08 native hit/wreck requires display")
        quit(1)
        return
    Mixer.ensure()
    check(Mixer.set_level("effects",100),"isolated effects")
    board=Board.new()
    root.add_child(board)
    board.set_process(false)
    owner=Control.new()
    root.add_child(owner)
    audio=board.get("_sfx") as Node
    if not is_instance_valid(audio):
        check(false,"actual board audio unavailable")
        quit(1)
        return
    audio.set_process(false)
    audio.prewarm_enabled=false
    audio.cue_requested.connect(func(cue:String):cues.append(cue))
    board.set_sfx_3d_owner(owner)
    cells={origin:{"kind":"water","seen":true,"visible":true},cell:{"kind":"water","seen":true,"visible":true}}
    var scene:=make_scene()
    var ctrl:=controller(scene)
    var m:=actor(scene,"hit",3)
    receipt("hit")
    check(ctrl.play_hit("hit"),"actual public surviving impact accepted")
    check(board.claim_native_hit(owner,"wrong","usv").is_empty(),"unrelated participant rejected")
    var claim:Dictionary=board.claim_native_hit(owner,"hit","usv")
    check(claim.get("audio")==audio and claim.get("cue")=="impact_water","hidden origin only public water cue")
    if not claim.is_empty():
        ctrl.bind_confirmed_hit_sfx("hit",claim["audio"],owner,claim["cue"])
    check(board.claim_native_hit(owner,"hit","usv").is_empty(),"duplicate hit rejected")
    board._flush_sfx_receipts()
    ctrl._process(.05)
    check(cues.is_empty(),"before marker silent")
    ctrl._process(1.0)
    check(cues==["impact_water","fire_loop"] and m.get_node("Buque/Impacto").is_visible_in_tree(),"one native hit and visible D3 fire")
    cells[cell]["visible"]=false
    ctrl._process(.05)
    check(voices("fire_loop")==0,"fog retires fire")
    cells[cell]["visible"]=true
    ctrl._process(1.0)
    check(cues.size()==2,"no stale replay after visibility returns")
    reset()
    receipt("hit")
    check(ctrl.play_hit("hit"),"new public hit")
    claim=board.claim_native_hit(owner,"hit","usv")
    if not claim.is_empty():
        ctrl.bind_confirmed_hit_sfx("hit",claim["audio"],owner,claim["cue"])
    board._flush_sfx_receipts()
    Mixer.set_level("effects",0)
    Mixer.set_level("effects",100)
    ctrl._process(.2)
    audio._process(1.0)
    check(cues.is_empty(),"mute/unmute invalidates delayed impact")
    ctrl._process(1.0)
    reset()
    var wreck:=actor(scene,"wreck",3)
    receipt("wreck",true)
    var retired:Dictionary=ctrl.take_retired("wreck",false)
    check(not retired.is_empty() and ctrl.adopt_retired(retired),"actual defeated hull adopted")
    var grant:Node=board.claim_native_wreck(owner,"wreck","usv")
    check(grant==audio,"public wreck grant")
    ctrl.bind_confirmed_wreck_sfx(wreck,grant,owner)
    check(board.claim_native_wreck(owner,"wreck","usv")==null,"duplicate wreck rejected")
    board._flush_sfx_receipts()
    ctrl._process(.1)
    check(cues==["fire_loop"] and wreck.get_node("Buque/Dano/Fuego").is_visible_in_tree(),"visible bounded fire before sink marker")
    ctrl._process(2.0)
    check(cues==["fire_loop","sinking_hull"],"long frame preserves actual descending hull marker")
    var carried:Array[Dictionary]=ctrl.take_retired_for_refresh()
    var next_scene:=make_scene()
    var next_ctrl:=controller(next_scene)
    check(carried.size()==1,"carry same public wreck")
    if carried.size()==1:
        check(next_ctrl.adopt_retired(carried[0]),"same wreck and audio lease resume")
        check(not next_ctrl.adopt_retired(carried[0]),"duplicate adoption rejected")
    next_ctrl._process(.35)
    check(voices("fire_loop")==0 and cues.count("sinking_hull")==1,"fire ends and sink never repeats on refresh")
    next_ctrl._process(1.0)
    audio._process(1.0)
    check(cues.count("sinking_hull")==1 and cues.count("impact_water")==1,"ordinary public impact retained and no duplicate sink")
    reset()
    var consumed:=actor(next_scene,"consumed",0)
    var c:Dictionary=next_ctrl.take_retired("consumed",true)
    check(not c.is_empty() and next_ctrl.adopt_retired(c),"one-way consumption accepted")
    next_ctrl.bind_confirmed_wreck_sfx(consumed,audio,owner)
    next_ctrl._process(.3)
    check(cues.is_empty() and not consumed.get_node("Buque/Impacto").visible,"consumed drone never fabricates wreck or hit")
    next_ctrl.cancel_all()
    board.release_sfx_3d_owner(owner)
    reset()
    next_scene.queue_free()
    scene.queue_free()
    owner.queue_free()
    board.queue_free()
    await process_frame
    await process_frame
    await create_timer(.35,true,false,true).timeout
    check(Mixer.managed_voice_count()==0,"all mixer reservations retired")
    print("M08 native hit/wreck: checks=%d failures=%d"%[checks,failures])
    quit(1 if failures else 0)
