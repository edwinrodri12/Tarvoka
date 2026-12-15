extends SceneTree
# Combined OST/SFX lifecycle: requires installed original OST masters.
const Director=preload("res://scripts/audio/AudioDirector.gd")
const Prefs=preload("res://scripts/audio/AudioPreferencesV2.gd")
const Mixer=preload("res://scripts/audio/SfxMixerV1.gd")
const FIXTURE_PREFIX="user://sfx_ost43_joint_reentry_"
var failures: int=0
var checks: int=0

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool,label: String) -> bool:
    checks+=1
    if not ok:
        failures+=1
        push_error("Joint OST/SFX reentry: "+label)
    return ok

func _run() -> void:
    var fixture: String=FIXTURE_PREFIX+str(OS.get_process_id())+"_"+str(Time.get_ticks_usec())+".cfg"
    var initial={"master":80,"music":70,"effects":60,"ambience":50}
    var changed={"master":65,"music":55,"effects":45,"ambience":35}
    if not check(Prefs.write(initial,fixture),"isolated fixture"):
        quit(1)
        return
    var d:=Director.new()
    d.config_path=fixture
    root.add_child(d)
    if not check(Mixer._combined_owned_by(d) and d.music!=null and d._outgoing!=null and d.get_child_count()==Director.VOICES+2,"exact owned voice count"):
        d.free()
        quit(1)
        return
    var incoming: AudioStreamPlayer=d.music
    var outgoing: AudioStreamPlayer=d._outgoing
    var original_effects: Array[AudioStreamPlayer]=d.effects.duplicate()
    if not check(d.set_track("alianza_norte","battle") and d.music.stream is AudioStreamOggVorbis,"original OST stream, no fallback"):
        d.free()
        quit(1)
        return
    await create_timer(0.15).timeout
    check(d.set_track("pacto_escarlata","battle") and d._fade_duration>0.0 and outgoing.stream is AudioStreamOggVorbis,"actual crossfade")
    check(d.play_effect("turn"),"UI effect during crossfade")
    var effects_before: int=d.effects_started
    root.remove_child(d)
    check(not Mixer._combined_owned_by(d) and incoming.stream==null and outgoing.stream==null and d._clips.is_empty(),"both music voices and cache released")
    check(d.active_track.is_empty() and d.base_track.is_empty() and d._fade_duration==0.0 and d._critical.is_empty() and d._power.is_empty() and d._terminal.is_empty(),"old music state retired")
    var competing:=Director.new()
    competing.config_path=fixture
    root.add_child(competing)
    check(competing.set_preferences(changed),"competing owner persists new settings")
    root.add_child(d)
    check(d.profile_status=="owner_busy" and Mixer._combined_owned_by(competing) and not d.set_track("alianza_norte","battle") and not d.play_effect("turn"),"busy owner cannot steal mixer")
    root.remove_child(d)
    competing.free()
    root.add_child(d)
    check(Mixer._combined_owned_by(d) and d.preferences()==changed,"re-entry loads committed settings")
    check(d.music==incoming and d._outgoing==outgoing and d.effects==original_effects and d.get_child_count()==Director.VOICES+2,"retained identities and no duplicate voices")
    check(incoming.stream==null and outgoing.stream==null and not incoming.playing and not outgoing.playing and d.effects_started==effects_before,"no implicit playback")
    check(d.set_track("alianza_norte","battle") and d.music.stream is AudioStreamOggVorbis and d.play_effect("turn"),"fresh authorized route and cue")
    check(d.set_track("pacto_escarlata","battle") and outgoing.stream!=null,"new independent crossfade")
    # Transfer the outgoing player while the original director is live.
    var foreign:=Node.new()
    root.add_child(foreign)
    var clip: AudioStream=outgoing.stream
    d.remove_child(outgoing)
    check(outgoing.stream==null,"old ownership released at transfer")
    check(d._fade_duration==0.0 and not d.is_processing() and d._outgoing_track.is_empty(),"outgoing removal settles fade immediately")
    check(incoming.playing and absf(incoming.volume_db-d._fade_target_db)<0.001,"surviving incoming restored to target gain")
    foreign.add_child(outgoing)
    outgoing.bus="Master"
    outgoing.stream=clip
    outgoing.stream_paused=false
    outgoing.play()
    check(not d.set_track("alianza_norte","battle"),"transferred voice blocks music route")
    d.set_suspended(true)
    check(outgoing.playing and not outgoing.stream_paused and outgoing.stream==clip,"suspension does not alter foreign playback")
    d.free()
    check(outgoing.playing and outgoing.stream==clip,"director exit does not clear foreign stream")
    outgoing.stop()
    outgoing.stream=null
    foreign.free()
    clip=null
    # Reverse case: removing the primary voice cannot leave a ghost score.
    var reverse:=Director.new()
    reverse.config_path=fixture
    root.add_child(reverse)
    check(reverse.set_track("alianza_norte","battle") and reverse.music.stream is AudioStreamOggVorbis,"fresh original for primary transfer")
    check(reverse.set_track("pacto_escarlata","battle") and reverse._outgoing.stream!=null,"primary removal during real fade")
    var primary: AudioStreamPlayer=reverse.music
    var retained: AudioStream=primary.stream
    reverse.remove_child(primary)
    check(reverse._fade_duration==0.0 and not reverse.is_processing() and reverse._outgoing.stream==null and not reverse._outgoing.playing,"primary removal retires secondary")
    var other:=Node.new()
    root.add_child(other)
    other.add_child(primary)
    primary.bus="Master"
    primary.stream=retained
    primary.stream_paused=false
    primary.play()
    reverse.free()
    check(primary.playing and primary.stream==retained,"primary foreign playback survives owner removal")
    primary.stop()
    primary.stream=null
    other.free()
    retained=null
    await create_timer(0.35).timeout
    check(DirAccess.remove_absolute(ProjectSettings.globalize_path(fixture))==OK,"remove isolated settings")
    print("Joint OST/SFX reentry: checks=%d failures=%d"%[checks,failures])
    quit(1 if failures else 0)
