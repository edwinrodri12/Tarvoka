extends SceneTree
# Real Main/StoryChapterMenu signals, not direct fake audio events.
const Director=preload("res://scripts/audio/AudioDirector.gd")
const Mixer=preload("res://scripts/audio/SfxMixerV1.gd")
var checks: int=0
var failures: int=0

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool,label: String) -> void:
    checks+=1
    if not ok:
        failures+=1
        push_error("OST43 PROLOGUE ROUTE: "+label)

func settle() -> void:
    for i in range(8):
        await process_frame

func _run() -> void:
    if change_scene_to_file("res://scenes/Main.tscn")!=OK:
        quit(1)
        return
    await settle()
    var host: Node=current_scene
    var bridge: Node=host.get_node_or_null("AudioBridge")
    var audio: Director=bridge.get("director") as Director if bridge!=null else null
    if audio==null:
        push_error("OST43 PROLOGUE ROUTE: missing production owner")
        quit(1)
        return
    check(audio.set_preferences({"master":100,"music":100,"effects":100,"ambience":100}),"isolated profile")
    host.call("_open_story_selector",1)
    await settle()
    var story: Control=host.get("story_chapter_menu") as Control
    var intro: Node=story.get_node("CampaignPrologue")
    var board: Node=host.get("board")
    var before: Dictionary=board.get("state").duplicate(true)
    check(audio.active_track=="mapas_de_meridian","real map route")

    # Pause synchronously after opening, before the deferred bridge runs.
    story.call("open_prologue")
    intro.call("toggle_playback")
    await settle()
    check(audio.active_track=="introduccion" and audio._intro_paused and audio.music.stream_paused and not bool(intro.get("_playing")),"pre-route pause survives deferred entry")
    intro.call("toggle_playback")
    check(not audio._intro_paused and not audio.music.stream_paused,"ordinary resume remains synchronous")
    audio.music.seek(20.0)
    await create_timer(0.2).timeout
    check(audio.music.get_playback_position()>10.0,"nonzero intro cursor")
    intro.call("toggle_playback")
    check(audio._intro_paused,"pause prior presentation")
    # Close and reopen before the queued route sees the intervening map.
    intro.call("close")
    story.call("open_prologue")
    await settle()
    check(audio.active_track=="introduccion" and audio.music.playing and not audio.music.stream_paused and not audio._intro_paused,"reopened presentation is playing")
    check(audio.music.get_playback_position()<2.0 and int(intro.get("page"))==0,"reopening resets audio and visual cursor")

    # Pause the new presentation while the same previous intro was active.
    audio.music.seek(30.0)
    await create_timer(0.2).timeout
    intro.call("close")
    story.call("open_prologue")
    intro.call("toggle_playback")
    await settle()
    check(audio.active_track=="introduccion" and audio._intro_paused and audio.music.stream_paused,"same-frame reopen and pause")
    check(audio.music.get_playback_position()<2.0,"paused new presentation begins at zero")
    # A normal visibility refresh may not reset the current stream.
    intro.call("toggle_playback")
    audio.music.seek(12.0)
    await create_timer(0.2).timeout
    var retained: AudioStream=audio.music.stream
    bridge.call("_queue_context")
    await settle()
    check(audio.music.stream==retained and audio.music.get_playback_position()>8.0,"unrelated refresh preserves score cursor")
    retained=null

    # Opening then leaving before deferred routing must not leave an intro
    # request or manual pause that contaminates the next visit.
    intro.call("close")
    story.call("open_prologue")
    intro.call("toggle_playback")
    host.call("_story_to_home")
    await settle()
    check(audio.active_track=="estandarte_de_acero_v3" and not audio._intro_paused and not audio.music.stream_paused,"abandoned pending intro cannot pause home")
    host.call("_open_story_selector",1)
    await settle()
    story.call("open_prologue")
    await settle()
    check(audio.active_track=="introduccion" and not audio._intro_paused,"fresh visit has no stale intent")
    audio.set_suspended(true)
    intro.call("toggle_playback")
    intro.call("close")
    story.call("open_prologue")
    await settle()
    check(audio.music.stream_paused and not audio._intro_paused,"reopen preserves independent application suspension")
    audio.set_suspended(false)
    check(not audio.music.stream_paused,"application resume restores new presentation")
    intro.call("close")
    await settle()
    check(audio.active_track=="mapas_de_meridian" and not audio._intro_paused,"skip restores map")
    check(board.get("state")==before and Mixer._combined_owned_by(audio),"no gameplay mutation or duplicate audio owner")
    current_scene=null
    host.free()
    await create_timer(0.2).timeout
    print("OST43 PROLOGUE ROUTE: checks=%d failures=%d"%[checks,failures])
    if failures==0:
        print("PASS OST43 PROLOGUE ROUTE: deferred pause, rapid reopen, abandoned intent, OS suspension")
    quit(1 if failures else 0)
