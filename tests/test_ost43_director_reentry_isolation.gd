extends SceneTree
# Engine-level ownership test. Require real Vorbis masters when the
# original-assets gate is enabled; never label WAV fallback as original.
const Director=preload("res://scripts/audio/AudioDirector.gd")
const Mixer=preload("res://scripts/audio/SfxMixerV1.gd")
const Prefs=preload("res://scripts/audio/AudioPreferencesV2.gd")
const FIXTURE="user://tarvoka_ost43_reentry_isolation.cfg"
const AUDIBLE={"master":75,"music":45,"effects":80,"ambience":65}
var checks:=0
var failures:=0

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool,label: String) -> void:
    checks+=1
    if not ok:
        failures+=1
        push_error("OST43 ownership: "+label)

func _run() -> void:
    if FileAccess.file_exists(FIXTURE) or FileAccess.file_exists(FIXTURE+".tmp"):
        push_error("Use an isolated empty user profile")
        quit(1)
        return
    check(Prefs.write(AUDIBLE,FIXTURE),"fixture written")
    var owner:=Director.new()
    owner.config_path=FIXTURE
    root.add_child(owner)
    check(Mixer._combined_owned_by(owner),"owner admitted")
    check(owner.get_child_count()==Director.VOICES+2,"bounded music and UI voices")
    var incoming: AudioStreamPlayer=owner.music
    var outgoing: AudioStreamPlayer=owner._outgoing
    var voices: Array[AudioStreamPlayer]=owner.effects.duplicate()
    check(owner.set_context("menu") and owner.play_effect("turn"),"initial playback")
    var original_required: bool=OS.get_environment("TARVOKA_QA_ORIGINAL_OST")=="1"
    var original_menu: bool=incoming.stream is AudioStreamOggVorbis and owner.active_track=="estandarte_de_acero_v3"
    check(not original_required or original_menu,"original menu, not WAV fallback")
    check(owner.set_context("battle") and outgoing.stream!=null and incoming.stream!=null,"two-voice crossfade")
    var original_battle: bool=incoming.stream is AudioStreamOggVorbis and outgoing.stream is AudioStreamOggVorbis and not owner.active_track.begins_with("legacy:")
    check(not original_required or original_battle,"both crossfade streams are original Vorbis")
    root.remove_child(owner)
    check(not Mixer._combined_owned_by(owner),"owner released")
    check(incoming.stream==null and outgoing.stream==null and not incoming.playing and not outgoing.playing,"both music streams retired")
    check(voices.all(func(voice:AudioStreamPlayer):return voice.stream==null and not voice.playing),"effect streams retired")
    var rival:=Director.new()
    rival.config_path=FIXTURE
    root.add_child(rival)
    check(Mixer._combined_owned_by(rival),"competitor admitted")
    root.add_child(owner)
    check(owner.profile_status=="owner_busy" and not owner.set_context("menu") and not owner.play_effect("turn"),"blocked reentry does not steal owner")
    check(owner.music==incoming and owner._outgoing==outgoing and owner.effects==voices and owner.get_child_count()==Director.VOICES+2,"no duplicate nodes")
    root.remove_child(owner)
    rival.free()
    root.add_child(owner)
    check(Mixer._combined_owned_by(owner),"valid reentry reacquires")
    check(owner.context=="battle" and owner.active_track.is_empty() and not incoming.playing and not outgoing.playing,"context retained without implicit replay")
    check(owner.music==incoming and owner._outgoing==outgoing and owner.effects==voices,"same owned nodes reused")
    check(owner.set_context("battle") and incoming.stream!=null,"explicit restart")
    check(owner.set_context("menu") and outgoing.stream!=null,"crossfade after reentry")
    var foreign:=Node.new()
    root.add_child(foreign)
    var clip: AudioStream=outgoing.stream
    owner.remove_child(outgoing)
    check(outgoing.stream==null and not outgoing.playing,"outgoing retires before transfer")
    foreign.add_child(outgoing)
    outgoing.bus="Master"
    outgoing.stream=clip
    outgoing.stream_paused=false
    outgoing.play()
    check(not owner.set_context("battle") and outgoing.stream==clip,"foreign music cannot be reused")
    owner.set_suspended(true)
    check(outgoing.stream==clip and outgoing.playing and not outgoing.stream_paused,"suspension does not mutate foreign voice")
    owner.free()
    check(outgoing.stream==clip and outgoing.playing,"retirement does not mutate foreign voice")
    outgoing.stop()
    outgoing.stream=null
    foreign.free()
    await process_frame
    await create_timer(0.35,true,false,true).timeout
    check(not is_instance_valid(owner),"owner destroyed")
    check(DirAccess.remove_absolute(ProjectSettings.globalize_path(FIXTURE))==OK,"fixture cleaned")
    print("OST43_REENTRY_CONTRACT checks=",checks," failures=",failures," original_masters=",original_menu and original_battle)
    quit(0 if failures==0 else 1)
