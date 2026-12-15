extends SceneTree
# Isolated actual Godot contract: no art stubs, no alternate audio code.
const Player=preload("res://scripts/audio/SfxPlayerV1.gd")
const Mixer=preload("res://scripts/audio/SfxMixerV1.gd")
const Bank=preload("res://scripts/audio/SfxBankV1.gd")
const Lease=preload("res://scripts/audio/SfxNativeLeaseV1.gd")
var failures: int=0
var requested: Array[String]=[]
var started: Array[String]=[]

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool,label: String) -> void:
    if not ok:
        failures+=1
        push_error("SFX isolated: "+label)

func _on_requested(cue: String) -> void:
    requested.append(cue)

func _on_started(cue: String) -> void:
    started.append(cue)

func _mute_during_request(_cue: String) -> void:
    Mixer.set_level("effects",0)
    Mixer.set_level("effects",80)

func _run() -> void:
    if DisplayServer.get_name()=="headless":
        push_error("SFX isolated requires actual display and Dummy audio")
        quit(1)
        return
    _check_bus_append()
    var owner:=Control.new()
    root.add_child(owner)
    var audio:=Player.new()
    owner.add_child(audio)
    audio.set_process(false)
    audio.prewarm_enabled=false
    audio.cue_requested.connect(_on_requested)
    audio.cue_started.connect(_on_started)
    check(Mixer.set_level("effects",80) and Mixer.set_level("ambience",65),"isolated profile saves")
    check(Mixer.load_config()=={"effects":80,"ambience":65},"isolated profile reload")
    _check_config_schema()
    _check_failed_live_preferences(audio)
    check(audio._voices.size()==Player.MAX_VOICES,"bounded native voice pool")
    var fx: int=AudioServer.get_bus_index(Mixer.SFX)
    var env: int=AudioServer.get_bus_index(Mixer.AMBIENCE)
    var handle: Dictionary=audio.play_cue("engine_wheeled",-20.0,0.32)
    check(not handle.is_empty() and started==["engine_wheeled"],"actual bounded loop starts")
    if not handle.is_empty():
        var voice: AudioStreamPlayer=audio._voices[handle["index"]]
        audio._advance_voice_lifetimes(0.20)
        check(voice.playing,"finite loop before expiry")
        audio._advance_voice_lifetimes(0.13)
        check(not voice.playing and voice.stream==null,"finite loop after expiry releases stream")
    audio.stop_all()
    requested.clear()
    started.clear()
    for i in range(Player.MAX_VOICES):
        check(not audio.play_cue("explosion_heavy").is_empty(),"fill native priority pool")
    check(audio.play_cue("step_grass").is_empty(),"lower priority cannot steal destruction")
    check(Mixer.set_level("effects",0) and Mixer.set_level("effects",80),"fast mute/unmute via actual settings")
    check(not audio.play_cue("step_grass").is_empty(),"old voices reclaimed before priority selection")
    audio.stop_all()
    audio.enqueue("explosion_heavy",0.4)
    audio.enqueue("thunder",0.2)
    check(Mixer.set_level("effects",0) and Mixer.set_level("effects",80),"deferred group rapid transition")
    audio.enqueue("rifle",0.1)
    requested.clear()
    started.clear()
    audio._process(0.5)
    check(requested==["rifle","thunder"] and started==["rifle","thunder"],"only fresh effects and independent ambience dispatch")
    audio.stop_all()
    requested.clear()
    started.clear()
    audio.cue_requested.connect(_mute_during_request,CONNECT_ONE_SHOT)
    check(audio.play_cue("rifle").is_empty() and requested==["rifle"] and started.is_empty(),"reentrant mute/unmute cannot resurrect current request")
    audio.set_weather("clear",true,"coastal")
    check(audio._weather.playing and audio._environment_cue=="waves","native public coastal bed")
    var old_generation: int=audio._environment_generation
    check(Mixer.set_level("ambience",0) and Mixer.set_level("ambience",65),"rapid ambient mute/unmute")
    audio._process(0.01)
    check(not audio._weather.playing and audio._weather.stream==null,"old ambient bed discarded after transition")
    audio.set_weather("rain",true,"coastal")
    check(audio._weather.playing and audio._environment_cue=="rain" and audio._environment_generation!=old_generation,"fresh current ambience, not stale wave")
    var lease:=Lease.new()
    check(lease.bind(audio,owner),"native owner lease")
    lease.loop("fire_loop",-30.0,1.0)
    audio.enqueue("airframe_crash",0.5)
    audio.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
    check(not lease.live() and audio._pending.is_empty() and not audio._weather.playing,"pause invalidates lease and ambience")
    check(audio.play_cue("rifle").is_empty(),"suspended mixer rejects playback")
    audio.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
    audio.set_weather("clear",true,"urban")
    check(audio._weather.playing and audio._environment_cue=="urban_air","resume only current public ambience")
    check(not audio.play_cue("rifle").is_empty(),"fresh effect after resume")
    audio.stop_all()
    check(AudioServer.get_bus_count()>=3 and not AudioServer.is_bus_mute(fx) and not AudioServer.is_bus_mute(env),"independent buses survive")
    # Separate native M02 counter-launch ownership must not alter the
    # historical primary/target routes or unclaimed counter fallback.
    _check_counter_receipts(audio)
    _check_native_mute_generation(audio,owner)
    _check_started_mute_retirement(audio)
    var folder: String=ProjectSettings.globalize_path("res://qa_sfx_wavs")
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"WAV proof output")
    var count: int=0
    for key in Bank.SPECS:
        var cue: String=str(key)
        var stream: AudioStreamWAV=Bank.clip(cue)
        check(stream!=null and Bank.source_of(cue)=="baked","actual precompiled source "+cue)
        if stream!=null:
            check(stream.save_to_wav("res://qa_sfx_wavs/"+cue+".wav")==OK,"export native PCM "+cue)
            count+=1
    # Exercise explicit scope teardown and give the native mixer and scene
    # tree a chance to retire playback references before process shutdown.
    lease.cancel()
    lease=null
    audio.stop_all()
    audio.cue_requested.disconnect(_on_requested)
    audio.cue_started.disconnect(_on_started)
    check(not audio.cue_requested.is_connected(_mute_during_request),"one-shot callback disconnected")
    for voice in audio._voices:
        check(not voice.playing and voice.stream==null,"voice stopped and stream released at teardown")
    check(not audio._weather.playing and audio._weather.stream==null,"ambience released at teardown")
    # AudioServer does asynchronous fade-out/deletion even after stop().
    # A process-frame-only wait is not a real audio mix interval on CI.
    await create_timer(0.35,true,false,true).timeout
    owner.queue_free()
    await process_frame
    await process_frame
    check(not is_instance_valid(owner) and not is_instance_valid(audio),"all owner nodes freed")
    await _check_active_owner_removal()
    await _check_queued_owner_retirement()
    await _check_owner_signal_retirement()
    await _check_child_playback_ownership()
    await _check_storm_dispatch_retirement()
    await _check_stream_retirement()
    await _check_foreign_voice_transfer()
    await _check_disable_retirement()
    await _check_unavailable_scope_admission()
    print("SFX isolated core: %d cues; failures=%d" % [count,failures])
    quit(1 if failures else 0)

