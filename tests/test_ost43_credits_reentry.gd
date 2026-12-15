extends SceneTree
# Production Main, real credits menu signals, actual one-shot music.
const Director=preload("res://scripts/audio/AudioDirector.gd")
const Mixer=preload("res://scripts/audio/SfxMixerV1.gd")
var checks:=0
var failures:=0

func _initialize()->void:
    call_deferred("_run")

func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:
        failures+=1
        push_error("OST43 CREDITS REENTRY: "+label)

func settle()->void:
    for i in range(8):
        await process_frame

func _run()->void:
    if change_scene_to_file("res://scenes/Main.tscn")!=OK:
        quit(1)
        return
    await settle()
    var host:Node=current_scene
    var bridge:Node=host.get_node_or_null("AudioBridge")
    var audio:Director=bridge.get("director") as Director if bridge!=null else null
    if audio==null:
        check(false,"real owner missing")
        quit(1)
        return
    check(audio.set_preferences({"master":100,"music":100,"effects":100,"ambience":100}),"isolated profile")
    host.call("_show_home_menu")
    await settle()
    var board:Node=host.get("board")
    var before:Dictionary=board.get("state").duplicate(true)
    host.call("_open_credits_from_home")
    await settle()
    check(audio.active_track=="mas_alla_de_meridian" and audio.music.stream is AudioStreamOggVorbis,"real credit score")
    var clip:AudioStream=audio.music.stream
    audio.music.seek(20.0)
    await create_timer(.20).timeout
    check(audio.music.get_playback_position()>10.0,"nonzero cursor")
    bridge.call("_queue_context")
    await settle()
    check(audio.music.stream==clip and audio.music.get_playback_position()>10.0,"unrelated route does not restart")
    host.call("_close_credits_from_home")
    host.call("_open_credits_from_home")
    await settle()
    check(audio.music.stream==clip and audio.music.playing and audio.music.get_playback_position()<2.0,"same-frame reopen restarts exact score")
    check(audio._outgoing.stream==null,"no duplicate outgoing track")
    audio.music.stop()
    bridge.call("_queue_context")
    await settle()
    check(not audio.music.playing,"completed credits remain silent on refresh")
    host.call("_close_credits_from_home")
    host.call("_open_credits_from_home")
    await settle()
    check(audio.music.playing and audio.music.get_playback_position()<2.0,"completed credits restart on new opening")
    audio.set_suspended(true)
    host.call("_close_credits_from_home")
    host.call("_open_credits_from_home")
    await settle()
    check(audio.music.stream_paused and audio.music.get_playback_position()<2.0,"application suspension survives restart")
    audio.set_suspended(false)
    check(not audio.music.stream_paused,"application resume")
    host.call("_close_credits_from_home")
    await settle()
    check(audio.active_track=="estandarte_de_acero_v3" and not audio.replay_menu_credits(),"home does not replay credits")
    check(board.get("state")==before and Mixer._combined_owned_by(audio),"no game mutation or duplicate owner")
    clip=null
    current_scene=null
    host.free()
    await create_timer(.2).timeout
    print("OST43_CREDITS_REENTRY checks=",checks," failures=",failures)
    quit(1 if failures else 0)
