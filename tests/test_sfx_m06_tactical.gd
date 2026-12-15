extends SceneTree
# Focused real M06 visual controller and real board-owned audio receipts.
const Art=preload("res://scripts/ui/M06SubmarineV1.gd")
const Actions=preload("res://scripts/ui/M06BattleActionsV1.gd")
const Board=preload("res://scripts/ui/TouchBoard.gd")
const Mixer=preload("res://scripts/audio/SfxMixerV1.gd")
var failures: int=0
var checks: int=0
var cues: Array[String]=[]
var started: Array[String]=[]
var board: Board
var owner: Control
var audio: Node

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool,label: String) -> void:
    checks+=1
    if not ok:
        failures+=1
        push_error("M06 SFX: "+label)

func _request(cue: String) -> void:
    cues.append(cue)

func _start(cue: String) -> void:
    started.append(cue)

func reset_audio() -> void:
    audio.stop_all()
    cues.clear()
    started.clear()

func actor_for(scene: Node3D,id: String,cell: Vector2i,stage: int=0,faction: int=0) -> Node3D:
    var actor:=Art.build(faction,8)
    actor.name="Unidad3D_"+id
    actor.set_meta("cell",cell)
    actor.set_meta("faction",faction)
    Art.pose(actor,"idle",0.0,stage)
    if scene!=null:
        scene.add_child(actor)
    return actor

func receipt(id: String,target: String,effect: Dictionary) -> void:
    board._route_sfx_receipt({"kind":"attack","id":id,"role":effect["attacker_role"],"target_id":target,"effect":effect})