func _check_bus_append() -> void:
    var initial: int=AudioServer.get_bus_count()
    var master_db: float=AudioServer.get_bus_volume_db(0)
    var master_mute: bool=AudioServer.is_bus_mute(0)
    check(AudioServer.get_bus_index(Mixer.SFX)<0 and AudioServer.get_bus_index(Mixer.AMBIENCE)<0,"fresh isolated mixer")
    AudioServer.set_bus_count(initial+1)
    AudioServer.set_bus_name(initial,"QA_existing_bus")
    AudioServer.set_bus_send(initial,"Master")
    AudioServer.set_bus_volume_db(initial,-17.0)
    AudioServer.set_bus_mute(initial,true)
    Mixer.ensure()
    var fx: int=AudioServer.get_bus_index(Mixer.SFX)
    var env: int=AudioServer.get_bus_index(Mixer.AMBIENCE)
    check(fx==initial+1 and env==initial+2 and AudioServer.get_bus_count()==initial+3,"ordered appended SFX and ambience buses")
    check(AudioServer.get_bus_send(fx)=="Master" and AudioServer.get_bus_send(env)=="Master","both buses route to Master")
    check(AudioServer.get_bus_index("QA_existing_bus")==initial and AudioServer.get_bus_send(initial)=="Master" and is_equal_approx(AudioServer.get_bus_volume_db(initial),-17.0) and AudioServer.is_bus_mute(initial),"existing bus routing, level and mute preserved")
    check(AudioServer.get_bus_index("Master")==0 and is_equal_approx(AudioServer.get_bus_volume_db(0),master_db) and AudioServer.is_bus_mute(0)==master_mute,"Master unchanged")
    Mixer.ensure()
    check(AudioServer.get_bus_count()==initial+3 and AudioServer.get_bus_index(Mixer.SFX)==fx and AudioServer.get_bus_index(Mixer.AMBIENCE)==env,"idempotent bus creation")

func _check_counter_receipts(audio: Player) -> void:
    var reverse: Dictionary={"origin":Vector2i(1,1),"target":Vector2i(2,1),"attacker_role":"tank","defender_role":"missile_boat","damage":2,"counter_damage":3}
    audio.stop_all()
    requested.clear()
    started.clear()
    audio.play_receipt(reverse,false,0.16,false,false,false,false,true)
    check(requested==["tank_cannon"],"separate counter claim preserves primary report")
    audio._process(0.17)
    check(requested==["tank_cannon","explosion_heavy"],"counter claim preserves primary impact")
    audio._process(0.82)
    check(requested.size()==2,"no early reverse damage or duplicate counter launch")
    audio._process(0.02)
    check(requested==["tank_cannon","explosion_heavy","explosion_light"],"unclaimed reverse impact remains after nominal native flash")
    check(started==requested,"all counter fallback requests reach actual native mixer")
    audio.stop_all()
    requested.clear()
    started.clear()
    audio.play_receipt(reverse,true,0.40,true,false,false,true,true)
    audio._process(2.0)
    check(requested.is_empty(),"independent accepted native primary, primary hit, counter launch and reverse hit")
    audio.stop_all()
    requested.clear()
    audio.play_receipt(reverse)
    audio._process(1.0)
    check(requested==["tank_cannon","explosion_heavy","missile","explosion_light"],"unclaimed M02 counter keeps original complete exchange")
    audio.stop_all()
    requested.clear()
    var hidden: Dictionary=reverse.duplicate()
    hidden["origin"]=Vector2i(-1,-1)
    hidden["attacker_role"]=""
    audio.play_receipt(hidden,false,0.16,false,false,false,false,true)
    audio._process(2.0)
    check(requested==["impact_metal"],"hidden origin never adds counter report or reverse impact")
    audio.stop_all()
    requested.clear()
    var unsupported: Dictionary=reverse.duplicate()
    unsupported["defender_role"]="corvette"
    audio.play_receipt(unsupported,false,0.16,false,false,false,false,true)
    audio._process(1.0)
    check(requested==["tank_cannon","explosion_heavy","naval_cannon","explosion_heavy"],"counter flag does not suppress other roles")
    audio.stop_all()
    requested.clear()
    var dead: Dictionary=reverse.duplicate()
    dead["destroyed"]=true
    audio.play_receipt(dead,false,0.16,false,false,false,false,true)
    audio._process(1.0)
    check(requested.has("missile"),"invalid claim cannot suppress generic fallback")
    audio.stop_all()
    requested.clear()
    started.clear()
    # Presentation-only receipt: verify UCAV timing without a 3D controller.
    var ucav: Dictionary=reverse.duplicate()
    ucav["defender_role"]="ucav"
    audio.play_receipt(ucav,false,0.16,false,false,false,false,true)
    check(requested==["tank_cannon"],"UCAV counter claim preserves primary")
    audio._process(0.17)
    check(requested==["tank_cannon","explosion_heavy"],"UCAV primary impact retained")
    audio._process(0.54)
    check(requested.size()==2,"UCAV reverse impact waits for native counter")
    audio._process(0.02)
    check(requested==["tank_cannon","explosion_heavy","explosion_light"],"UCAV unclaimed reverse impact at its own delay")
    audio.stop_all()
    requested.clear()
    started.clear()
    audio.play_receipt(ucav)
    audio._process(1.0)
    check(requested==["tank_cannon","explosion_heavy","missile","explosion_light"],"unclaimed UCAV counter retains generic exchange")
    audio.stop_all()
    requested.clear()
    started.clear()

