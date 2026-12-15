extends RefCounted
class_name TarvokaSfxNativeLeaseV1

const Mixer=preload("res://scripts/audio/SfxMixerV1.gd")
const Player=preload("res://scripts/audio/SfxPlayerV1.gd")

# One action's temporary reference to the board-owned mixer. Never creates
# another player, reads hidden state or lets one controller stop all voices.
var _player: WeakRef
var _owner: WeakRef
var _loop: Dictionary={}
var _epoch: int=-1
var _effects_generation: int=-1
var _fired:=false
var _fire_started:=false
var _revision: int=0

func bind(audio: Node, owner: Control) -> bool:
    cancel()
    if not Player.tree_accepts_audio(audio) or not audio is Player or not audio.accepts_scope() or not Player.tree_accepts_audio(owner) or not owner.is_visible_in_tree() or Mixer.bus_muted(Mixer.SFX):
        return false
    _player=weakref(audio)
    _owner=weakref(owner)
    _epoch=audio.scope_epoch()
    _effects_generation=Mixer.mute_generation(Mixer.SFX)
    # A shared mixer can outlive its action panel. Retire the owned loop
    # even when no controller ever polls live() after hiding or removal.
    owner.tree_exiting.connect(_on_owner_exiting)
    owner.visibility_changed.connect(_on_owner_visibility_changed)
    audio.tree_exiting.connect(_on_player_exiting)
    return true

func _on_owner_exiting() -> void:
    cancel()

func _on_player_exiting() -> void:
    cancel()

func _on_owner_visibility_changed() -> void:
    var owner: Variant=_owner.get_ref() if _owner!=null else null
    if not is_instance_valid(owner) or not owner.is_visible_in_tree():
        cancel()

func live() -> bool:
    var audio: Variant=_player.get_ref() if _player!=null else null
    var owner: Variant=_owner.get_ref() if _owner!=null else null
    if not Player.tree_accepts_audio(audio) or not audio is Player or not audio.accepts_scope() or not Player.tree_accepts_audio(owner) or not owner.is_visible_in_tree() or audio.scope_epoch()!=_epoch or Mixer.bus_muted(Mixer.SFX) or Mixer.mute_generation(Mixer.SFX)!=_effects_generation:
        cancel()
        return false
    return true

func cue(name: String, gain: float) -> void:
    if not live():
        return
    var audio: Node=_player.get_ref() as Node
    var revision: int=_revision
    var handle: Dictionary=audio.play_cue(name,gain)
    # Signal listeners can invalidate/rebind the lease synchronously.
    if is_instance_valid(audio) and (_revision!=revision or not live()):
        audio.stop_cue(handle)

func loop(name: String, gain: float, seconds: float) -> void:
    if not live():
        return
    var audio: Node=_player.get_ref() as Node
    _revision+=1
    var revision: int=_revision
    audio.stop_cue(_loop)
    _loop={}
    var handle: Dictionary=audio.play_cue(name,gain,seconds)
    if not is_instance_valid(audio):
        return
    if _revision!=revision or not live():
        audio.stop_cue(handle)
        return
    _loop=handle

# One quiet, finite loop only if the actual native flame is visible.
# The flag travels with the lease when a public wreck is carried across a rebuild.
func fire_if_visible(model: Node3D, flame_path: NodePath, remaining: float) -> void:
    if not live():
        return
    var flame: Node3D=model.get_node_or_null(flame_path) as Node3D if is_instance_valid(model) else null
    if not is_finite(remaining) or remaining<=0.0 or flame==null or not flame.is_visible_in_tree():
        stop_fire()
        return
    if _fire_started:
        return
    _fire_started=true
    loop("fire_loop",-30.0,remaining)

# Stop the owned fire voice without resetting the one-shot crash/sink marker.
# A later refresh must not resurrect a flame whose audible window ended.
func stop_fire() -> void:
    if _fire_started:
        _revision+=1
        var audio: Variant=_player.get_ref() if _player!=null else null
        if is_instance_valid(audio):
            audio.stop_cue(_loop)
        _loop={}

func once_at(progress: float,marker: float,name: String,gain: float) -> void:
    if not _fired and is_finite(progress) and progress>=marker and live():
        _fired=true
        cue(name,gain)

func cancel() -> void:
    _revision+=1
    var owner: Variant=_owner.get_ref() if _owner!=null else null
    var audio: Variant=_player.get_ref() if _player!=null else null
    # Explicitly disconnect on every cancel/rebind. Old owners must not
    # cancel a replacement action, and no signal may retain a stale lease.
    if is_instance_valid(owner):
        if owner.tree_exiting.is_connected(_on_owner_exiting):
            owner.tree_exiting.disconnect(_on_owner_exiting)
        if owner.visibility_changed.is_connected(_on_owner_visibility_changed):
            owner.visibility_changed.disconnect(_on_owner_visibility_changed)
    if is_instance_valid(audio):
        if audio.tree_exiting.is_connected(_on_player_exiting):
            audio.tree_exiting.disconnect(_on_player_exiting)
        audio.stop_cue(_loop)
    _loop={}
    _player=null
    _owner=null
    _epoch=-1
    _effects_generation=-1
    _fired=false
    _fire_started=false

# Cleanup even when the model is already gone.
static func cancel_record(entry: Dictionary,key: String="sfx") -> void:
    if entry.has(key):
        entry[key].cancel()

# Only already presented tactical models may retain delayed hit audio.
# Never infer visibility from HP or query authoritative/private battle state.
static func public_actor(model: Node3D,scene: Node) -> bool:
    if not Player.tree_accepts_audio(model) or not Player.tree_accepts_audio(scene) or model.get_parent()!=scene or not model.is_visible_in_tree():
        return false
    if not bool(scene.get_meta("visual_only",false)) or int(scene.get_meta("viewer",-1)) not in [0,1]:
        return false
    var cell: Variant=model.get_meta("cell",null)
    if not cell is Vector2i:
        return false
    var cells: Dictionary=scene.get_meta("public_cells",{})
    var tile: Dictionary=cells.get(cell,{})
    return bool(tile.get("visible",false)) and bool(tile.get("seen",false))
