extends RefCounted
class_name TarvokaSfxNativeLeaseV1

# One action's temporary reference to the board-owned mixer. Never creates
# another player, reads hidden state or lets one controller stop all voices.
var _player: WeakRef
var _owner: WeakRef
var _loop: Dictionary={}
var _epoch: int=-1
var _fired:=false

func bind(audio: Node, owner: Control) -> bool:
    cancel()
    if not is_instance_valid(audio) or not is_instance_valid(owner) or not owner.is_visible_in_tree():
        return false
    _player=weakref(audio)
    _owner=weakref(owner)
    _epoch=audio.scope_epoch()
    return true

func live() -> bool:
    var audio: Variant=_player.get_ref() if _player!=null else null
    var owner: Variant=_owner.get_ref() if _owner!=null else null
    if not is_instance_valid(audio) or not is_instance_valid(owner) or not owner.is_visible_in_tree() or audio.scope_epoch()!=_epoch:
        cancel()
        return false
    return true

func cue(name: String, gain: float) -> void:
    if live():
        _player.get_ref().play_cue(name,gain)

func loop(name: String, gain: float, seconds: float) -> void:
    if live():
        var audio: Node=_player.get_ref() as Node
        audio.stop_cue(_loop)
        _loop=audio.play_cue(name,gain,seconds)

func once_at(progress: float,marker: float,name: String,gain: float) -> void:
    if not _fired and is_finite(progress) and progress>=marker and live():
        _fired=true
        cue(name,gain)

func cancel() -> void:
    var audio: Variant=_player.get_ref() if _player!=null else null
    if is_instance_valid(audio):
        audio.stop_cue(_loop)
    _loop={}
    _player=null
    _owner=null
    _epoch=-1
    _fired=false