func _check_native_mute_generation(audio: Player, owner: Control) -> void:
    var lease:=Lease.new()
    audio.stop_all()
    requested.clear()
    started.clear()
    check(lease.bind(audio,owner),"native delayed lease armed")
    check(Mixer.set_level("effects",0) and Mixer.set_level("effects",80),"quick effects transition before native marker")
    lease.once_at(0.5,0.3,"missile",-13.0)
    check(not lease.live() and requested.is_empty(),"old native marker cannot resurrect")
    check(Mixer.set_level("effects",0),"start action while effects muted")
    check(not lease.bind(audio,owner),"muted native action never arms")
    check(Mixer.set_level("effects",80),"re-enable effects")
    lease.once_at(0.5,0.3,"missile",-13.0)
    check(requested.is_empty(),"muted-start native action stays silent")
    check(lease.bind(audio,owner),"fresh native lease armed")
    check(Mixer.set_level("ambience",0) and Mixer.set_level("ambience",65),"independent ambience transition")
    check(lease.live(),"ambient preference does not cancel unit action")
    lease.once_at(0.5,0.3,"missile",-13.0)
    check(requested==["missile"] and started==["missile"],"fresh native report survives ambience change")
    lease.cancel()
    audio.stop_all()
    requested.clear()
    started.clear()
    check(lease.bind(audio,owner),"active loop lease")
    lease.loop("boat_light",-20.0,1.0)
    check(Mixer.set_level("effects",0) and Mixer.set_level("effects",80),"quick effects transition during native loop")
    check(not lease.live() and lease._loop.is_empty(),"old native loop scope retired")
    for voice in audio._voices:
        check(not voice.playing,"owned invalidated loop stopped")
    audio.stop_all()
    requested.clear()
    started.clear()
    audio.cue_requested.connect(_mute_during_request,CONNECT_ONE_SHOT)
    audio.play_move("line","clear")
    check(requested==["step_grass"] and started.is_empty() and audio._pending.is_empty(),"reentrant mute cannot restamp second footstep")
    audio._process(1.0)
    check(requested.size()==1,"no stale delayed footstep")
    audio.stop_all()
    requested.clear()
    started.clear()
    audio.cue_requested.connect(_mute_during_request,CONNECT_ONE_SHOT)
    audio.play_receipt({"origin":Vector2i(1,1),"target":Vector2i(2,1),"attacker_role":"tank","defender_role":"missile_boat","damage":2,"counter_damage":3})
    check(requested==["tank_cannon"] and started.is_empty() and audio._pending.is_empty(),"reentrant mute cannot restamp old combat tails")
    audio._process(2.0)
    check(requested.size()==1,"no stale impact or reverse report")
    audio.stop_all()
    lease.cancel()
    requested.clear()
    started.clear()

# A real scene can disappear during an active burst, without explicitly
# invoking stop_all. Prove native playback objects retire, not just nodes.
func _check_active_owner_removal() -> void:
    for cycle in range(3):
        var owner:=Control.new()
        root.add_child(owner)
        var audio:=Player.new()
        owner.add_child(audio)
        audio.set_process(false)
        audio.prewarm_enabled=false
        var playbacks: Array[WeakRef]=[]
        for i in range(Player.MAX_VOICES):
            var handle: Dictionary=audio.play_cue("engine_wheeled",-20.0,-1.0)
            check(not handle.is_empty(),"active teardown fills voice "+str(i))
            if not handle.is_empty():
                var voice: AudioStreamPlayer=audio._voices[handle["index"]]
                check(voice.has_stream_playback(),"voice has native playback")
                if voice.has_stream_playback():
                    playbacks.append(weakref(voice.get_stream_playback()))
        audio.set_weather("rain",true,"coastal")
        check(audio._weather.has_stream_playback(),"active teardown has ambient playback")
        if audio._weather.has_stream_playback():
            playbacks.append(weakref(audio._weather.get_stream_playback()))
        check(playbacks.size()==Player.MAX_VOICES+1,"complete native playback inventory")
        # Let the active streams reach the real audio server, then remove
        # the owner without a test-side stop_all.
        await create_timer(0.08,true,false,true).timeout
        owner.queue_free()
        await process_frame
        await process_frame
        check(not is_instance_valid(owner) and not is_instance_valid(audio),"active owner removed "+str(cycle))
        await create_timer(0.35,true,false,true).timeout
        for playback in playbacks:
            check(playback.get_ref()==null,"native playback retired after owner removal "+str(cycle))

