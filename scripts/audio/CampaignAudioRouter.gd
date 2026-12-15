extends Node
# One scene-owned player for actual campaign chapters. This autoload only
# routes scene entry; a bounded timer observes only public outcome/round counters.
# Never reads hidden tactical information or writes gameplay state.
const Catalog=preload("res://scripts/audio/SoundtrackCatalog.gd")
const Director=preload("res://scripts/audio/AudioDirector.gd")
const SfxPlayer=preload("res://scripts/audio/SfxPlayerV1.gd")
const PREFIX: String="res://scenes/CampaignChapter"
const SUFFIX: String=".tscn"
const CHILD: StringName=&"CampaignAudioDirector"

func _ready() -> void:
    get_tree().node_added.connect(_on_node_added)
    call_deferred("_initial_scene")

static func chapter_number(path: String) -> int:
    if not path.begins_with(PREFIX) or not path.ends_with(SUFFIX):
        return 0
    var number: String=path.substr(PREFIX.length(),path.length()-PREFIX.length()-SUFFIX.length())
    if number.length()!=2 or not number.is_valid_int():
        return 0
    var id: int=number.to_int()
    return id if id>=1 and id<=50 and number=="%02d"%id else 0

func _initial_scene() -> void:
    var scene: Node=get_tree().current_scene
    if is_instance_valid(scene) and chapter_number(scene.scene_file_path)>0:
        _attach(weakref(scene))

func _on_node_added(node: Node) -> void:
    if node.get_parent()!=get_tree().root or chapter_number(node.scene_file_path)==0:
        return
    call_deferred("_attach",weakref(node))

func _attach(reference: WeakRef) -> void:
    var scene: Node=reference.get_ref() as Node
    if not SfxPlayer.tree_accepts_audio(scene):
        return
    if get_tree().current_scene!=scene:
        # Actual scene changes may assign current_scene after insertion.
        # Retry once on the next frame; detached previews remain silent.
        await get_tree().process_frame
        scene=reference.get_ref() as Node
    if not SfxPlayer.tree_accepts_audio(scene) or get_tree().current_scene!=scene or chapter_number(scene.scene_file_path)==0:
        return
    if scene.has_node(NodePath(CHILD)):
        return
    var player:=Director.new()
    player.name=CHILD
    scene.add_child(player)
    if not player.set_track(Catalog.chapter(chapter_number(scene.scene_file_path)),"campaign"):
        player.queue_free()
        return
    # Campaign chapters use different board implementations. The common public
    # mission status also covers support orders, dialogue choices and retries.
    var observer:=Timer.new()
    observer.name="OutcomeObserver"
    observer.wait_time=0.25
    observer.process_mode=Node.PROCESS_MODE_PAUSABLE
    player.add_child(observer)
    # A restored terminal chapter must not silently loop its battle theme.
    # Apply its public outcome once on attachment; the timer handles changes.
    var state: Dictionary={"previous":"ongoing"}
    observer.timeout.connect(_observe.bind(weakref(scene),weakref(player),state))
    _observe(weakref(scene),weakref(player),state)
    observer.start()

static func _status(scene: Node) -> String:
    for info in scene.get_property_list():
        if str(info.get("name",""))=="mission":
            var value: Variant=scene.get("mission")
            return str(value.get("status","")) if value is Dictionary else ""
    return ""

# The first six missions use completed/failed; field missions use won/lost.
# Both are authoritative public outcomes, not inferred from enemy units.
static func outcome(status: String) -> String:
    if status in ["completed","won"]:
        return "won"
    if status in ["failed","lost"]:
        return "lost"
    return "ongoing"

func _observe(scene_ref: WeakRef, player_ref: WeakRef, state: Dictionary) -> void:
    var scene: Node=scene_ref.get_ref() as Node
    var player: Director=player_ref.get_ref() as Director
    if not SfxPlayer.tree_accepts_audio(scene) or not SfxPlayer.tree_accepts_audio(player) or get_tree().current_scene!=scene:
        return
    var next: String=outcome(_status(scene))
    if next!=str(state["previous"]):
        var accepted: bool=false
        if next=="won":
            accepted=player.show_result(true,chapter_number(scene.scene_file_path)==50)
        elif next=="lost":
            accepted=player.show_result(false)
        else:
            accepted=player.clear_result()
        # A failed resource/player transition is not a delivered outcome.
        # Keep the previous receipt so the next observation can retry.
        if not accepted:
            return
        state["previous"]=next
    if next!="ongoing":
        return
    var remaining: int=-1
    if scene.has_method("audio_rounds_remaining"):
        remaining=int(scene.call("audio_rounds_remaining"))
    player.set_critical(deadline_track(remaining))

static func deadline_track(remaining: int) -> String:
    return "cuenta_regresiva" if remaining>=1 and remaining<=2 else ""
