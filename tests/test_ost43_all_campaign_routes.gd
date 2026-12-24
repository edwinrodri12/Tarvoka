extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")
# Actual production scene transitions in a fresh QA profile. No mission starts,
# orders, unlocks or checkpoint writes requested by this test.
const Catalog=preload("res://scripts/audio/SoundtrackCatalog.gd")
const Director=preload("res://scripts/audio/AudioDirector.gd")
const Router=preload("res://scripts/audio/CampaignAudioRouter.gd")
const Mixer=preload("res://scripts/audio/SfxMixerV1.gd")
const EXPECTED: Array[String]=[
    "antes_del_primer_disparo", "silencio_de_radar", "antes_del_primer_disparo", "antes_del_primer_disparo", "antes_del_primer_disparo", "antes_del_primer_disparo", "oceanos_de_guerra", "muralla_de_hierro", "muralla_de_hierro", "punta_de_lanza",
    "punta_de_lanza", "muralla_de_hierro", "cielo_en_llamas", "muralla_de_hierro", "oceanos_de_guerra", "muralla_de_hierro", "silencio_de_radar", "fronteras_en_llamas", "fronteras_en_llamas", "oceanos_de_guerra",
    "precio_de_la_victoria", "precio_de_la_victoria", "precio_de_la_victoria", "ultima_linea", "alas_supersonicas", "precio_de_la_victoria", "abismo_hostil", "precio_de_la_victoria", "cuenta_regresiva", "precio_de_la_victoria",
    "expediente_nudo_siete", "silencio_de_radar", "expediente_nudo_siete", "muralla_de_hierro", "expediente_nudo_siete", "expediente_nudo_siete", "oceanos_de_guerra", "expediente_nudo_siete", "expediente_nudo_siete", "expediente_nudo_siete",
    "precio_de_la_paz", "precio_de_la_paz", "precio_de_la_paz", "oceanos_de_guerra", "muralla_de_hierro", "precio_de_la_paz", "tormenta_de_acero", "precio_de_la_paz", "jefe_final", "precio_de_la_paz"
]
var failures: int=0
var checks: int=0
var rows: Array[Dictionary]=[]

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    call_deferred("_run")

func check(ok: bool,label: String) -> void:
    checks+=1
    if not ok:
        failures+=1
        push_error("OST43 CAMPAIGN ROUTES: "+label)