# A queued ancestor stays inside the tree until frame end. Cover retirement
# before a request, inside both synchronous signal callbacks, and when only
# an action owner (not the shared mixer) is being removed.
func _check_queued_owner_retirement() -> void:
    for phase in range(3):
        var scope:=Control.new()
        root.add_child(scope)
        var owner:=Control.new()
        scope.add_child(owner)
        var audio:=Player.new()
        owner.add_child(audio)
        audio.set_process(false)
        audio.prewarm_enabled=false
        audio.cue_requested.connect(_on_requested)
        audio.cue_started.connect(_on_started)
        requested.clear()
        started.clear()
        var lease:=Lease.new()
        check(lease.bind(audio,owner),"retirement fixture lease "+str(phase))
        lease.loop("engine_wheeled",-20.0,-1.0)
        audio.set_weather("rain",true,"coastal")
        audio.enqueue("explosion_heavy",0.4)
        check(not lease._loop.is_empty() and audio._weather.playing and audio._pending.size()==1,"retirement fixture active "+str(phase))
        requested.clear()
        started.clear()
        if phase==0:
            scope.queue_free()
            check(audio.is_inside_tree() and not audio.is_queued_for_deletion() and not owner.is_queued_for_deletion(),"ancestor queued before children leave tree")
            check(audio.play_cue("rifle").is_empty(),"queued ancestor rejects new playback")
            audio.enqueue("rifle",0.1)
            check(requested.is_empty() and started.is_empty() and audio._pending.size()==1,"queued ancestor rejects new receipt")
            audio._process(1.0)
        elif phase==1:
            audio.cue_requested.connect(func(_name: String) -> void: scope.queue_free(),CONNECT_ONE_SHOT)
            audio.play_move("line","clear")
            check(requested==["step_grass"] and started.is_empty(),"request callback retires owner before playback")
        else:
            audio.cue_started.connect(func(_name: String) -> void: scope.queue_free(),CONNECT_ONE_SHOT)
            check(audio.play_cue("rifle").is_empty() and requested==["rifle"] and started==["rifle"],"started callback retires owner and returned handle")
        check(not Player.tree_accepts_audio(audio) and not lease.live(),"queued ancestry invalidates native lease "+str(phase))
        check(not lease.bind(audio,owner),"cannot rearm retired owner "+str(phase))
        check(audio._pending.is_empty() and not audio._weather.playing and audio._weather.stream==null,"retirement clears deferred and ambient audio "+str(phase))
        for voice in audio._voices:
            check(not voice.playing and voice.stream==null,"retirement releases voice "+str(phase))
        audio.set_weather("rain",true,"coastal")
        check(not audio._weather.playing,"retired owner cannot restart ambience")
        await process_frame
        await process_frame
        check(not is_instance_valid(scope) and not is_instance_valid(audio),"retired hierarchy freed "+str(phase))
        await create_timer(0.35,true,false,true).timeout
    var board:=Control.new()
    root.add_child(board)
    var shared:=Player.new()
    board.add_child(shared)
    shared.set_process(false)
    shared.prewarm_enabled=false
    var branch:=Control.new()
    board.add_child(branch)
    var action_owner:=Control.new()
    branch.add_child(action_owner)
    var owned:=Lease.new()
    check(owned.bind(shared,action_owner),"independent action lease")
    owned.loop("boat_light",-20.0,-1.0)
    var independent: Dictionary=shared.play_cue("engine_tracked",-20.0,-1.0)
    check(not owned._loop.is_empty() and not independent.is_empty(),"independent shared voices started")
    branch.queue_free()
    check(not owned.live() and owned._loop.is_empty() and not owned.bind(shared,action_owner),"queued action ancestor retires only owned loop")
    if not independent.is_empty():
        check(shared._voices[independent["index"]].playing,"unrelated mixer voice remains active")
    check(Player.tree_accepts_audio(shared),"shared board remains live")
    await process_frame
    shared.stop_all()
    board.queue_free()
    await process_frame
    await create_timer(0.35,true,false,true).timeout
    requested.clear()
    started.clear()

# Real CanvasItem visibility and Node exit signals must stop an owned
# loop without any further controller call to live() or cancel().
func _check_owner_signal_retirement() -> void:
    var board:=Control.new()
    root.add_child(board)
    var shared:=Player.new()
    board.add_child(shared)
    shared.set_process(false)
    shared.prewarm_enabled=false
    var holder:=Control.new()
    board.add_child(holder)
    var first:=Control.new()
    holder.add_child(first)
    var second:=Control.new()
    board.add_child(second)
    var lease:=Lease.new()
    var other: Dictionary=shared.play_cue("engine_tracked",-20.0,-1.0)
    check(not other.is_empty(),"independent signal fixture voice")
    check(lease.bind(shared,first),"owner signal fixture bind")
    lease.loop("boat_light",-20.0,-1.0)
    var hidden_handle: Dictionary=lease._loop.duplicate()
    check(not hidden_handle.is_empty(),"owner signal fixture loop")
    holder.hide()
    check(lease._loop.is_empty() and lease._player==null and lease._owner==null,"ancestor visibility cancels without polling")
    if not hidden_handle.is_empty():
        check(not shared._voices[hidden_handle["index"]].playing,"hidden owner loop stopped immediately")
    holder.show()
    check(lease._loop.is_empty(),"showing old owner cannot resurrect loop")
    check(lease.bind(shared,first) and lease.bind(shared,second),"rebind replaces old signal connections")
    lease.loop("boat_light",-20.0,-1.0)
    var replacement: Dictionary=lease._loop.duplicate()
    check(not replacement.is_empty(),"replacement loop started")
    holder.hide()
    holder.queue_free()
    await process_frame
    await process_frame
    check(lease._loop==replacement and lease._owner.get_ref()==second,"old hidden/deleted owner cannot cancel replacement")
    second.queue_free()
    await process_frame
    await process_frame
    check(lease._loop.is_empty() and lease._owner==null and lease._player==null,"owner tree exit cancels without polling")
    if not replacement.is_empty():
        check(not shared._voices[replacement["index"]].playing,"exiting owner loop stopped")
    if not other.is_empty():
        check(shared._voices[other["index"]].playing,"unrelated shared voice survives owner hide and exit")
    var surviving:=Control.new()
    board.add_child(surviving)
    check(lease.bind(shared,surviving),"mixer exit fixture bind")
    lease.loop("boat_light",-20.0,-1.0)
    check(not lease._loop.is_empty(),"mixer exit fixture loop")
    shared.queue_free()
    await process_frame
    await process_frame
    check(lease._loop.is_empty() and lease._owner==null and lease._player==null and is_instance_valid(surviving),"mixer exit cancels lease with surviving owner")
    surviving.hide()
    board.queue_free()
    await process_frame
    await create_timer(0.35,true,false,true).timeout

