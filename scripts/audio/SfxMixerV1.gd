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
        AudioServer.set_bus_send(index,"Master")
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
        var volume: float=float(_levels[key])/100.0
        AudioServer.set_bus_mute(index,volume<=0.0)
        AudioServer.set_bus_volume_db(index,linear_to_db(maxf(volume,0.001)))
        _observe_mute(SFX if key=="effects" else AMBIENCE,volume<=0.0)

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
    return int(_levels.get(key,0))

static func set_level(key: String,value: int) -> bool:
    if not DEFAULTS.has(key):
        return false
    ensure()
    _levels[key]=clampi(value,0,100)
    _apply()
    return save_config(_levels)
