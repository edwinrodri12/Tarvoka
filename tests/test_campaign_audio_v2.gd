extends SceneTree

const Catalog=preload("res://scripts/audio/SoundtrackCatalog.gd")
const RouterScript=preload("res://scripts/audio/CampaignAudioRouter.gd")
const Director=preload("res://scripts/audio/AudioDirector.gd")
const Prefs=preload("res://scripts/audio/AudioPreferences.gd")
var failures: int=0

func _initialize() -> void:
    call_deferred("_run")

func check(value: bool,label: String) -> void:
    if not value:
        failures+=1
        push_error("Campaign audio: "+label)

func settle() -> void:
    for i in range(6):
        await process_frame

func _run() -> void:
    # No synthetic filename shortcuts, or music in a detached QA/Studio.
    for id in range(1,51):
        var path: String="res://scenes/CampaignChapter%02d.tscn"%id
        check(ResourceLoader.exists(path) and RouterScript.chapter_number(path)==id,"real chapter path %02d"%id)
    for path in ["","res://scenes/Main.tscn","res://scenes/UnitArtStudioWeb.tscn","res://scenes/CampaignChapter00.tscn","res://scenes/CampaignChapter51.tscn","res://scenes/CampaignChapter1.tscn","res://scenes/CampaignChapter+1.tscn","res://scenes/CampaignChapter01.tscn.bak"]:
        check(RouterScript.chapter_number(path)==0,"reject "+path)
    var router: Node=root.get_node_or_null("CampaignAudioRouter")
    check(router!=null,"project autoload installed")
    if router==null:
        quit(1)
        return
    var values: Dictionary={"master":66,"music":32,"effects":58}
    check(Prefs.write(values),"isolated shared audio preferences")
    var packed: PackedScene=load("res://scenes/CampaignChapter01.tscn") as PackedScene
    var detached: Node=packed.instantiate()
    root.add_child(detached)
    await settle()
    check(not detached.has_node("CampaignAudioDirector"),"detached campaign silent")
    detached.free()

    var last: WeakRef
    var last_scene: WeakRef
    for id in [1,23,50]:
        var path: String="res://scenes/CampaignChapter%02d.tscn"%id
        check(change_scene_to_file(path)==OK,"actual transition "+path)
        await settle()
        if last!=null:
            check(last.get_ref()==null and last_scene.get_ref()==null,"previous scene and music freed")
        var host: Node=current_scene
        if host==null:
            check(false,"current scene present")
            continue
        check(host.scene_file_path==path,"real chapter scene active")
        var audio: Director=host.get_node_or_null("CampaignAudioDirector") as Director
        if audio==null:
            check(false,"campaign player attached "+path)
            continue
        last=weakref(audio)
        last_scene=weakref(host)
        check(audio.context=="campaign" and audio.music.playing,"campaign music active")
        var stream:=audio.music.stream as AudioStreamOggVorbis
        check(stream!=null and stream.loop and audio.active_track==Catalog.chapter(id),"correct campaign imported loop")
        stream=null
        check(audio.preferences()==values and audio.effects_started==0,"shared mix; no fabricated campaign cues")
        router._initial_scene()
        await settle()
        var count: int=0
        for child in host.get_children():
            if child is Director:
                count+=1
        check(count==1,"idempotent scene entry")
        audio.set_suspended(true)
        check(audio.music.stream_paused,"campaign pauses")
        audio.set_suspended(false)
        check(not audio.music.stream_paused,"campaign resumes")

    check(change_scene_to_file("res://scenes/Main.tscn")==OK,"actual return to Main")
    await settle()
    check(last==null or last.get_ref()==null,"campaign player released")
    var main: Node=current_scene
    if main==null:
        check(false,"Main loaded")
    else:
        check(not main.has_node("CampaignAudioDirector"),"no campaign player in Main")
        var bridge: Node=main.get_node_or_null("AudioBridge")
        var director: Director=bridge.get("director") as Director if bridge!=null else null
        check(director!=null,"original Main audio bridge")
        if director!=null:
            check(director.context in ["menu","battle"] and director.preferences()==values,"main context and same persisted mix")
    # Explicitly release the final scene and streamed audio before engine shutdown.
    if is_instance_valid(current_scene):
        var final_scene: Node=current_scene
        current_scene=null
        final_scene.free()
    await settle()
    if failures>0:
        quit(1)
        return
    print("PASS CAMPAIGN AUDIO V2: 50 canonical paths, 3 actual chapters, detached isolation, single player, pause and real return to Main")
    quit(0)