func _check_config_schema() -> void:
    const path: String="user://sfx_schema_fixture.cfg"
    var cfg:=ConfigFile.new()
    cfg.set_value("audio","effects",35)
    cfg.set_value("audio","ambience",0)
    for malformed in [true,1.0,"1",[1],{"version":1}]:
        cfg.set_value("audio","version",malformed)
        check(cfg.save(path)==OK,"write malformed version fixture")
        check(Mixer.load_config(path)==Mixer.DEFAULTS,"malformed version restores safe defaults: "+var_to_str(malformed))
    cfg.set_value("audio","version",1)
    cfg.set_value("audio","effects","35")
    check(cfg.save(path)==OK,"write malformed level fixture")
    check(Mixer.load_config(path)=={"effects":80,"ambience":0},"invalid effect level does not discard valid ambience")
    cfg.set_value("audio","effects",35)
    check(cfg.save(path)==OK,"write valid version fixture")
    check(Mixer.load_config(path)=={"effects":35,"ambience":0},"valid schema restores exact levels")
    check(DirAccess.remove_absolute(ProjectSettings.globalize_path(path))==OK,"remove config fixture")

# A failed persistence operation must preserve the running mix, the exact
# saved bytes, active leases and both groups' generation counters.
func _check_failed_live_preferences(audio: Player) -> void:
    var before: Dictionary=Mixer.load_config()
    var saved: PackedByteArray=FileAccess.get_file_as_bytes(Mixer.PATH)
    var blocked: String=ProjectSettings.globalize_path(Mixer.PATH+".tmp")
    check(not saved.is_empty(),"transaction fixture has saved bytes")
    audio.stop_all()
    var handle: Dictionary=audio.play_cue("engine_wheeled",-20.0,-1.0)
    audio.set_weather("rain",true,"coastal")
    audio.enqueue("rifle",0.5)
    check(not handle.is_empty() and audio._weather.playing and audio._pending.size()==1,"transaction fixture active")
    var fx: int=AudioServer.get_bus_index(Mixer.SFX)
    var env: int=AudioServer.get_bus_index(Mixer.AMBIENCE)
    var fx_db: float=AudioServer.get_bus_volume_db(fx)
    var env_db: float=AudioServer.get_bus_volume_db(env)
    var fx_generation: int=Mixer.mute_generation(Mixer.SFX)
    var env_generation: int=Mixer.mute_generation(Mixer.AMBIENCE)
    check(DirAccess.make_dir_absolute(blocked)==OK,"obstruct live preference temp path")
    check(not Mixer.set_level("effects",0),"failed effects mute rejected")
    check(not Mixer.set_level("ambience",0),"failed ambient mute rejected")
    check(not Mixer.set_level("effects",100),"failed nonzero volume rejected")
    check(Mixer.level("effects")==before["effects"] and Mixer.level("ambience")==before["ambience"],"failed transaction preserves live values")
    check(Mixer.load_config()==before and FileAccess.get_file_as_bytes(Mixer.PATH)==saved,"failed transaction preserves exact disk bytes")
    check(not AudioServer.is_bus_mute(fx) and not AudioServer.is_bus_mute(env) and is_equal_approx(AudioServer.get_bus_volume_db(fx),fx_db) and is_equal_approx(AudioServer.get_bus_volume_db(env),env_db),"failed transaction leaves both buses unchanged")
    check(Mixer.mute_generation(Mixer.SFX)==fx_generation and Mixer.mute_generation(Mixer.AMBIENCE)==env_generation,"failed transaction does not advance mute generations")
    audio._process(0.01)
    if not handle.is_empty():
        check(audio._voices[handle["index"]].playing,"failed mute preserves active native motor")
    check(audio._weather.playing and audio._pending.size()==1,"failed mute preserves ambience and deferred receipt")
    check(DirAccess.remove_absolute(blocked)==OK,"unblock preference path")
    check(Mixer.set_level("effects",0) and Mixer.load_config()["effects"]==0,"successful retry persists before applying")
    check(Mixer.bus_muted(Mixer.SFX) and Mixer.mute_generation(Mixer.SFX)>fx_generation,"successful mute invalidates only affected generation")
    audio._process(0.01)
    if not handle.is_empty():
        check(not audio._voices[handle["index"]].playing,"successful mute retires prior motor")
    check(audio._weather.playing and audio._pending.is_empty() and Mixer.mute_generation(Mixer.AMBIENCE)==env_generation,"successful mute preserves independent ambience only")
    check(Mixer.set_level("effects",int(before["effects"])) and Mixer.load_config()==before,"restore verified initial profile")
    audio.stop_all()
    requested.clear()
    started.clear()
    print("SFX preference transaction: failed effects/ambience/gain, retry and retirement checked")

# The first actual start notification can synchronously alter settings.
# Invalidate old handles immediately, even before a process tick, and
# preserve a fresh nested playback that reuses the same voice slot.
var _fresh_nested_handle: Dictionary={}
func _replace_started_after_mute(cue: String,audio: Player) -> void:
    if cue!="engine_wheeled":
        return
    check(Mixer.set_level("effects",0) and Mixer.set_level("effects",80),"started callback changes mute generation")
    _fresh_nested_handle=audio.play_cue("engine_tracked",-20.0,-1.0)

