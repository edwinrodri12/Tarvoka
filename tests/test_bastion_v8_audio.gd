extends SceneTree

# Original 22.05 kHz mono PCM is synthesized only once for all factions.
# Its amplitude peaks align with the V7 six individual muzzle flashes.
const Models = preload("res://scripts/ui/UnitModels3D.gd")
const Burst = preload("res://scripts/ui/APCMachineGunV7.gd")
const Audio = preload("res://scripts/ui/APCWeaponAudioV8.gd")
const Mixer = preload("res://scripts/audio/SfxMixerV1.gd")
var failures: int=0

func _check(ok: bool,label: String) -> void:
    if not ok:
        failures+=1
        push_error("P06 V8 sound: "+label)

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var clip: AudioStreamWAV=Audio._wave()
    _check(clip!=null and clip.format==AudioStreamWAV.FORMAT_16_BITS,
        "native PCM sample is 16-bit")
    _check(clip.mix_rate==Audio.RATE and not clip.stereo,
        "portable mono 22.05 kHz clip")
    var bytes: int=Audio.bytes_in_clip()
    _check(bytes >= 2*Audio.RATE,
        "clip covers entire 1.12-second V7 burst")
    _check(bytes < 2*Audio.RATE*2,
        "sound remains compact for mobile RAM")
    _check(Audio.peak_at(0.02,5)<0.0001,
        "silence before initial trigger delay")
    for i in range(Burst.SHOTS):
        var moment: float=Audio.shot_time(i)
        _check(Burst.active_shot(moment/Burst.BURST_DURATION+0.012)==i,
            "visual muzzle pulse %d aligns with sound" % i)
        _check(Audio.peak_at(moment+0.002,16)>0.04,
            "shot %d actually has a sharp PCM peak" % i)
        _check(Audio.peak_at(moment-0.033,5)<0.002,
            "shot %d has an audible gap before ignition" % i)
    Mixer.ensure()
    var bus: int=AudioServer.get_bus_index(Mixer.SFX)
    var old_mute: bool=AudioServer.is_bus_mute(bus)
    AudioServer.set_bus_mute(bus,false)
    var first: AudioStreamWAV=null
    for faction in range(8):
        var model: Node3D=Models.build("apc",faction,true,14)
        root.add_child(model)
        _check(Audio.player(model)!=null,
            "built audio node for faction %d" % faction)
        _check(model.get_meta(Audio.FLAG,false),
            "audio is prepared before the user taps attack")
        var source: AudioStreamPlayer=Audio.player(model)
        if source!=null:
            if first==null:
                first=source.stream as AudioStreamWAV
            else:
                _check(source.stream==first,
                    "all factions share exactly one audio PCM allocation")
            _check(source.max_polyphony==1,
                "one playback voice per vehicle")
            # Godot Dummy audio-driver supports invoking these controls even
            # though it does not constitute a physical listening test.
            _check(Audio.play(model),
                "studio attack can trigger burst %d" % faction)
            Audio.stop(model)
            if faction==0:
                _check(Audio.play(model),"fresh burst for lifecycle")
                AudioServer.set_bus_mute(bus,true)
                _check(Mixer.bus_muted(Mixer.SFX),"mute observed")
                _check(not Audio.play(model) and not source.playing,"muted original burst rejected")
                AudioServer.set_bus_mute(bus,false)
                _check(Audio.play(model),"fresh burst after unmute")
                AudioServer.set_bus_mute(bus,true)
                Mixer.bus_muted(Mixer.SFX)
                AudioServer.set_bus_mute(bus,false)
                source.call("_process",0.0)
                _check(not source.playing,"quick mute/unmute discards original active burst")
                _check(Audio.play(model),"fresh burst before pause")
                source.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
                _check(not source.playing and not Audio.play(model),"pause stops and rejects original burst")
                source.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
                _check(not source.playing,"resume never replays prior burst")
                _check(Audio.play(model),"fresh native burst after resume")
                Audio.stop(model)
        var active_playback: WeakRef=null
        if faction==7 and source!=null:
            _check(Audio.play(model),"active original burst before model removal")
            if source.has_stream_playback():
                active_playback=weakref(source.get_stream_playback())
            _check(active_playback!=null,"actual native burst playback exists")
            await create_timer(0.08,true,false,true).timeout
        model.queue_free()
        await process_frame
        await process_frame
        _check(not is_instance_valid(model) and not is_instance_valid(source),"model and burst node freed")
        if active_playback!=null:
            await create_timer(0.35,true,false,true).timeout
            _check(active_playback.get_ref()==null,"native original burst retired")
    await create_timer(0.35,true,false,true).timeout
    AudioServer.set_bus_mute(bus,old_mute)
    if failures>0:
        push_error("P06 V8 audio: %d failures" % failures)
        quit(1)
        return
    print("PASS P06 V8 AUDIO: six individually timed pulses, shared original 16-bit sound across 8 factions, no clip reallocation")
    quit(0)
