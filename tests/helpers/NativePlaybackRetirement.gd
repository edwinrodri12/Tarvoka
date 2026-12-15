extends RefCounted
# Test-only native playback lifetime probe. Never holds a strong audio ref
# across frames, never stops a voice or changes the production mixer.
var _refs:Dictionary={}
var observed:int=0
var released:int=0

func remember(voice:AudioStreamPlayer,cue:String)->bool:
    if not is_instance_valid(voice) or not voice.has_stream_playback():
        return false
    var playback:AudioStreamPlayback=voice.get_stream_playback()
    if playback==null:
        return false
    var id:int=playback.get_instance_id()
    if _refs.has(id):
        return false
    _refs[id]={"cue":cue,"ref":weakref(playback)}
    observed+=1
    return true

func _prune()->void:
    for id in _refs.keys():
        var reference:WeakRef=_refs[id]["ref"]
        if reference.get_ref()==null:
            _refs.erase(id)
            released+=1

func drain(tree:SceneTree,timeout_ms:int=750)->Array[String]:
    var deadline:int=Time.get_ticks_msec()+timeout_ms
    _prune()
    while not _refs.is_empty() and Time.get_ticks_msec()<deadline:
        await tree.create_timer(.02,true,false,true).timeout
        _prune()
    var pending:Array[String]=[]
    for id in _refs:
        pending.append("%s:%s"%[_refs[id]["cue"],id])
    return pending