func _check_started_mute_retirement(audio: Player) -> void:
    audio.stop_all()
    requested.clear()
    started.clear()
    audio.cue_started.connect(_mute_during_request,CONNECT_ONE_SHOT)
    var invalidated: Dictionary=audio.play_cue("engine_wheeled",-20.0,-1.0)
    check(invalidated.is_empty(),"started callback cannot return invalidated handle")
    check(requested==["engine_wheeled"] and started==["engine_wheeled"],"actual start observed before reentrant retirement")
    for voice in audio._voices:
        check(not voice.playing,"started invalidation stops before any process tick")
    check(Mixer.managed_voice_count()==0,"started invalidation releases reservation immediately")
    audio.stop_all()
    requested.clear()
    started.clear()
    _fresh_nested_handle={}
    audio.cue_started.connect(_replace_started_after_mute.bind(audio),CONNECT_ONE_SHOT)
    invalidated=audio.play_cue("engine_wheeled",-20.0,-1.0)
    check(invalidated.is_empty() and not _fresh_nested_handle.is_empty(),"old handle rejected, nested fresh handle returned")
    check(requested==["engine_wheeled","engine_tracked"] and started==requested,"only original and fresh start observed")
    if not _fresh_nested_handle.is_empty():
        var voice: AudioStreamPlayer=audio._voices[_fresh_nested_handle["index"]]
        check(voice.playing and voice.get_meta("cue")=="engine_tracked" and voice.get_meta("generation")==_fresh_nested_handle["generation"],"fresh replacement is not stopped by old handle")
    check(Mixer.managed_voice_count()==1,"only replacement retains gain reservation")
    audio.stop_all()
    _fresh_nested_handle={}
    requested.clear()
    started.clear()
    print("SFX started reentrancy: invalidated handles retired immediately; fresh replacement preserved")

# Deliberately retire private playback nodes while their owner remains live.
# This models synchronous teardown between an accepted request and play().
func _detach_voice_on_request(_cue: String,audio: Player,voice: AudioStreamPlayer) -> void:
    audio.remove_child(voice)

func _queue_voice_on_started(_cue: String,voice: AudioStreamPlayer) -> void:
    voice.queue_free()

func _check_child_playback_ownership() -> void:
    var audio:=Player.new()
    root.add_child(audio)
    audio.set_process(false)
    audio.prewarm_enabled=false
    var first: AudioStreamPlayer=audio._voices[0]
    var second: AudioStreamPlayer=audio._voices[1]
    audio.cue_requested.connect(_detach_voice_on_request.bind(audio,first),CONNECT_ONE_SHOT)
    var fresh: Dictionary=audio.play_cue("engine_wheeled",-20.0,-1.0)
    check(not first.is_inside_tree() and not first.playing,"retired child never starts")
    check(not fresh.is_empty() and fresh.get("index")==1 and second.playing,"detached first slot skipped, stable second index")
    audio.stop_all()
    audio.add_child(first)
    audio.cue_started.connect(_queue_voice_on_started.bind(first),CONNECT_ONE_SHOT)
    var retired: Dictionary=audio.play_cue("engine_wheeled",-20.0,-1.0)
    check(retired.is_empty() and first.is_queued_for_deletion() and not first.playing,"started callback retires child before returning handle")
    check(Mixer.managed_voice_count()==0,"queued child has no retained reservation")
    fresh=audio.play_cue("engine_tracked",-20.0,-1.0)
    check(not fresh.is_empty() and fresh.get("index")==1 and second.playing,"queued child excluded immediately")
    await process_frame
    await process_frame
    check(not is_instance_valid(first),"queued playback child freed")
    audio.stop_all()
    fresh=audio.play_cue("engine_tracked",-20.0,-1.0)
    check(not fresh.is_empty() and fresh.get("index")==1 and second.playing,"freed child excluded without changing handle indices")
    var weather: AudioStreamPlayer=audio._weather
    audio.set_weather("rain",true,"coastal")
    check(weather.playing,"live ambient fixture")
    var thunder: Dictionary=audio.play_cue("thunder",-24.0)
    check(not thunder.is_empty(),"old storm thunder fixture")
    audio.remove_child(weather)
    audio.set_weather("clear",true,"urban")
    if not thunder.is_empty():
        check(not audio._voices[thunder["index"]].playing,"climate transition retires old thunder without weather child")
    audio._process(0.1)
    check(not weather.playing and weather.stream==null and audio._environment_cue.is_empty(),"detached ambient player stays silent")
    check(second.playing,"ambient retirement preserves independent effect")
    audio.add_child(weather)
    audio.set_weather("clear",true,"urban")
    check(weather.playing and audio._environment_cue=="urban_air","reattached ambience starts only current climate")
    weather.queue_free()
    audio.set_weather("rain",true,"coastal")
    check(not weather.playing and audio._environment_cue.is_empty(),"queued ambient child stays silent")
    await process_frame
    await process_frame
    check(not is_instance_valid(weather),"queued ambient child freed")
    audio.set_weather("clear",true,"urban")
    audio._process(0.1)
    check(audio._environment_cue.is_empty() and second.playing,"freed ambient child cannot restart or interrupt combat")
    audio.stop_all()
    # Queue all surviving effect children, while keeping the owner live.
    for voice in audio._voices:
        if is_instance_valid(voice):
            voice.queue_free()
    check(audio.play_cue("rifle").is_empty(),"no available child means no playback")
    audio.queue_free()
    await process_frame
    await process_frame
    await create_timer(0.35,true,false,true).timeout
    check(Mixer.managed_voice_count()==0,"child retirement leaves no reservations")
    print("SFX private child playback ownership: detached, queued, freed, reattached")

# Weather changes during a synchronous start must not leak an old thunder
# report into clear weather or disturb a separate active combat voice.
func _clear_weather_on_request(_cue: String,audio: Player) -> void:
    audio.set_weather("clear",true,"urban")

func _check_storm_dispatch_retirement() -> void:
    var audio:=Player.new()
    root.add_child(audio)
    audio.set_process(false)
    audio.prewarm_enabled=false
    audio.set_weather("rain",true,"coastal")
    var motor: Dictionary=audio.play_cue("engine_tracked",-20.0,-1.0)
    check(not motor.is_empty(),"independent combat voice before storm")
    audio.cue_requested.connect(_clear_weather_on_request.bind(audio),CONNECT_ONE_SHOT)
    check(audio.play_cue("thunder",-24.0).is_empty(),"weather change during request prevents stale playback")
    check(audio._weather_mode=="clear" and audio._thunder_clock==12.0,"request transition retains new climate cadence")
    if not motor.is_empty():
        check(audio._voices[motor["index"]].playing,"weather transition preserves combat voice")
    audio.set_weather("rain",true,"coastal")
    audio._thunder_clock=0.001
    audio.cue_started.connect(_clear_weather_on_request.bind(audio),CONNECT_ONE_SHOT)
    audio._process(0.01)
    check(audio._weather_mode=="clear" and audio._thunder_clock==12.0,"started thunder callback cannot overwrite clear-weather reset")
    for voice in audio._voices:
        check(not voice.playing or voice.get_meta("cue","")!="thunder","retired storm has no audible thunder")
    audio.stop_all()
    audio.queue_free()
    await process_frame
    await process_frame
    await create_timer(0.35,true,false,true).timeout
    check(Mixer.managed_voice_count()==0,"storm test releases all voices")
    print("SFX storm dispatch retirement: request, started callback, independent combat")

