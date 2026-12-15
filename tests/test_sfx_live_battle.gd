extends SceneTree
const Board=preload("res://scripts/ui/TouchBoard.gd")
const Player=preload("res://scripts/audio/SfxPlayerV1.gd")
const G11=preload("res://scripts/ui/G11BattleActionsV29.gd")
const G13=preload("res://scripts/ui/G13BattleActionsV70.gd")
const Context=preload("res://scripts/ui/G11BattleContextV25.gd")
const Terrain=preload("res://scripts/ui/BattleTerrain3D.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Biomes=preload("res://scripts/ui/WinterBattleBiome.gd")
const Clock=preload("res://scripts/audio/SfxRigClockV1.gd")
const Lease=preload("res://scripts/audio/SfxNativeLeaseV1.gd")
var failures:=0
var cues: Array[String]=[]
func _initialize() -> void:
    call_deferred("_run")
func check(ok: bool,message: String) -> void:
    if not ok:
        failures+=1
        push_error("SFX live battle: "+message)
func _on_cue(cue: String) -> void:
    cues.append(cue)

func _reset_on_cue(_cue: String, audio: Node) -> void:
    audio.stop_all()

func _run() -> void:
    var board:=Board.new()
    root.add_child(board)
    board.set_process(false)
    var owner:=Control.new()
    root.add_child(owner)
    var outsider:=Control.new()
    root.add_child(outsider)
    var audio: Node=board.get("_sfx") as Node
    audio.set_process(false)
    audio.connect("cue_requested",_on_cue)
    board.set_sfx_3d_owner(owner)
    var effect: Dictionary={"origin":Vector2i(1,1),"target":Vector2i(2,1),"attacker_role":"mlrs","defender_role":"tank","damage":2}
    board._route_sfx_receipt({"kind":"attack","id":"G11-H","role":"mlrs","effect":effect})
    check(cues.is_empty(),"defer public receipt before native acceptance")
    check(board.claim_native_sfx(outsider,"G11-H","attack","mlrs")==null,"wrong view cannot claim")
    check(board.claim_native_sfx(owner,"other","attack","mlrs")==null,"wrong unit cannot claim")
    check(board.claim_native_sfx(owner,"G11-H","move","mlrs")==null,"wrong action cannot claim")
    check(board.claim_native_sfx(owner,"G11-H","attack","mlrs")==audio,"exact receipt returns one player")
    check(board.claim_native_sfx(owner,"G11-H","attack","mlrs")==null,"receipt cannot be claimed twice")
    board._flush_sfx_receipts()
    check(cues.is_empty(),"claimed generic launch suppressed")
    audio._process(0.39)
    check(cues==["explosion_light"],"public hit retained after native launch")
    audio.stop_all()
    cues.clear()
    board._route_sfx_receipt({"kind":"attack","id":"G11-H","role":"mlrs","effect":effect})
    board._flush_sfx_receipts()
    check(cues==["rocket_salvo"],"unclaimed/rejected native falls back once")
    audio.stop_all()
    cues.clear()
    var hidden: Dictionary=effect.duplicate()
    hidden["origin"]=Vector2i(-1,-1)
    hidden["attacker_role"]=""
    board._route_sfx_receipt({"kind":"attack","id":"","role":"","effect":hidden})
    check(board.claim_native_sfx(owner,"G11-H","attack","mlrs")==null,"hidden origin cannot be claimed")
    board._flush_sfx_receipts()
    audio._process(1.0)
    check(cues==["impact_metal"],"hidden origin only exposes public material")
    audio.stop_all()
    cues.clear()
    # Exact native target may replace its generic impact, never the launch.
    var naval: Dictionary={"origin":Vector2i(1,1),"target":Vector2i(2,1),"attacker_role":"tank","defender_role":"corvette","damage":2}
    board._route_sfx_receipt({"kind":"attack","id":"G09","role":"tank","target_id":"M03","effect":naval})
    check(board.claim_native_hit(outsider,"M03","corvette").is_empty(),"foreign view cannot claim impact")
    check(board.claim_native_hit(owner,"M07","corvette").is_empty(),"wrong target cannot claim impact")
    check(board.claim_native_hit(owner,"M03","landing_ship").is_empty(),"wrong target role cannot claim impact")
    var hit_claim: Dictionary=board.claim_native_hit(owner,"M03","corvette")
    check(hit_claim.get("audio")==audio and hit_claim.get("cue")=="explosion_heavy","known visible heavy weapon supplies native target cue")
    check(board.claim_native_hit(owner,"M03","corvette").is_empty(),"no duplicate target claim")
    board._flush_sfx_receipts()
    check(cues==["tank_cannon"] and audio._pending.is_empty(),"native target does not suppress actual source")
    audio.stop_all()
    cues.clear()
    naval["origin"]=Vector2i(-1,-1)
    naval["attacker_role"]=""
    board._route_sfx_receipt({"kind":"attack","id":"","role":"","target_id":"M03","effect":naval})
    check(board.claim_native_hit(owner,"M03","corvette").get("cue")=="impact_metal","hidden source remains material-only in native hit")
    board._flush_sfx_receipts()
    check(cues.is_empty() and audio._pending.is_empty(),"no duplicate or hidden weapon")
    naval["destroyed"]=true
    board._route_sfx_receipt({"kind":"attack","id":"","role":"","target_id":"M03","effect":naval})
    check(board.claim_native_hit(owner,"M03","corvette").is_empty(),"wreck never claimed as surviving hit")
    board._flush_sfx_receipts()
    check(audio._pending.size()==1 and audio._pending[0]["cue"]=="sinking_hull","unclaimed destruction keeps fallback")
    audio.stop_all()
    board._route_sfx_receipt({"kind":"attack","id":"","role":"","target_id":"M03","effect":naval})
    check(board.claim_native_wreck(outsider,"M03","corvette")==null,"foreign view cannot claim wreck")
    check(board.claim_native_wreck(owner,"wrong","corvette")==null,"wrong wreck identity rejected")
    check(board.claim_native_wreck(owner,"M03","corvette")==audio,"accepted exact wreck owns destruction")
    check(board.claim_native_wreck(owner,"M03","corvette")==null,"wreck cannot be claimed twice")
    board._flush_sfx_receipts()
    check(audio._pending.size()==1 and audio._pending[0]["cue"]=="impact_metal","native wreck preserves generic material impact")
    audio._process(0.3)
    check(cues==["impact_metal"],"primary impact retained")
    var wreck_lease:=Lease.new()
    check(wreck_lease.bind(audio,owner),"wreck lease binds")
    wreck_lease.once_at(0.1,0.24,"sinking_hull",-15.0)
    check(cues.size()==1,"silent before native sink marker")
    wreck_lease.once_at(0.5,0.24,"sinking_hull",-15.0)
    wreck_lease.once_at(0.9,0.24,"sinking_hull",-15.0)
    check(cues==["impact_metal","sinking_hull"],"sink marker once across carried frames")
    audio.stop_all()
    cues.clear()
    # Counter casualties use their own participant, not the primary target.
    var counter: Dictionary={"origin":Vector2i(1,1),"target":Vector2i(2,1),"attacker_role":"patrol","defender_role":"tank","damage":2,"counter_damage":5,"counter_destroyed":true}
    board._route_sfx_receipt({"kind":"attack","id":"M01","role":"patrol","target_id":"G09","effect":counter})
    check(board.claim_native_wreck(outsider,"M01","patrol")==null,"foreign counter wreck owner rejected")
    check(board.claim_native_wreck(owner,"M01","corvette")==null,"wrong counter casualty role rejected")
    check(board.claim_native_wreck(owner,"M01","patrol")==audio,"public counter casualty native wreck accepted")
    check(board.claim_native_wreck(owner,"M01","patrol")==null,"counter wreck claimed exactly once")
    board._flush_sfx_receipts()
    check(cues==["mounted_mg"] and audio._pending.size()==3,"native counter wreck preserves launch, initial hit and counter exchange")
    audio._process(1.0)
    check(cues==["mounted_mg","impact_metal","tank_cannon","explosion_heavy"],"counter exchange uses visible weapon and no duplicate wreck")
    audio.stop_all()
    cues.clear()
    counter["origin"]=Vector2i(-1,-1)
    board._route_sfx_receipt({"kind":"attack","id":"M01","role":"patrol","target_id":"G09","effect":counter})
    check(board.claim_native_wreck(owner,"M01","patrol")==null,"hidden origin cannot claim a counter wreck")
    board._flush_sfx_receipts()
    audio._process(1.0)
    check(cues==["impact_metal"],"hidden counter casualty emits only public target material")
    audio.stop_all()
    cues.clear()
    var air: Dictionary={"origin":Vector2i(1,1),"target":Vector2i(2,1),"attacker_role":"fighter","defender_role":"bomber","damage":2,"counter_damage":3}
    board._route_sfx_receipt({"kind":"attack","id":"A07","role":"fighter","target_id":"A08","effect":air})
    check(board.claim_native_hit(owner,"A08","bomber").get("cue")=="explosion_light","A08 receives public missile impact")
    check(board.claim_native_hit(owner,"A07","fighter").get("cue")=="explosion_light","A07 receives counter payload impact")
    check(board.claim_native_hit(owner,"A07","fighter").is_empty(),"counter impact once")
    board._flush_sfx_receipts()
    check(cues==["missile"] and audio._pending.size()==1 and audio._pending[0]["cue"]=="bomb_release","both native hits preserve both launch reports")
    audio.stop_all()
    cues.clear()
    air["origin"]=Vector2i(-1,-1)
    board._route_sfx_receipt({"kind":"attack","id":"A07","role":"fighter","target_id":"A08","effect":air})
    check(board.claim_native_hit(owner,"A07","fighter").is_empty(),"hidden attacker cannot claim reverse impact")
    check(board.claim_native_hit(owner,"A08","bomber").get("cue")=="impact_airframe","hidden source remains material-only for A08")
    board._flush_sfx_receipts()
    check(cues.is_empty() and audio._pending.is_empty(),"no extra hidden impact or launch")
    audio.stop_all()
    # A08 cannot claim a launch unless the caller supplies a real payload pulse.
    var bomb: Dictionary={"origin":Vector2i(1,1),"target":Vector2i(2,1),"attacker_role":"bomber","defender_role":"tank","damage":2}
    board._route_sfx_receipt({"kind":"attack","id":"A08-H","role":"bomber","effect":bomb})
    check(board.claim_native_sfx(owner,"A08-H","attack","bomber")==null,"bay pose alone cannot claim payload")
    check(board.claim_native_sfx(owner,"A08-H","attack","bomber",true)==audio,"confirmed payload claim")
    board._flush_sfx_receipts()
    check(cues.is_empty() and audio._pending.is_empty(),"actual pulse owns its primary explosion and generic launch")
    var old_lease:=Lease.new()
    check(old_lease.bind(audio,owner),"shared native lease binds visible owner")
    audio.stop_all()
    old_lease.cue("missile",-10.0)
    check(cues.is_empty() and not old_lease.live(),"old scope cannot emit after pause/reset")
    # Exercise the actual public before/after receipt writer, not only
    # manually constructed downstream dictionaries.
    var receipt_before: Dictionary={"faction":0,"fog_enabled":false,"units":[
        {"id":"P","pos":Vector2i(0,0),"role":"patrol","faction":0,"hp":5,"vision":1},
        {"id":"T","pos":Vector2i(1,0),"role":"tank","faction":1,"hp":10,"vision":1}]}
    var receipt_after: Dictionary=receipt_before.duplicate(true)
    receipt_after["units"][0]["hp"]=0
    receipt_after["units"][1]["hp"]=8
    board._record_attack_effect(receipt_before,{"state":receipt_after,"counter_damage":9},"P","T")
    var facts: Dictionary=board.combat_effects.back()
    check(facts.get("counter_damage")==5 and facts.get("counter_destroyed")==true,"real receipt caps counter overkill and identifies casualty")
    check(board.claim_native_wreck(owner,"P","patrol")==audio,"real receipt owns exact casualty")
    board._flush_sfx_receipts()
    audio.stop_all()
    cues.clear()
    receipt_after["units"][0]["hp"]=5
    board._record_attack_effect(receipt_before,{"state":receipt_after,"counter_damage":9},"P","T")
    facts=board.combat_effects.back()
    check(facts.get("counter_damage")==0 and facts.get("counter_destroyed")==false,"no observed loss means no counter effect")
    check(board.claim_native_hit(owner,"P","patrol").is_empty(),"no false native hit claim")
    board._flush_sfx_receipts()
    audio.stop_all()
    cues.clear()
    receipt_after["units"].remove_at(0)
    board._record_attack_effect(receipt_before,{"state":receipt_after,"counter_damage":5,"consumed_unit_id":"P"},"P","T")
    facts=board.combat_effects.back()
    check(facts.get("consumed")==true and facts.get("counter_destroyed")==false,"consumed actor not a counter wreck")
    check(board.claim_native_wreck(owner,"P","patrol")==null,"no duplicate consumed wreck")
    board._flush_sfx_receipts()
    audio.stop_all()
    cues.clear()
    # Real fog predicate: the human target sees only its radius-one diamond.
    var fog_before: Dictionary={"faction":0,"fog_enabled":true,"terrain":[],
        "units":[{"id":"P","pos":Vector2i(4,4),"role":"patrol","faction":1,"hp":5,"vision":1},
                 {"id":"T","pos":Vector2i(0,0),"role":"tank","faction":0,"hp":10,"vision":1}]}
    for y in range(8):
        fog_before["terrain"].append(["plain","plain","plain","plain","plain","plain","plain","plain","plain","plain"])
    var fog_after: Dictionary=fog_before.duplicate(true)
    fog_after["units"][0]["hp"]=0
    fog_after["units"][1]["hp"]=8
    var effect_count: int=board.combat_effects.size()
    board._record_attack_effect(fog_before,{"state":fog_after,"counter_damage":5},"P","T")
    check(board.combat_effects.size()==effect_count+1,"visible target gets a real fog-filtered receipt")
    facts=board.combat_effects.back()
    check(facts.get("origin")==Vector2i(-1,-1) and facts.get("attacker_role")=="" and facts.get("counter_damage")==0 and facts.get("counter_destroyed")==false,"real fog receipt strips hidden origin and reverse casualty")
    board._flush_sfx_receipts()
    audio._process(1.0)
    check(cues==["impact_metal"],"real hidden receipt only emits target material")
    audio.stop_all()
    cues.clear()
    # Application pause invalidates deferred board receipts even if the
    # same view is visible again before the deferred call gets its turn.
    board._route_sfx_receipt({"kind":"attack","id":"G11-H","role":"mlrs","effect":effect})
    var active_epoch: int=audio.scope_epoch()
    audio.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
    check(audio.scope_epoch()!=active_epoch and audio._suspended,"real pause invalidates active audio epoch")
    check(board.claim_native_sfx(owner,"G11-H","attack","mlrs")==null,"stale receipt after pause cannot claim")
    # Simulate a scene callback queued while suspended and delivered after
    # resume. A second epoch invalidation prevents its playback.
    board._route_sfx_receipt({"kind":"attack","id":"G11-H","role":"mlrs","effect":effect})
    var suspended_epoch: int=audio.scope_epoch()
    audio.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
    check(not audio._suspended and audio.scope_epoch()!=suspended_epoch,"resume rejects suspended epoch")
    check(board.claim_native_sfx(owner,"G11-H","attack","mlrs")==null,"receipt produced while suspended cannot claim")
    board._flush_sfx_receipts()
    check(cues.is_empty() and audio._pending.is_empty(),"both stale deferred board receipts are dropped")
    board._route_sfx_receipt({"kind":"attack","id":"G11-H","role":"mlrs","effect":effect})
    board._route_sfx_receipt({"kind":"attack","id":"G11-H","role":"mlrs","effect":effect})
    var reset_callback: Callable=_reset_on_cue.bind(audio)
    audio.connect("cue_requested",reset_callback,CONNECT_ONE_SHOT)
    board._flush_sfx_receipts()
    check(cues==["rocket_salvo"] and audio._pending.is_empty(),"reset during board batch cancels remaining receipts and delayed hits")
    cues.clear()
    board._route_sfx_receipt({"kind":"attack","id":"G11-H","role":"mlrs","effect":effect})
    board._flush_sfx_receipts()
    check(cues==["rocket_salvo"],"new scope accepts fresh public events")
    audio.stop_all()
    cues.clear()
    # Real movement writer selects the public destination surface.
    var move_before: Dictionary={"faction":0,"fog_enabled":false,"weather":"clear","visual_biome":"desert",
        "terrain":[],"units":[{"id":"I","pos":Vector2i(0,0),"role":"line","faction":0,"hp":10,"vision":1}]}
    for y in range(8):
        move_before["terrain"].append(["plain","plain","plain","plain","plain","plain","plain","plain","plain","plain"])
    var move_after: Dictionary=move_before.duplicate(true)
    move_after["units"][0]["pos"]=Vector2i(1,0)
    board._record_move_effect(move_before,move_after,"I")
    board._flush_sfx_receipts()
    audio._process(0.2)
    check(cues==["step_sand","step_sand"],"public desert destination emits two sand contacts")
    audio.stop_all()
    cues.clear()
    move_after["terrain"][0][1]="road"
    board._record_move_effect(move_before,move_after,"I")
    board._flush_sfx_receipts()
    audio._process(0.2)
    check(cues==["step_urban","step_urban"],"destination road overrides desert")
    audio.stop_all()
    cues.clear()
    move_after["terrain"][0][1]="mountain"
    board._record_move_effect(move_before,move_after,"I")
    board._flush_sfx_receipts()
    audio._process(0.2)
    check(cues==["step_gravel","step_gravel"],"destination mountain uses rock contact")
    audio.stop_all()
    cues.clear()
    move_after["visual_biome"]="winter"
    board._record_move_effect(move_before,move_after,"I")
    board._flush_sfx_receipts()
    audio._process(0.2)
    check(cues==["step_snow","step_snow"],"public winter surface even without snowfall")
    audio.stop_all()
    cues.clear()
    move_before["fog_enabled"]=true
    move_after["fog_enabled"]=true
    move_before["units"][0]["faction"]=1
    move_after["units"][0]["faction"]=1
    board._record_move_effect(move_before,move_after,"I")
    board._flush_sfx_receipts()
    audio._process(0.2)
    check(cues.is_empty() and audio._pending.is_empty(),"hidden enemy movement has no footsteps")
    # Actual 3D tactical models, not a fake audio-only controller.
    var state: Dictionary=Context.make_state(0,Biomes.TEMPERATE)
    state["units"].append(Roles.make_unit("G13-H",0,Vector2i(4,6),"mobile_aa"))
    var unchanged: Dictionary=state.duplicate(true)
    var scene: Node3D=Terrain.build(state,"G11-H",0)
    if scene==null:
        check(false,"native battle scene")
        quit(1)
        return
    root.add_child(scene)
    var rocket:=scene.find_child("G11V29_AccionesBatalla",true,false) as G11
    var aa:=scene.find_child("G13V70_AccionesBatalla",true,false) as G13
    var model:=scene.find_child("Unidad3D_G11-H",true,false) as Node3D
    var aa_model:=scene.find_child("Unidad3D_G13-H",true,false) as Node3D
    check(rocket!=null and aa!=null and model!=null and aa_model!=null,"native public models and controllers")
    if rocket!=null and model!=null:
        check(rocket.play("G11-H","attack",model.position),"native G11 attack")
        rocket.set_process(false)
        rocket.bind_confirmed_sfx(audio,owner)
        rocket.advance(G11.FIRST_SHOT-0.01)
        check(cues.is_empty(),"G11 no early launch sound")
        rocket.advance(0.02)
        check(cues==["rocket_pulse"],"G11 first native launch")
        rocket.advance(G11.ATTACK_TIME)
        check(cues.count("rocket_pulse")==G11.SHOT_COUNT,"G11 exactly 12 requests with skipped frames")
        rocket.advance(1.0)
        check(cues.size()==G11.SHOT_COUNT,"G11 no replay after stop")
        cues.clear()
        check(rocket.play("G11-H","attack",model.position),"second native G11 attack")
        rocket.set_process(false)
        rocket.bind_confirmed_sfx(audio,owner)
        owner.hide()
        rocket.advance(G11.ATTACK_TIME)
        check(cues.is_empty(),"hidden owner cancels native audio")
        owner.show()
    if aa!=null and aa_model!=null:
        check(aa.play("G13-H","attack",aa_model.position),"native G13 attack")
        aa.set_process(false)
        aa.bind_confirmed_sfx(audio,owner)
        aa.advance(G13.ATTACK_TIME*0.07)
        check(cues.is_empty(),"G13 silent before muzzle phase")
        aa.advance(G13.ATTACK_TIME)
        check(cues.count("autocannon_pulse")==Clock.markers("mobile_aa","attack_air").size(),"G13 exact native marker count")
    check(state==unchanged,"audio and animation never mutate tactical state")
    cues.clear()
    board._route_sfx_receipt({"kind":"move","id":"G11-H","role":"mlrs","weather":"clear"})
    board.release_sfx_3d_owner(owner)
    board._flush_sfx_receipts()
    check(cues.is_empty(),"close clears pending 3D audio")
    # Finish native scopes before freeing the real battle and board.
    wreck_lease.cancel()
    old_lease.cancel()
    wreck_lease=null
    old_lease=null
    check(not audio.is_connected("cue_requested",reset_callback),"one-shot battle reset disconnected")
    reset_callback=Callable()
    audio.disconnect("cue_requested",_on_cue)
    audio.stop_all()
    await create_timer(0.35,true,false,true).timeout
    scene.queue_free()
    board.queue_free()
    owner.queue_free()
    outsider.queue_free()
    await process_frame
    await process_frame
    check(not is_instance_valid(scene) and not is_instance_valid(board) and not is_instance_valid(audio),"battle and mixer freed")
    print("SFX live battle: failures=%d" % failures)
    quit(1 if failures else 0)