func _run() -> void:
    if DisplayServer.get_name()=="headless":
        push_error("M06 requires actual display and Dummy audio")
        quit(1)
        return
    board=Board.new()
    root.add_child(board)
    board.set_process(false)
    owner=Control.new()
    root.add_child(owner)
    audio=board.get("_sfx") as Node
    if not is_instance_valid(audio):
        push_error("Missing actual board-owned audio")
        quit(1)
        return
    audio.set_process(false)
    audio.prewarm_enabled=false
    Mixer.ensure()
    Mixer.set_level("effects",80)
    audio.cue_requested.connect(_request)
    audio.cue_started.connect(_start)
    board.set_sfx_3d_owner(owner)
    var cell:=Vector2i(1,0)
    var origin:=Vector2i(0,0)
    var cells: Dictionary={origin:{"kind":"water","seen":true,"visible":true},cell:{"kind":"water","seen":true,"visible":true}}
    var scene:=Node3D.new()
    scene.set_meta("visual_only",true)
    scene.set_meta("viewer",0)
    scene.set_meta("public_cells",cells)
    root.add_child(scene)
    var actor:=actor_for(scene,"M06",cell)
    var ctrl:=Actions.new()
    scene.add_child(ctrl)
    ctrl.set_process(false)
    var shot: Dictionary={"origin":cell,"target":origin,"attacker_role":"submarine","defender_role":"missile_boat","damage":2}
    var action: Dictionary={"id":"M06","kind":"attack","cell":cell,"faction":0}
    receipt("M06","M02",shot)
    check(ctrl.play(action),"real accepted attack")
    check(board.claim_native_sfx(owner,"wrong","attack","submarine")==null,"wrong participant rejected")
    var grant: Node=board.claim_native_sfx(owner,"M06","attack","submarine")
    check(grant==audio,"exact public launch")
    ctrl.bind_confirmed_sfx("M06","attack",grant,owner)
    check(board.claim_native_sfx(owner,"M06","attack","submarine")==null,"duplicate rejected")
    board._flush_sfx_receipts()
    check(cues.is_empty(),"generic launch suppressed only after claim")
    ctrl.advance(0.18)
    check(cues.is_empty(),"before visual marker silent")
    ctrl.advance(0.12)
    check(cues==["torpedo"] and started==["torpedo"] and actor.get_node("WaterFX/Disturbance").is_visible_in_tree(),"one actual torpedo at visual marker")
    audio._process(0.39)
    check(cues.size()==1,"fallback hit delayed")
    audio._process(0.02)
    check(cues==["torpedo","explosion_light"],"unclaimed visible impact retained")
    ctrl.advance(2.0)
    check(cues.size()==2,"no repeated launch")
    reset_audio()
    receipt("M06","M02",shot)
    board._flush_sfx_receipts()
    check(cues==["torpedo"],"unclaimed generic fallback")
    reset_audio()
    receipt("M06","M02",shot)
    check(ctrl.play(action),"fresh attack")
    ctrl.bind_confirmed_sfx("M06","attack",board.claim_native_sfx(owner,"M06","attack","submarine"),owner)
    board._flush_sfx_receipts()
    Mixer.set_level("effects",0)
    Mixer.set_level("effects",80)
    ctrl.advance(0.30)
    audio._process(2.0)
    check(cues.is_empty() and actor.get_node("WaterFX/Disturbance").is_visible_in_tree(),"mute retirement preserves animation")
    ctrl.advance(2.0)
    reset_audio()
    var move: Dictionary={"id":"M06","kind":"move","cell":cell,"faction":0,"origin":origin,"heading":Vector2i(1,0),"translate":true}
    board._route_sfx_receipt({"kind":"move","id":"M06","role":"submarine","weather":"clear"})
    check(ctrl.play(move),"real move")
    ctrl.bind_confirmed_sfx("M06","move",board.claim_native_sfx(owner,"M06","move","submarine"),owner)
    board._flush_sfx_receipts()
    ctrl.advance(0.10)
    check(cues==["submarine"] and actor.get_node("WaterFX/Wake").is_visible_in_tree(),"motor with native wake")
    cells[cell]["visible"]=false
    ctrl.advance(0.10)
    for voice in audio.get("_voices"):
        check(not voice.playing,"hidden movement releases voice")
    cells[cell]["visible"]=true
    ctrl.advance(1.0)
    check(cues==["submarine"],"no resurrection")
    reset_audio()
    Art.pose(actor,"idle",0.0,3)
    var hit: Dictionary={"origin":Vector2i(-1,-1),"target":cell,"attacker_role":"","defender_role":"submarine","damage":2}
    receipt("","M06",hit)
    check(ctrl.play({"id":"M06","kind":"impact","cell":cell,"faction":0}),"real public damage")
    var target: Dictionary=board.claim_native_hit(owner,"M06","submarine")
    check(target.get("audio")==audio and target.get("cue")=="impact_water","unseen weapon remains water-only")
    if not target.is_empty():
        ctrl.bind_confirmed_hit_sfx("M06",target["audio"],owner,target["cue"])
    check(board.claim_native_hit(owner,"M06","submarine").is_empty(),"duplicate hit rejected")
    board._flush_sfx_receipts()
    ctrl.advance(0.05)
    check(cues.is_empty(),"no early fire or impact")
    ctrl.advance(0.08)
    check(cues==["impact_water","fire_loop"] and actor.get_node("Body/Damage/Impact").is_visible_in_tree() and actor.get_node("Body/Damage/Fire").is_visible_in_tree(),"native D3 impact and finite fire")
    ctrl.advance(2.0)
    for voice in audio.get("_voices"):
        if voice.get_meta("cue","")=="fire_loop":
            check(not voice.playing,"fire ends")
    reset_audio()
    var reverse:=actor_for(scene,"REVERSE",origin,0,1)
    var exchange: Dictionary={"origin":cell,"target":origin,"attacker_role":"missile_boat","defender_role":"submarine","damage":2,"counter_damage":3}
    receipt("M02","REVERSE",exchange)
    check(ctrl.play({"id":"REVERSE","kind":"impact","cell":origin,"faction":1}),"counter hit accepted")
    check(ctrl.play({"id":"REVERSE","kind":"attack","cell":origin,"faction":1,"counter":true,"viewer":0}),"counter launch accepted")
    var reverse_hit: Dictionary=board.claim_native_hit(owner,"REVERSE","submarine")
    if not reverse_hit.is_empty():
        ctrl.bind_confirmed_hit_sfx("REVERSE",reverse_hit["audio"],owner,reverse_hit["cue"])
    check(reverse_hit.get("cue")=="explosion_light","public missile hit")
    var reverse_audio: Node=board.claim_native_counter_sfx(owner,"REVERSE","submarine")
    check(reverse_audio==audio,"public counter grant")
    ctrl.bind_confirmed_sfx("REVERSE","attack",reverse_audio,owner)
    check(board.claim_native_counter_sfx(owner,"REVERSE","submarine")==null,"counter grant once")
    board._flush_sfx_receipts()
    check(cues==["missile"],"primary retained")
    ctrl.advance(0.15)
    check(cues==["missile","explosion_light"],"counter target hit first")
    ctrl.advance(0.50)
    ctrl.advance(0.18)
    check(cues.size()==2,"counter before marker silent")
    ctrl.advance(0.12)
    check(cues==["missile","explosion_light","torpedo"] and reverse.get_node("WaterFX/Disturbance").is_visible_in_tree(),"counter torpedo at visible marker")
    audio._process(0.99)
    check(cues.size()==3,"reverse fallback waits")
    audio._process(0.02)
    check(cues==["missile","explosion_light","torpedo","explosion_light"],"reverse fallback retained")
    ctrl.advance(2.0)
    reset_audio()
    # Real public defeated actor becomes a sinking wreck without a fire voice.
    var wreck:=actor_for(null,"WRECK",cell,3)
    var fatal: Dictionary={"origin":origin,"target":cell,"attacker_role":"missile_boat","defender_role":"submarine","damage":2,"destroyed":true}
    receipt("M02","WRECK",fatal)
    check(ctrl.play_wreck({"actor":wreck,"unit_id":"WRECK","cell":cell,"faction":0,"viewer":0}),"real wreck accepted")
    var wreck_audio: Node=board.claim_native_wreck(owner,"WRECK","submarine")
    check(wreck_audio==audio,"wreck receipt granted")
    ctrl.bind_confirmed_wreck_sfx(wreck,wreck_audio,owner)
    check(board.claim_native_wreck(owner,"WRECK","submarine")==null,"wreck grant once")
    board._flush_sfx_receipts()
    check(cues==["missile"],"only primary at first")
    ctrl.advance(0.50)
    check(cues==["missile"],"sink marker not yet reached")
    ctrl.advance(0.40)
    check(cues==["missile","sinking_hull"] and wreck.get_node("WaterFX/Disturbance").is_visible_in_tree() and not wreck.get_node("Body/Damage/Fire").is_visible_in_tree(),"sink with bubbles and without fire")
    var dead:Dictionary={"terrain":[["water"]],"units":[{"id":"WRECK","role":"submarine","hp":0,"pos":cell,"faction":0}]}
    var carried:Array[Dictionary]=ctrl.take_wrecks(dead,dead)
    check(carried.size()==1,"wreck and lease transferred")
    var next_scene:=Node3D.new()
    next_scene.set_meta("visual_only",true)
    next_scene.set_meta("viewer",0)
    next_scene.set_meta("public_cells",cells)
    root.add_child(next_scene)
    var next_ctrl:=Actions.new()
    next_scene.add_child(next_ctrl)
    next_ctrl.set_process(false)
    if carried.size()==1:
        check(next_ctrl.resume_wreck(carried[0]),"real public wreck resumes")
        check(not next_ctrl.resume_wreck(carried[0]),"duplicate resume rejected")
        check(carried[0]["sfx"].live(),"duplicate resume does not invalidate active lease")
    next_ctrl.advance(2.0)
    check(cues.size()==2,"carried sink not repeated")
    board.release_sfx_3d_owner(owner)
    reset_audio()
    audio.cue_requested.disconnect(_request)
    audio.cue_started.disconnect(_start)
    await create_timer(0.35,true,false,true).timeout
    next_scene.queue_free()
    scene.queue_free()
    owner.queue_free()
    board.queue_free()
    await process_frame
    await process_frame
    print("M06 native SFX: checks=%d failures=%d"%[checks,failures])
    quit(1 if failures else 0)