# Stream ownership is distinct from the shared bank cache and from the
# native mixer playback object's asynchronous fade-out.
func _check_stream_retirement() -> void:
    var audio:=Player.new()
    root.add_child(audio)
    audio.set_process(false)
    audio.prewarm_enabled=false
    var first:Dictionary=audio.play_cue("boat_light",-20.0,-1.0)
    check(not first.is_empty(),"stream fixture starts motor")
    if first.is_empty():
        audio.free()
        return
    var voice:AudioStreamPlayer=audio._voices[first["index"]]
    check(voice.stream!=null and voice.has_stream_playback(),"motor has actual stream/playback")
    var playbacks:Array[WeakRef]=[]
    if voice.has_stream_playback():
        playbacks.append(weakref(voice.get_stream_playback()))
    audio.stop_cue(first)
    check(not voice.playing and voice.stream==null and Mixer.managed_voice_count()==0,"explicit stop releases stream and reservation")
    var replacement:Dictionary=audio.play_cue("engine_tracked",-20.0,-1.0)
    check(not replacement.is_empty() and replacement.get("index")==first.get("index"),"same slot reused")
    audio.stop_cue(first)
    check(voice.playing and voice.stream!=null and Mixer.managed_voice_count()==1,"stale handle cannot clear replacement stream")
    audio._retire_finished_voice(voice)
    check(voice.playing and voice.stream!=null,"stale finish callback cannot clear active replacement")
    var exit_probe:Dictionary={}
    voice.tree_exiting.connect(func():
        exit_probe["inside"]=voice.is_inside_tree()
        exit_probe["accepts"]=Player.tree_accepts_audio(voice)
        exit_probe["handle"]=audio.play_cue("engine_wheeled",-20.0,-1.0)
    ,CONNECT_ONE_SHOT)
    audio.remove_child(voice)
    var during_exit:Dictionary=exit_probe.get("handle",{})
    check(exit_probe.get("inside",false) and not exit_probe.get("accepts",true),"tree_exiting rejects retiring voice even while inside tree")
    check(not during_exit.is_empty() and during_exit.get("index")!=first.get("index"),"reentrant request uses another live slot, never the exiting voice")
    audio.stop_cue(during_exit)
    check(not voice.playing and voice.stream==null and Mixer.managed_voice_count()==0,"child exit releases stream before owner exit")
    audio.add_child(voice)
    check(Player.tree_accepts_audio(voice),"actual reentry clears retirement marker")
    var shot:Dictionary=audio.play_cue("ui_select",-20.0)
    check(not shot.is_empty(),"reattached slot starts a finite one-shot")
    if voice.has_stream_playback():
        playbacks.append(weakref(voice.get_stream_playback()))
    # No manual audio tick: the actual native finished signal must clear it.
    await create_timer(.8,true,false,true).timeout
    check(not voice.playing and voice.stream==null and Mixer.managed_voice_count()==0,"native finish retires one-shot stream")
    for playback in playbacks:
        check(playback.get_ref()==null,"native retired playback released")
    check(Bank.is_cached("boat_light") and Bank.is_cached("ui_select"),"retirement preserves bounded shared PCM cache")
    audio.queue_free()
    await process_frame
    await process_frame
    await create_timer(.35,true,false,true).timeout
    check(not is_instance_valid(audio) and Mixer.managed_voice_count()==0,"stream owner freed without reservations")
    print("SFX stream retirement: explicit stop, reuse, child exit, natural completion")

# A retired private slot is not a license to stop a new owner's audio.
func _check_foreign_voice_transfer() -> void:
    var audio:=Player.new()
    root.add_child(audio)
    audio.set_process(false)
    audio.prewarm_enabled=false
    var foreign:=Node.new()
    root.add_child(foreign)
    var handle: Dictionary=audio.play_cue("boat_light",-20.0,-1.0)
    check(not handle.is_empty(),"transfer starts managed loop")
    if handle.is_empty():
        audio.free()
        foreign.free()
        return
    var voice: AudioStreamPlayer=audio._voices[handle["index"]]
    var weather: AudioStreamPlayer=audio._weather
    audio.set_weather("rain",true)
    check(weather.playing,"transfer starts managed weather")
    audio.remove_child(voice)
    audio.remove_child(weather)
    check(voice.stream==null and weather.stream==null and Mixer.managed_voice_count()==0,"original exit releases both streams and reservations")
    foreign.add_child(voice)
    foreign.add_child(weather)
    var clip: AudioStreamWAV=Bank.clip("boat_light")
    for transferred in [voice,weather]:
        transferred.bus="Master"
        transferred.stream=clip
        transferred.play()
    check(voice.playing and weather.playing,"foreign owner begins independent playback")
    audio.stop_cue(handle)
    audio._advance_voice_lifetimes(0.1)
    audio.set_weather("snow",true)
    check(voice.playing and weather.playing and voice.stream==clip and weather.stream==clip,"stale handle, lifetime and climate cannot retire foreign playback")
    audio.stop_all()
    check(voice.playing and weather.playing,"original stop_all preserves both transferred players")
    voice.stop()
    audio._retire_finished_voice(voice)
    check(voice.stream==clip,"stale completion cannot release foreign stream")
    voice.play()
    audio.free()
    check(voice.playing and weather.playing and Mixer.managed_voice_count()==0,"original owner deletion preserves foreign playback and reservations")
    for transferred in [voice,weather]:
        transferred.stop()
        transferred.stream=null
    foreign.queue_free()
    await process_frame
    await process_frame
    await create_timer(.35,true,false,true).timeout
    check(not is_instance_valid(foreign) and Mixer.managed_voice_count()==0,"foreign fixture clean exit")
    print("SFX transferred voice isolation: stale handles, weather, completion and owner deletion")

