extends RefCounted
class_name TarvokaSfxMixerV1

# Separate persistent SFX/ambience preferences. Never writes a battle save,
# DisplayPreferences, Master volume, or a music bus.
const PATH: String="user://tarvoka_sfx_v1.cfg"
const SFX: String="TarvokaSFX"
const AMBIENCE: String="TarvokaAmbience"
const DEFAULTS: Dictionary={"effects":80,"ambience":65}
static var _levels: Dictionary={}
static var _ready_mixer:=false
static var _mute_generations: Dictionary={}
static var _observed_mute: Dictionary={}

# The certified bank peaks below 0.8 full scale. Keep the sum of nominal
# voice gains <= 1.0 across ALL production SFX players, at maximum settings.
# This gives the PCM mix headroom without changing buses, samples or cues.
# Do not apply this budget to legacy/music players that are not registered.
const MIX_GAIN_BUDGET: float=1.0
static var _mix_voices: Dictionary={}
# Reference-only combined session. Standalone local values remain persisted
# independently until the release owner migrates a single four-field profile.
static var _combined_owner: WeakRef
static var _combined_bus: String=""
static var _combined_effects: int=80
static var _combined_ambience: int=65
static var _combined_master_muted: bool=false

static func _combined_owned_by(owner: Node) -> bool:
    return _combined_owner!=null and is_instance_valid(owner) and _combined_owner.get_ref()==owner

static func combined_available_for(owner: Node) -> bool:
    return is_instance_valid(owner) and owner.is_inside_tree() and (_combined_owner==null or not is_instance_valid(_combined_owner.get_ref()) or _combined_owned_by(owner))

static func bind_combined_mix(owner: Node,parent_bus: String) -> bool:
    if _combined_owned_by(owner):
        return _combined_bus==parent_bus
    if not combined_available_for(owner):
        return false
    if not is_instance_valid(owner) or not owner.is_inside_tree() or parent_bus in ["Master",SFX,AMBIENCE]:
        return false
    var index:int=AudioServer.get_bus_index(parent_bus)
    if index<=0 or AudioServer.get_bus_send(index)!="Master":
        return false
    if _combined_owner!=null and is_instance_valid(_combined_owner.get_ref()) and not _combined_owned_by(owner):
        return false
    ensure()
    # Main creates the standalone tactical buses before the deferred
    # director. Native Godot routes sends to later buses straight to Master.
    # Godot 4.3 Web Bus.move uses toIndex-1 even for LEFTWARD moves, which
    # would displace Master. Move only the tactical children RIGHTWARD to
    # the explicit count instead: native and Web both insert at count-1.
    # Preserve the relative order of all other buses. No add_bus(-1).
    if mini(AudioServer.get_bus_index(SFX),AudioServer.get_bus_index(AMBIENCE))<=0:
        return false
    index=AudioServer.get_bus_index(parent_bus)
    if index<=0:
        return false
    if AudioServer.get_bus_index(SFX)<=index or AudioServer.get_bus_index(AMBIENCE)<=index:
        for name in [SFX,AMBIENCE]:
            var child: int=AudioServer.get_bus_index(name)
            var count: int=AudioServer.get_bus_count()
            if child<count-1:
                AudioServer.move_bus(child,count)
    index=AudioServer.get_bus_index(parent_bus)
    if index<=0 or AudioServer.get_bus_send(index)!="Master":
        return false
    if AudioServer.get_bus_index(SFX)<=index or AudioServer.get_bus_index(AMBIENCE)<=index:
        return false
    _combined_owner=weakref(owner)
    _combined_bus=parent_bus
    _combined_effects=int(_levels["effects"])
    _combined_ambience=int(_levels["ambience"])
    _combined_master_muted=false
    _apply()
    return true

