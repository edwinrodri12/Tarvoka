extends SceneTree
# Real M02 native model and board receipt ownership, without synthetic playback.
const Art=preload("res://scripts/ui/M02MissileBoatV1.gd")
const Actions=preload("res://scripts/ui/M02BattleActionsV1.gd")
const Board=preload("res://scripts/ui/TouchBoard.gd")
const Mixer=preload("res://scripts/audio/SfxMixerV1.gd")
var failures: int=0
var cues: Array[String]=[]
var started: Array[String]=[]
var board: Board
var owner: Control
var audio: Node

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool,label: String) -> void:
    if not ok:
        failures+=1
        push_error("M02 SFX tactical: "+label)

func _request(cue: String) -> void:
    cues.append(cue)

func _start(cue: String) -> void:
    started.append(cue)

func reset_audio() -> void:
    audio.stop_all()
    cues.clear()
    started.clear()

func scene_for(cells: Dictionary) -> Node3D:
    var scene:=Node3D.new()
    scene.set_meta("visual_only",true)
    scene.set_meta("viewer",0)
    scene.set_meta("public_cells",cells)
    var controller:=Actions.new()
    controller.name="M02_AccionesBatalla"
    scene.add_child(controller)
    root.add_child(scene)
    controller.set_process(false)
    return scene

func boat(scene: Node3D,id: String,cell: Vector2i,stage: int=0) -> Node3D:
    var actor:=Art.build(0,8)
    actor.name="Unidad3D_"+id
    actor.set_meta("cell",cell)
    actor.set_meta("faction",0)
    Art.pose(actor,"idle",0.0,stage)
    if scene!=null:
        scene.add_child(actor)
    return actor

func receipt(id: String,target: String,effect: Dictionary) -> void:
    board._route_sfx_receipt({"kind":"attack","id":id,"role":effect["attacker_role"],"target_id":target,"effect":effect})

