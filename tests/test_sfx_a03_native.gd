extends SceneTree
# Actual A03 Studio and committed live battle, followed by boundary fixtures.
# The approved art, movement rules and original A03 suites remain unchanged.
const Art=preload("res://scripts/ui/A03LoiteringArtV1.gd")
const Models=preload("res://scripts/ui/UnitModels3D.gd")
const Actions=preload("res://scripts/ui/A03BattleActionsV1.gd")
const Board=preload("res://scripts/ui/TouchBoard.gd")
const View=preload("res://scripts/ui/Battle3DMapView.gd")
const Session=preload("res://scripts/core/BattleSession.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Rules=preload("res://scripts/core/Rules.gd")
const Mixer=preload("res://scripts/audio/SfxMixerV1.gd")
const Clock=preload("res://scripts/audio/SfxRigClockV1.gd")
var studio:Control
var board:Board
var audio:Node
var cues:Array[String]=[]
var checks:int=0
var failures:int=0
var cell:=Vector2i(1,0)
var origin:=Vector2i(0,0)
var cells:Dictionary

func _initialize()->void:
    call_deferred("_run")

func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:
        failures+=1
        push_error("A03 native SFX: "+label)

func click(action:String)->void:
    var inventory:Control=studio.get("studio_animation_inventory")
    for node in inventory.find_children("*","Button",true,false):
        if node.get_meta("a03_native_action","")==action:
            node.pressed.emit()
            return
    check(false,"missing actual A03 button "+action)

func tick(seconds:float)->void:
    studio.call("_process",seconds)

func active(cue:String="")->int:
    var count:int=0
    if is_instance_valid(audio):
        for voice in audio.get("_voices"):
            if is_instance_valid(voice) and voice.playing and (cue.is_empty() or voice.get_meta("cue","")==cue):
                count+=1
    return count

func reset()->void:
    audio.stop_all()
    cues.clear()

func on_cue(cue:String)->void:
    cues.append(cue)

func studio_test()->void:
    root.size=Vector2i(1280,720)
    studio=(load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene).instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    var picker:=studio.get("role_picker") as OptionButton
    var index:int=Models.ROLES.find("loitering")
    if index<0 or index>=picker.item_count:
        check(false,"approved A03 selector")
        studio.free()
        return
    picker.select(index)
    picker.item_selected.emit(index)
    await process_frame
    studio.set_process(false)
    audio=studio.get("_studio_sfx_player") as Node
    if not is_instance_valid(audio) or not Art.has_model(studio.get("model_root")):
        check(false,"actual A03 native art and audio owner")
        studio.free()
        return
    audio.set_process(false)
    audio.prewarm_enabled=false
    audio.cue_started.connect(on_cue)
    var playback:RefCounted=studio.get("_a03_control")
    for stage in range(5):
        click("damage_%d"%stage)
    click("damage_0")
    check(cues.is_empty() and active()==0,"static damage and repair silent")
    click("a03_move")
    check(cues.is_empty(),"flight button silent before native frame")
    tick(.3)
    check(cues==["drone_rotor"] and active("drone_rotor")==1,"first visible flight one motor")
    var prior:Dictionary=playback.snapshot()
    click("a03_lod6")
    studio.call("_on_faction",3)
    check(playback.snapshot().playback_id==prior.playback_id and active("drone_rotor")==1 and cues.size()==1,"LOD and repaint preserve flight")
    click("a03_move")
    check(playback.snapshot().paused and active()==0,"pause silences flight")
    tick(.4)
    check(cues.size()==1 and playback.snapshot().progress==prior.progress,"paused progress and audio frozen")
    click("a03_move")
    check(cues==["drone_rotor","drone_rotor"] and active("drone_rotor")==1,"resume continuous flight only")
    tick(3.0)
    check(active("drone_rotor")==0 and not playback.snapshot().playing,"flight completion releases motor")
    reset()
    click("a03_impact")
    check(cues.is_empty(),"impact command not a report")
    tick(.2)
    var actor:Node3D=studio.get("model_root")
    check(cues==["impact_airframe"] and actor.get_node("Effects/Flash").is_visible_in_tree(),"one visible impact")
    click("a03_impact")
    click("a03_lod13")
    click("a03_impact")
    tick(2.0)
    check(cues==["impact_airframe"],"impact pause/rebuild/resume never repeats")
    reset()
    click("a03_destroy")
    tick(.2)
    actor=studio.get("model_root")
    check(cues.is_empty() and actor.get_node("Airframe").visible,"before actual consumption flash silent")
    tick(.5)
    check(cues==["explosion_light"] and actor.get_node("Effects/Flash").is_visible_in_tree() and not actor.get_node("Airframe").visible,"destruction sound at actual flash")
    click("a03_destroy")
    click("a03_lod8")
    click("a03_destroy")
    tick(2.0)
    check(cues==["explosion_light"],"one destruction report across pause and LOD")
    reset()
    click("damage_0")
    click("a03_move")
    tick(.2)
    actor=studio.get("model_root")
    actor.hide()
    tick(.1)
    check(active()==0,"hidden actor retires owned flight")
    actor.show()
    tick(.1)
    check(active()==0 and cues==["drone_rotor"],"show cannot resurrect old action")
    click("stop")
    reset()
    click("a03_impact")
    Mixer.set_level("effects",0)
    Mixer.set_level("effects",100)
    tick(.3)
    check(cues.is_empty(),"mute revision retires pending marker")
    click("stop")
    click("a03_move")
    tick(.2)
    check(active("drone_rotor")==1,"fresh flight before role change")
    picker.select(Models.ROLES.find("ucav"))
    picker.item_selected.emit(Models.ROLES.find("ucav"))
    check(active()==0,"role handoff retires A03 audio")
    var weak:WeakRef=weakref(audio)
    studio.free()
    await process_frame
    await process_frame
    await create_timer(.35,true,false,true).timeout
    check(weak.get_ref()==null and Mixer.managed_voice_count()==0,"actual Studio owner released")
    cues.clear()

func plain()->Array:
    var rows:Array=[]
    for y in range(Rules.HEIGHT):
        var row:Array=[]
        for x in range(Rules.WIDTH):
            row.append("plain")
        rows.append(row)
    return rows

func driver(view:Control)->Actions:
    var scene:Node3D=view.get("_scene")
    var ctrl:=scene.get_node_or_null(Actions.DRIVER) as Actions if is_instance_valid(scene) else null
    if ctrl!=null:
        ctrl.set_process(false)
    return ctrl

func make_scene()->Node3D:
    var scene:=Node3D.new()
    scene.set_meta("visual_only",true)
    scene.set_meta("viewer",0)
    scene.set_meta("public_cells",cells)
    root.add_child(scene)
    return scene

func controller(scene:Node3D)->Actions:
    var ctrl:=Actions.new()
    scene.add_child(ctrl)
    ctrl.set_process(false)
    return ctrl

func model(scene:Node3D,id:String,stage:int)->Node3D:
    var actor:=Art.build(0,8)
    actor.name="Unidad3D_"+id
    actor.position=Vector3(2.4,0,0)
    actor.set_meta("cell",cell)
    actor.set_meta("faction",0)
    actor.set_meta("a03_rest_position",actor.position)
    Art.pose(actor,"idle",0.0,stage)
    scene.add_child(actor)
    return actor

func receipt(id:String,fatal:bool=false)->void:
    board._route_sfx_receipt({"kind":"attack","id":"","role":"","target_id":id,"effect":{"origin":Vector2i(-1,-1),"target":cell,"attacker_role":"","defender_role":"loitering","damage":1,"destroyed":fatal}})

func tactical_test()->void:
    board=Board.new()
    root.add_child(board)
    board.set_process(false)
    board.ai_enabled=false
    board.autosave_enabled=false
    board.require_order_confirmation=true
    audio=board.get("_sfx") as Node
    if not is_instance_valid(audio):
        check(false,"actual board audio")
        board.free()
        return
    audio.set_process(false)
    audio.prewarm_enabled=false
    audio.cue_requested.connect(on_cue)
    var view:=View.new()
    root.add_child(view)
    var baseline:=Session.start([Roles.make_unit("a",0,Vector2i(2,2),"loitering"),Roles.make_unit("target",1,Vector2i(4,2),"tank"),Roles.make_unit("remote",1,Vector2i(Rules.WIDTH-1,Rules.HEIGHT-1),"line")],plain(),0,true)
    board.state=baseline.duplicate(true)
    board.selected_id=""
    await process_frame
    check(view.open_from_board(board),"actual A03 live view")
    check(view.tap_battle_cell(Vector2i(2,2)) and view.tap_battle_cell(Vector2i(3,2)),"real preview")
    view.call("_cancel_3d_order")
    check(cues.is_empty() and board.state==baseline,"preview and cancel silent")
    var expected:Dictionary=Session.move(baseline,"a",Vector2i(3,2))
    check(view.tap_battle_cell(Vector2i(2,2)) and view.tap_battle_cell(Vector2i(3,2)) and view.tap_battle_cell(Vector2i(3,2)),"actual confirmed movement")
    var ctrl:=driver(view)
    if ctrl==null:
        check(false,"native A03 driver")
        view.free()
        board.free()
        return
    check(board.state==expected["state"] and ctrl._effects.size()==1 and ctrl._effects[0].has("sfx"),"public accepted movement lease")
    board._flush_sfx_receipts()
    check(cues.is_empty(),"no duplicate generic motor before motion")
    ctrl.advance(.2)
    check(cues==["drone_rotor"] and active("drone_rotor")==1,"one real native flight")
    ctrl.advance(1.0)
    check(active("drone_rotor")==0,"flight completes silently")
    reset()
    expected=Session.attack(board.state,"a","target")
    check(expected.get("valid",false),"existing one-use attack valid")
    check(view.tap_battle_cell(Vector2i(4,2)) and view.tap_battle_cell(Vector2i(4,2)),"real consumption confirmed")
    ctrl=driver(view)
    if ctrl==null:
        check(false,"actual consumed actor controller")
        view.free()
        board.free()
        return
    check(board.state==expected["state"] and ctrl._effects.size()==1 and ctrl._effects[0].get("kind")=="destroy" and not ctrl._effects[0].has("sfx"),"consumption is not a second casualty claim")
    check(board.claim_native_sfx(view,"a","attack","loitering")==null,"no fictitious weapon launch")
    board._flush_sfx_receipts()
    ctrl.advance(.9)
    audio._process(1.0)
    check(cues.count("explosion_light")==1 and cues.count("drone_rotor")==0,"one public target explosion, no duplicate source report")
    ctrl.advance(2.0)
    view.close_view()
    reset()
    # Focused public hit/wreck grant boundary, not a second rules simulation.
    var owner:=Control.new()
    root.add_child(owner)
    board.set_sfx_3d_owner(owner)
    cells={origin:{"kind":"plain","seen":true,"visible":true},cell:{"kind":"plain","seen":true,"visible":true}}
    var scene:=make_scene()
    ctrl=controller(scene)
    var victim:=model(scene,"hit",3)
    receipt("hit")
    check(ctrl.play({"id":"hit","kind":"impact","cell":cell,"faction":0,"viewer":0}),"public impact accepted")
    var claim:Dictionary=board.claim_native_hit(owner,"hit","loitering")
    check(claim.get("cue")=="impact_airframe" and claim.get("audio")==audio,"hidden origin only public material impact")
    if not claim.is_empty():
        ctrl.bind_confirmed_hit_sfx("hit",claim["audio"],owner,claim["cue"])
    check(board.claim_native_hit(owner,"hit","loitering").is_empty(),"duplicate impact claim denied")
    board._flush_sfx_receipts()
    ctrl.advance(.001)
    check(cues.is_empty(),"before visible marker")
    ctrl.advance(.2)
    check(cues==["impact_airframe"] and victim.get_node("Effects/Flash").visible,"one visible impact, no invented flame")
    cells[cell]["visible"]=false
    ctrl.advance(.1)
    cells[cell]["visible"]=true
    ctrl.advance(1.0)
    check(cues==["impact_airframe"],"fog reveal does not replay")
    reset()
    var wreck:=model(scene,"wreck",3)
    scene.remove_child(wreck)
    receipt("wreck",true)
    check(ctrl.play_wreck({"actor":wreck,"id":"wreck","cell":cell,"faction":0,"viewer":0}),"actual public casualty accepted")
    var grant:Node=board.claim_native_wreck(owner,"wreck","loitering")
    check(grant==audio and board.claim_native_wreck(owner,"wreck","loitering")==null,"single casualty claim")
    ctrl.bind_confirmed_wreck_sfx(wreck,grant,owner)
    board._flush_sfx_receipts()
    ctrl.advance(.1)
    check(cues.count("explosion_light")==0,"before destruction flash")
    ctrl.advance(.8)
    check(cues.count("explosion_light")==1 and wreck.get_node("Effects/Flash").visible,"one public casualty flash")
    var dead:Dictionary={"terrain":[["plain"]],"units":[{"id":"wreck","role":"loitering","hp":0,"pos":cell,"faction":0}]}
    var carried:Array[Dictionary]=ctrl.take_wrecks(dead,dead)
    var next_scene:=make_scene()
    var next_ctrl:=controller(next_scene)
    check(carried.size()==1,"exact casualty lease carried")
    if carried.size()==1:
        check(next_ctrl.resume_wreck(carried[0]),"same casualty resumed")
    next_ctrl.advance(2.0)
    audio._process(1.0)
    check(cues.count("explosion_light")==1 and cues.count("impact_airframe")==1 and cues.count("fire_loop")==0,"no repeated casualty or fictional fire")
    board.release_sfx_3d_owner(owner)
    reset()
    scene.queue_free()
    next_scene.queue_free()
    owner.queue_free()
    view.queue_free()
    board.queue_free()
    await process_frame
    await process_frame
    await create_timer(.35,true,false,true).timeout
    check(Mixer.managed_voice_count()==0,"actual tactical owner released")

func _run()->void:
    if DisplayServer.get_name()=="headless":
        push_error("A03 native SFX requires display")
        quit(1)
        return
    Mixer.ensure()
    check(Mixer.set_level("effects",100),"isolated test profile")
    check(Clock.markers("loitering","attack").is_empty() and Clock.markers("loitering","destroy")[0]["at"]>Art.CONSUME_AT,"native marker matches approved consumption; no launch")
    await studio_test()
    await tactical_test()
    print("A03 native SFX: checks=%d failures=%d"%[checks,failures])
    quit(1 if failures else 0)