static func update_combined_mix(owner: Node,effects: int,ambience: int,master_muted: bool) -> bool:
    if not _combined_owned_by(owner) or effects<0 or effects>100 or ambience<0 or ambience>100:
        return false
    _combined_effects=effects
    _combined_ambience=ambience
    _combined_master_muted=master_muted
    _apply()
    return true

static func unbind_combined_mix(owner: Node) -> void:
    if not _combined_owned_by(owner):
        return
    # Retire old receipts even if the fallback profile is immediately audible.
    for name in [SFX,AMBIENCE]:
        var index:int=AudioServer.get_bus_index(name)
        if index>=0:
            AudioServer.set_bus_mute(index,true)
            _observe_mute(name,true)
    _combined_owner=null
    _combined_bus=""
    _combined_master_muted=false
    _apply()

static func _prune_mix_voices() -> void:
    for id in _mix_voices.keys():
        var ref: WeakRef=_mix_voices[id]["voice"]
        var voice:=ref.get_ref() as AudioStreamPlayer
        if not is_instance_valid(voice) or not voice.is_inside_tree() or not voice.playing or voice.is_queued_for_deletion():
            _mix_voices.erase(id)

static func _apply_mix_headroom() -> void:
    var total: float=0.0
    for entry in _mix_voices.values():
        total+=float(entry["gain"])
    var scale: float=minf(1.0,MIX_GAIN_BUDGET/maxf(total,0.000001))
    for entry in _mix_voices.values():
        var ref: WeakRef=entry["voice"]
        var voice:=ref.get_ref() as AudioStreamPlayer
        if is_instance_valid(voice):
            var db: float=linear_to_db(maxf(float(entry["gain"])*scale,0.000001))
            if not is_equal_approx(voice.volume_db,db):
                voice.volume_db=db

# Reserve before play(), including the new voice even though it is not yet
# playing. Prune any stopped/finished slots from other owners first.
static func reserve_voice(voice: AudioStreamPlayer,desired_db: float) -> void:
    if not is_instance_valid(voice) or not is_finite(desired_db):
        return
    _prune_mix_voices()
    _mix_voices[voice.get_instance_id()]={"voice":weakref(voice),"gain":db_to_linear(desired_db)}
    _apply_mix_headroom()

static func update_voice_gain(voice: AudioStreamPlayer,desired_db: float) -> void:
    if not is_instance_valid(voice) or not is_finite(desired_db):
        return
    var id: int=voice.get_instance_id()
    if not _mix_voices.has(id):
        return
    var gain: float=db_to_linear(desired_db)
    if is_equal_approx(float(_mix_voices[id]["gain"]),gain):
        return
    _prune_mix_voices()
    if _mix_voices.has(id):
        _mix_voices[id]["gain"]=gain
    _apply_mix_headroom()

static func release_voice(voice: AudioStreamPlayer) -> void:
    if is_instance_valid(voice):
        _mix_voices.erase(voice.get_instance_id())
    _prune_mix_voices()
    _apply_mix_headroom()

static func managed_voice_count() -> int:
    _prune_mix_voices()
    _apply_mix_headroom()
    return _mix_voices.size()


static func load_config(path: String=PATH) -> Dictionary:
    var values: Dictionary=DEFAULTS.duplicate()
    if not path.begins_with("user://"):
        return values
    var cfg:=ConfigFile.new()
    if cfg.load(path)!=OK:
        return values
    var version: Variant=cfg.get_value("audio","version",-1)
    if not (version is int) or version!=1:
        return values
    for key in DEFAULTS:
        var value: Variant=cfg.get_value("audio",key,DEFAULTS[key])
        if value is int and value>=0 and value<=100:
            values[key]=value
    return values