# A disabled owner must never leave indefinite voices or queued receipts
# behind, even when the flag is restored before the next process frame.
func _toggle_enabled_on_cue(_cue: String,audio: Player) -> void:
    audio.enabled=false
    audio.enabled=true

func _check_disable_retirement() -> void:
    var failures_before: int=failures
    var owner:=Control.new()
    root.add_child(owner)
    var audio:=Player.new()
    var independent:=Player.new()
    for player in [audio,independent]:
        player.prewarm_enabled=false
        owner.add_child(player)
        player.set_process(false)
    var other: Dictionary=independent.play_cue("engine_wheeled",-20.0,-1.0)
    var motor: Dictionary=audio.play_cue("boat_light",-20.0,-1.0)
    audio.set_weather("rain",true,"coastal")
    audio.enqueue("rifle",0.25)
    var lease:=Lease.new()
    var bound: bool=lease.bind(audio,owner)
    check(not other.is_empty() and not motor.is_empty() and audio._weather.playing and audio._pending.size()==1 and bound,"disable fixture active effects, rain, receipt and lease")
    var previous_epoch: int=audio.scope_epoch()
    audio.enabled=false
    check(audio.scope_epoch()>previous_epoch and not lease.live(),"disable immediately invalidates local lease")
    check(audio._pending.is_empty() and not audio._weather.playing and audio._weather.stream==null and audio._voices.all(func(voice:AudioStreamPlayer):return not voice.playing and voice.stream==null),"disable immediately stops effects, ambient playback and pending receipts")
    check(not other.is_empty() and independent._voices[other["index"]].playing and Mixer.managed_voice_count()==1,"disable preserves independent owner and its reservation")
    var disabled_epoch: int=audio.scope_epoch()
    audio.enabled=false
    check(audio.scope_epoch()==disabled_epoch,"repeated disable is idempotent")
    audio.enqueue("explosion_heavy",0.1)
    check(audio._pending.is_empty() and audio.play_cue("rifle").is_empty(),"disabled owner rejects new receipts")
    audio.enabled=true
    audio._process(0.5)
    check(audio._pending.is_empty() and audio._voices.all(func(voice:AudioStreamPlayer):return not voice.playing) and not audio._weather.playing,"reenable never replays retired audio")
    audio.cue_requested.connect(_toggle_enabled_on_cue.bind(audio),CONNECT_ONE_SHOT)
    check(audio.play_cue("rifle").is_empty() and audio.enabled,"request callback disable/enable rejects stale request")
    audio.cue_started.connect(_toggle_enabled_on_cue.bind(audio),CONNECT_ONE_SHOT)
    check(audio.play_cue("boat_light",-20.0,-1.0).is_empty() and audio.enabled and audio._voices.all(func(voice:AudioStreamPlayer):return not voice.playing and voice.stream==null),"started callback disable/enable retires exact handle")
    check(not audio.play_cue("rifle").is_empty(),"new action after reenable accepts playback")
    audio.set_weather("clear",true,"urban")
    check(audio._weather.playing and audio._environment_cue=="urban_air","fresh weather after reenable uses current climate")
    lease.cancel()
    lease=null
    audio.stop_all()
    independent.stop_all()
    owner.queue_free()
    await process_frame
    await process_frame
    await create_timer(.35,true,false,true).timeout
    check(not is_instance_valid(owner) and Mixer.managed_voice_count()==0,"disable fixture releases all reservations")
    if failures==failures_before:
        print("SFX local disable retirement: 12 checks, no stale audio")

# Reject delayed markers at admission, not just when their sound is due.
func _check_unavailable_scope_admission() -> void:
    var failures_before: int=failures
    var owner:=Control.new()
    root.add_child(owner)
    var audio:=Player.new()
    audio.prewarm_enabled=false
    owner.add_child(audio)
    audio.set_process(false)
    var unrelated:=Node.new()
    owner.add_child(unrelated)
    var lease:=Lease.new()
    check(not lease.bind(unrelated,owner),"non-audio node cannot acquire sound scope")
    for mode in ["disabled","suspended","inactive"]:
        match mode:
            "disabled": audio.enabled=false
            "suspended": audio.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
            "inactive": audio.set_weather("clear",false,"")
        check(not audio.accepts_scope() and not lease.bind(audio,owner) and lease._owner==null and lease._player==null,"unavailable scope rejects admission "+mode)
        match mode:
            "disabled": audio.enabled=true
            "suspended": audio.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
            "inactive": audio.set_weather("clear",true,"")
        lease.once_at(1.0,0.2,"impact_water",-13.0)
        lease.loop("boat_light",-20.0,-1.0)
        check(audio.accepts_scope() and not lease.live() and audio._voices.all(func(voice:AudioStreamPlayer):return not voice.playing and voice.stream==null),"reactivation cannot arm rejected marker "+mode)
        check(lease.bind(audio,owner),"fresh scope after reactivation "+mode)
        lease.loop("boat_light",-20.0,-1.0)
        check(not lease._loop.is_empty() and Mixer.managed_voice_count()==1,"fresh loop only "+mode)
        lease.cancel()
        check(Mixer.managed_voice_count()==0,"fresh lease retirement "+mode)
    lease=null
    owner.queue_free()
    await process_frame
    await process_frame
    await create_timer(.35,true,false,true).timeout
    check(not is_instance_valid(owner) and Mixer.managed_voice_count()==0,"unavailable scope fixture cleaned")
    if failures==failures_before:
        print("SFX unavailable scope admission: 17 checks, no stale marker")