func _run() -> void:
    var manifest: Variant=JSON.parse_string(FileAccess.get_file_as_string("res://assets/audio/music/soundtrack_manifest.json"))
    if not manifest is Dictionary:
        push_error("OST43 CAMPAIGN ROUTES: missing manifest")
        quit(1)
        return
    var tracks: Dictionary={}
    for row: Dictionary in manifest.get("tracks",[]):
        tracks[row["id"]]=row
    check(tracks.size()==43,"exact catalog inventory")
    check(OS.get_environment("TARVOKA_QA_SOURCE").length()==40,"source provenance")
    var router: Node=root.get_node_or_null("CampaignAudioRouter")
    if router==null:
        push_error("OST43 CAMPAIGN ROUTES: missing real router")
        quit(1)
        return
    var prior_scene: WeakRef
    var prior_director: WeakRef
    for chapter in range(1,51):
        var label: String="chapter %02d"%chapter
        var path: String="res://scenes/CampaignChapter%02d.tscn"%chapter
        var expected: String=EXPECTED[chapter-1]
        check(Catalog.chapter(chapter)==expected,label+" authored assignment")
        if change_scene_to_file(path)!=OK:
            check(false,label+" scene transition")
            continue
        for i in range(12):
            await process_frame
        check(prior_scene==null or prior_scene.get_ref()==null,label+" previous scene released")
        check(prior_director==null or prior_director.get_ref()==null,label+" previous director released")
        var scene: Node=current_scene
        if scene==null or scene.scene_file_path!=path:
            check(false,label+" actual current scene")
            continue
        prior_scene=weakref(scene)
        var audio: Director=scene.get_node_or_null("CampaignAudioDirector") as Director
        if audio==null or audio.music==null:
            check(false,label+" actual scene-owned audio")
            continue
        prior_director=weakref(audio)
        check(Mixer._combined_owned_by(audio),label+" live mixer owner")
        check(audio.context=="campaign" and audio.base_track==expected and audio.active_track==expected,label+" live score")
        var clip: AudioStreamOggVorbis=audio.music.stream as AudioStreamOggVorbis
        if clip==null:
            check(false,label+" original Vorbis stream")
            continue
        check(audio.music.playing and clip.loop,label+" actual looping playback")
        check(absf(clip.get_length()-float(tracks[expected]["seconds"]))<0.12,label+" original duration")
        check(absf(audio.music.volume_db-Catalog.gain(expected))<0.01,label+" exact playback gain")
        var public_before: Dictionary=scene.get("mission").duplicate(true)
        # Exercise the real attach idempotence, never create a second owner.
        router.call("_attach",weakref(scene))
        check(scene.get_node_or_null("CampaignAudioDirector")==audio and audio.music.stream==clip,label+" duplicate attach harmless")
        var count: int=0
        for child in scene.get_children():
            if child is Director:
                count+=1
        check(count==1,label+" one music director")
        check(scene.get("mission")==public_before,label+" attachment leaves public mission unchanged")
        # Real operation-screen deadline API, using temporary public fixtures.
        # Restore immediately, without running UI/game handlers or saving.
        if chapter>=30:
            var original: Dictionary=scene.get("mission")
            var rules: Variant=scene.get("mission_rules")
            if rules==null:
                check(false,label+" operation rules")
            else:
                var limit: int=int(rules.spec.get("limit",0))
                check(limit>=3,label+" real deadline specification")
                for remaining in [3,2,1]:
                    scene.set("mission",{"status":"active","turn":limit-remaining+1})
                    var actual: int=int(scene.call("audio_rounds_remaining"))
                    check(actual==(remaining if chapter<=48 else -1),label+" public deadline "+str(remaining))
                    check(Router.deadline_track(actual)==("cuenta_regresiva" if chapter<=48 and remaining<=2 else ""),label+" deadline music "+str(remaining))
                scene.set("mission",{"status":"won","turn":limit})
                check(int(scene.call("audio_rounds_remaining"))==-1,label+" terminal deadline disabled")
                scene.set("mission",original)
        rows.append({"chapter":chapter,"scene":path,"track":expected,"duration":clip.get_length(),"loop":clip.loop,"gain_db":audio.music.volume_db})
        clip=null
    check(rows.size()==50,"all actual scenes observed")
    check(change_scene_to_file("res://scenes/Main.tscn")==OK,"return to Main")
    for i in range(12):
        await process_frame
    check(prior_scene==null or prior_scene.get_ref()==null,"last chapter released")
    check(prior_director==null or prior_director.get_ref()==null,"last director released")
    var host: Node=current_scene
    var bridge: Node=host.get_node_or_null("AudioBridge") if host!=null else null
    var live: Director=bridge.get("director") as Director if bridge!=null else null
    check(live!=null and Mixer._combined_owned_by(live),"Main reacquires mixer")
    if is_instance_valid(host):
        current_scene=null
        host.free()
    await create_timer(0.2).timeout
    check(Mixer._combined_owner==null or Mixer._combined_owner.get_ref()==null,"mixer owner released")
    var out: String="res://build/qa/ost43-campaign-routes/"
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))==OK,"receipt directory")
    var f:=FileAccess.open(out+"routes.json",FileAccess.WRITE)
    check(f!=null,"receipt writable")
    if f!=null:
        f.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"checks":checks,"failures":failures,"routes":rows,"scope":"Scene entry and public deadline routing only; no mission completion or balance validation"},"\t"))
        f.close()
    if failures==0:
        print("PASS OST43 ALL CAMPAIGN ROUTES: 50 actual scenes, 21 deadline APIs, one live owner and Main return")
    quit(0 if failures==0 else 1)