static func save_config(values: Dictionary,path: String=PATH) -> bool:
    if not path.begins_with("user://"):
        return false
    for key in DEFAULTS:
        if not values.get(key) is int or int(values[key])<0 or int(values[key])>100:
            return false
    var cfg:=ConfigFile.new()
    cfg.set_value("audio","version",1)
    for key in DEFAULTS:
        cfg.set_value("audio",key,values[key])
    # Same-directory verified replacement preserves the old preferences if
    # storage is full, unavailable, or the temporary path is obstructed.
    var temporary: String=path+".tmp"
    var temp_abs: String=ProjectSettings.globalize_path(temporary)
    if DirAccess.dir_exists_absolute(temp_abs):
        return false
    if cfg.save(temporary)!=OK:
        if FileAccess.file_exists(temporary):
            DirAccess.remove_absolute(temp_abs)
        return false
    var verified:=ConfigFile.new()
    var valid: bool=verified.load(temporary)==OK and verified.get_value("audio","version",-1)==1
    for key in DEFAULTS:
        valid=valid and verified.get_value("audio",key,-1)==values[key]
    if not valid or DirAccess.rename_absolute(temp_abs,ProjectSettings.globalize_path(path))!=OK:
        if FileAccess.file_exists(temporary):
            DirAccess.remove_absolute(temp_abs)
        return false
    return true

static func _bus(name: String) -> int:
    var index: int=AudioServer.get_bus_index(name)
    if index<0:
        # Godot 4.3 Web sample backend forwards add_bus(-1) to a broken
        # JS Bus.addAt append path, which can reorder/disconnect Master.
        # Growing the count appends in order on both native and Web.
        index=AudioServer.get_bus_count()
        AudioServer.set_bus_count(index+1)
        AudioServer.set_bus_name(index,name)
    AudioServer.set_bus_send(index,_combined_bus if not _combined_bus.is_empty() else "Master")
    return index

static func ensure() -> void:
    if not _ready_mixer:
        _levels=load_config()
        _ready_mixer=true
        _apply()
    elif AudioServer.get_bus_index(SFX)<0 or AudioServer.get_bus_index(AMBIENCE)<0:
        _apply()

static func _apply() -> void:
    for key in DEFAULTS:
        var index: int=_bus(SFX if key=="effects" else AMBIENCE)
        var volume: float=float((_combined_effects if key=="effects" else _combined_ambience) if not _combined_bus.is_empty() else _levels[key])/100.0
        var muted:bool=volume<=0.0 or _combined_master_muted
        AudioServer.set_bus_mute(index,muted)
        AudioServer.set_bus_volume_db(index,linear_to_db(maxf(volume,0.001)))
        _observe_mute(SFX if key=="effects" else AMBIENCE,muted)

# Query the actual audio bus: Movie Maker may deliberately override
# preferences for capture, and 0% must not allocate silent playback.
static func _observe_mute(name: String,muted: bool) -> void:
    if muted and not bool(_observed_mute.get(name,false)):
        _mute_generations[name]=int(_mute_generations.get(name,0))+1
    _observed_mute[name]=muted

static func bus_muted(name: String) -> bool:
    ensure()
    var index: int=AudioServer.get_bus_index(name)
    var muted: bool=index<0 or AudioServer.is_bus_mute(index)
    _observe_mute(name,muted)
    return muted

# Each transition to silence invalidates previously queued/playing audio on
# just that bus, even if the user re-enables it before the next process tick.
static func mute_generation(name: String) -> int:
    bus_muted(name)
    return int(_mute_generations.get(name,0))

static func level(key: String) -> int:
    ensure()
    if not DEFAULTS.has(key):
        return 0
    return (_combined_effects if key=="effects" else _combined_ambience) if not _combined_bus.is_empty() else int(_levels[key])

static func set_level(key: String,value: int) -> bool:
    if not DEFAULTS.has(key) or not _combined_bus.is_empty():
        return false
    ensure()
    # Commit the profile before changing live buses or mute generations.
    # A failed save must not stop a valid action or alter the previous mix.
    var proposed: Dictionary=_levels.duplicate()
    proposed[key]=clampi(value,0,100)
    if not save_config(proposed):
        return false
    _levels=proposed
    _apply()
    return true