func _run() -> void:
    if DisplayServer.get_name()=="headless":
        push_error("M02 SFX tactical needs real display and Dummy audio")
        quit(1)
        return
    board=Board.new()
    root.add_child(board)
    board.set_process(false)
    owner=Control.new()
    root.add_child(owner)
    audio=board.get("_sfx") as Node
    if not is_instance_valid(audio):
        push_error("M02 SFX tactical requires actual board mixer")
        quit(1)
        return
    audio.set_process(false)
    audio.prewarm_enabled=false
    Mixer.ensure()
    AudioServer.set_bus_mute(AudioServer.get_bus_index(Mixer.SFX),false)
    audio.cue_requested.connect(_request)
    audio.cue_started.connect(_start)
    board.set_sfx_3d_owner(owner)
    var cell:=Vector2i(1,0)
    var cells: Dictionary={Vector2i(0,0):{"kind":"water","seen":true,"visible":true},cell:{"kind":"water","seen":true,"visible":true}}
    var scene:=scene_for(cells)
    var ctrl:=scene.get_node("M02_AccionesBatalla") as Actions
    var actor:=boat(scene,"M02",cell)
    var shot: Dictionary={"origin":cell,"target":Vector2i(2,0),"attacker_role":"missile_boat","defender_role":"tank","damage":2}
    var action: Dictionary={"id":"M02","kind":"attack","cell":cell,"faction":0}
    receipt("M02","G09",shot)
    check(ctrl.play(action),"accepted real attack")
    check(board.claim_native_sfx(owner,"wrong","attack","missile_boat")==null,"wrong participant rejected")
    check(board.claim_native_sfx(owner,"M02","attack","missile_boat")==audio,"public accepted launch")
    ctrl.bind_confirmed_sfx("M02","attack",audio,owner)
    check(board.claim_native_sfx(owner,"M02","attack","missile_boat")==null,"duplicate launch rejected")
    board._flush_sfx_receipts()
    check(cues.is_empty(),"no generic duplicate or early launch")
    ctrl.advance(0.18)
    check(cues.is_empty(),"silent before real attack marker")
    ctrl.advance(0.12)
    check(cues==["missile"] and started==["missile"] and actor.get_node("Body/Damage/ActionFlash").is_visible_in_tree(),"native launch exactly at visible peak")
    audio._process(0.39)
    check(cues==["missile"],"fallback target impact not before native launch")
    audio._process(0.02)
    check(cues==["missile","explosion_light"],"unclaimed target impact remains")
    ctrl.advance(2.0)
    check(cues.size()==2,"no repeated native launch on completion")
    reset_audio()
    receipt("M02","G09",shot)
    board._flush_sfx_receipts()
    check(cues==["missile"],"unclaimed public launch keeps fallback")
    reset_audio()
    receipt("M02","G09",shot)
    check(ctrl.play(action),"second public attack accepted")
    var claim: Node=board.claim_native_sfx(owner,"M02","attack","missile_boat")
    ctrl.bind_confirmed_sfx("M02","attack",claim,owner)
    board._flush_sfx_receipts()
    cells[cell]["visible"]=false
    ctrl.advance(1.0)
    check(cues.is_empty(),"visibility loss cancels pending launch")
    cells[cell]["visible"]=true
    reset_audio()

    var move: Dictionary={"id":"M02","kind":"move","cell":cell,"faction":0,"origin":Vector2i(0,0),"heading":Vector2i(1,0),"translate":true}
    board._route_sfx_receipt({"kind":"move","id":"M02","role":"missile_boat","weather":"clear"})
    check(ctrl.play(move),"public move accepted")
    ctrl.bind_confirmed_sfx("M02","move",board.claim_native_sfx(owner,"M02","move","missile_boat"),owner)
    board._flush_sfx_receipts()
    ctrl.advance(0.10)
    check(cues==["boat_light"] and actor.get_node("WaterFX/Wake").is_visible_in_tree(),"native motor with wake")
    cells[cell]["visible"]=false
    ctrl.advance(0.10)
    for voice in audio.get("_voices"):
        check(not voice.playing,"hidden move releases owned loop")
    cells[cell]["visible"]=true
    ctrl.advance(1.0)
    check(cues==["boat_light"],"no resurrection after visibility returns")
    reset_audio()

    Art.pose(actor,"idle",0.0,3)
    var hit: Dictionary={"origin":Vector2i(-1,-1),"target":cell,"attacker_role":"","defender_role":"missile_boat","damage":2}
    receipt("","M02",hit)
    check(board.claim_native_sfx(owner,"M02","attack","missile_boat")==null,"hidden origin cannot claim launch")
    check(ctrl.play({"id":"M02","kind":"impact","cell":cell,"faction":0}),"actual public impact")
    var target: Dictionary=board.claim_native_hit(owner,"M02","missile_boat")
    check(target.get("audio")==audio and target.get("cue")=="impact_metal","hidden weapon remains material-only")
    if not target.is_empty():
        ctrl.bind_confirmed_hit_sfx("M02",target["audio"],owner,target["cue"])
    check(board.claim_native_hit(owner,"M02","missile_boat").is_empty(),"duplicate hit rejected")
    board._flush_sfx_receipts()
    ctrl.advance(0.05)
    check(cues.is_empty(),"no early impact or surviving fire")
    ctrl.advance(0.08)
    check(cues==["impact_metal","fire_loop"] and actor.get_node("Body/Damage/ImpactFlash").is_visible_in_tree(),"visible impact and D3 fire")
    ctrl.advance(1.0)
    for voice in audio.get("_voices"):
        if voice.get_meta("cue","")=="fire_loop":
            check(not voice.playing,"surviving fire scope ends")
    reset_audio()

    # Deferred board receipts and native leases share the effects generation.
    receipt("M02","G09",shot)
    check(Mixer.set_level("effects",0) and Mixer.set_level("effects",80),"quick mute before deferred receipt flush")
    check(board.claim_native_sfx(owner,"M02","attack","missile_boat")==null,"old receipt cannot be claimed after mute")
    board._flush_sfx_receipts()
    audio._process(2.0)
    check(cues.is_empty(),"old deferred report and damage stay silent")
    check(Mixer.set_level("effects",0),"muted receipt start")
    receipt("M02","G09",shot)
    check(Mixer.set_level("effects",80),"unmute before flush")
    check(board.claim_native_sfx(owner,"M02","attack","missile_boat")==null,"muted-start receipt cannot be claimed")
    board._flush_sfx_receipts()
    check(cues.is_empty(),"muted-start receipt never resurrects")
    reset_audio()
    Art.pose(actor,"idle",0.0,0)
    receipt("M02","G09",shot)
    check(ctrl.play(action),"native action before mute transition")
    ctrl.bind_confirmed_sfx("M02","attack",board.claim_native_sfx(owner,"M02","attack","missile_boat"),owner)
    board._flush_sfx_receipts()
    check(Mixer.set_level("effects",0) and Mixer.set_level("effects",80),"quick mute before native flash")
    ctrl.advance(0.30)
    check(cues.is_empty() and actor.get_node("Body/Damage/ActionFlash").is_visible_in_tree(),"visual action preserved, stale sound canceled")
    ctrl.advance(2.0)
    audio._process(2.0)
    check(cues.is_empty(),"native and generic tails share old generation")
    reset_audio()
    receipt("M02","G09",shot)
    check(Mixer.set_level("ambience",0) and Mixer.set_level("ambience",65),"independent ambient transition")
    check(ctrl.play(action),"fresh native attack after ambient change")
    ctrl.bind_confirmed_sfx("M02","attack",board.claim_native_sfx(owner,"M02","attack","missile_boat"),owner)
    board._flush_sfx_receipts()
    ctrl.advance(0.30)
    check(cues==["missile"],"ambient change preserves public native launch")
    ctrl.advance(2.0)
    reset_audio()

    # Counterfire is a distinct public defender action, never a second
    # claim on the primary attacker. Real impact precedes its queued launch.
    var reverse_cell:=Vector2i(0,0)
    var reverse_boat:=boat(scene,"REVERSE",reverse_cell)
    reverse_boat.set_meta("faction",1)
    var reverse_effect: Dictionary={"origin":cell,"target":reverse_cell,"attacker_role":"tank","defender_role":"missile_boat","damage":2,"counter_damage":3}
    var outsider:=Control.new()
    root.add_child(outsider)
    receipt("G09","REVERSE",reverse_effect)
    check(board.claim_native_counter_sfx(outsider,"REVERSE","missile_boat")==null,"foreign counter owner rejected")
    check(board.claim_native_counter_sfx(owner,"G09","missile_boat")==null,"primary attacker cannot claim defender launch")
    check(board.claim_native_counter_sfx(owner,"REVERSE","patrol")==null,"wrong counter role rejected")
    var reverse_hit: Dictionary={"id":"REVERSE","kind":"impact","cell":reverse_cell,"faction":1}
    var reverse_attack: Dictionary={"id":"REVERSE","kind":"attack","cell":reverse_cell,"faction":1,"counter":true,"viewer":0}
    check(ctrl.play(reverse_hit) and ctrl.play(reverse_attack),"real defender hit and queued counter accepted")
    var reverse_claim: Dictionary=board.claim_native_hit(owner,"REVERSE","missile_boat")
    check(reverse_claim.get("audio")==audio and reverse_claim.get("cue")=="explosion_heavy","public primary impact claimed separately")
    if not reverse_claim.is_empty():
        ctrl.bind_confirmed_hit_sfx("REVERSE",reverse_claim["audio"],owner,reverse_claim["cue"])
    var reverse_audio: Node=board.claim_native_counter_sfx(owner,"REVERSE","missile_boat")
    check(reverse_audio==audio,"exact live counter launch accepted")
    ctrl.bind_confirmed_sfx("REVERSE","attack",reverse_audio,owner)
    check(board.claim_native_counter_sfx(owner,"REVERSE","missile_boat")==null,"counter launch claimed once")
    board._flush_sfx_receipts()
    check(cues==["tank_cannon"],"primary launch preserved without generic duplicate")
    ctrl.advance(0.15)
    check(cues==["tank_cannon","explosion_heavy"] and reverse_boat.get_node("Body/Damage/ImpactFlash").is_visible_in_tree(),"actual defender impact first")
    ctrl.advance(0.50)
    ctrl.advance(0.18)
    check(cues.size()==2,"queued counter silent before its flash")
    ctrl.advance(0.12)
    check(cues==["tank_cannon","explosion_heavy","missile"] and reverse_boat.get_node("Body/Damage/ActionFlash").is_visible_in_tree(),"actual counter flash owns one missile")
    audio._process(0.99)
    check(cues.size()==3,"fallback reverse hit waits for nominal counter flash")
    audio._process(0.02)
    check(cues==["tank_cannon","explosion_heavy","missile","explosion_light"],"reverse damage remains audible")
    ctrl.advance(2.0)
    check(cues.size()==4,"completed counter never repeats")
    reset_audio()

    receipt("G09","REVERSE",reverse_effect)
    board._flush_sfx_receipts()
    audio._process(1.0)
    check(cues==["tank_cannon","explosion_heavy","missile","explosion_light"],"rejected/unclaimed counter retains generic path")
    reset_audio()
    for invalid in [{"counter_damage":0},{"destroyed":true},{"consumed":true},{"structure":true},{"origin":Vector2i(-1,-1)},{"target":Vector2i(-1,-1)}]:
        var invalid_effect: Dictionary=reverse_effect.duplicate()
        invalid_effect.merge(invalid,true)
        receipt("G09","REVERSE",invalid_effect)
        check(board.claim_native_counter_sfx(owner,"REVERSE","missile_boat")==null,"invalid counter receipt rejected "+str(invalid))
        board._flush_sfx_receipts()
        reset_audio()
    receipt("G09","REVERSE",reverse_effect)
    reset_audio()
    check(board.claim_native_counter_sfx(owner,"REVERSE","missile_boat")==null,"old mixer epoch cannot claim counter")
    board._flush_sfx_receipts()
    check(cues.is_empty(),"stale counter receipt never replays")
    outsider.queue_free()
    reverse_boat.queue_free()

    var wreck:=boat(null,"W",cell,3)
    var wreck_entry: Dictionary={"actor":wreck,"unit_id":"W","cell":cell,"faction":0,"viewer":0}
    hit["destroyed"]=true
    receipt("","W",hit)
    check(ctrl.play_wreck(wreck_entry),"public detached wreck accepted")
    var wreck_audio: Node=board.claim_native_wreck(owner,"W","missile_boat")
    check(wreck_audio==audio,"public destruction claim")
    ctrl.bind_confirmed_wreck_sfx(wreck,wreck_audio,owner)
    check(board.claim_native_wreck(owner,"W","missile_boat")==null,"duplicate destruction denied")
    board._flush_sfx_receipts()
    audio._process(0.2)
    check(cues==["impact_metal"],"native wreck retains public impact")
    ctrl.advance(0.10)
    check(cues==["impact_metal","fire_loop"],"visible sinking fire begins")
    ctrl.advance(1.0)
    check(cues==["impact_metal","fire_loop","sinking_hull"],"one sinking marker at guaranteed midpoint")
    var dead: Dictionary={"terrain":[["water"]],"units":[{"id":"W","role":"missile_boat","hp":0,"pos":cell,"faction":0}]}
    var carried: Array[Dictionary]=ctrl.take_wrecks(dead,dead)
    check(carried.size()==1,"public wreck and lease carried")
    var next_scene:=scene_for(cells)
    var next_ctrl:=next_scene.get_node("M02_AccionesBatalla") as Actions
    if carried.size()==1:
        check(next_ctrl.resume_wreck(carried[0]),"same public wreck resumes")
    scene.queue_free()
    await process_frame
    next_ctrl.advance(2.0)
    check(cues==["impact_metal","fire_loop","sinking_hull"],"carried wreck cannot repeat fire or sink")
    reset_audio()
    audio.cue_requested.disconnect(_request)
    audio.cue_started.disconnect(_start)
    await create_timer(0.35,true,false,true).timeout
    next_scene.queue_free()
    board.queue_free()
    owner.queue_free()
    await process_frame
    await process_frame
    check(not is_instance_valid(audio) and not is_instance_valid(next_scene),"all owners and mixer freed")
    print("M02 SFX tactical: failures=%d"%failures)
    quit(1 if failures else 0)
