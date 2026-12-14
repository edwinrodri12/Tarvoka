#!/usr/bin/env python3
"""Reference-only unified profile mixer overlay on exact pinned modules.
Never apply to a production checkout: the final unified settings UI and
production bridge still belong to the combined release integration.
"""
import hashlib
from pathlib import Path
import sys


def replace(source, old, new):
    if source.count(old) != 1:
        raise ValueError("joint overlay anchor differs: " + old[:80])
    return source.replace(old, new)


def blob(path):
    raw = path.read_bytes()
    return hashlib.sha1(b"blob " + str(len(raw)).encode() + b"\0" + raw).hexdigest()


def patch(root):
    mp = root / "scripts/audio/SfxMixerV1.gd"
    dp = root / "scripts/audio/AudioDirector.gd"
    if blob(mp) != "de38ece92330cfc92b36898c826492d7a87fe85c" or blob(dp) != "07c277a55456d43d98704b125da8afe86887183f":
        raise ValueError("unexpected exact joint input blobs")
    m = mp.read_text()
    d = dp.read_text()
    m = replace(m, "static var _mix_voices: Dictionary={}\n", """static var _mix_voices: Dictionary={}
# Reference-only combined session. Standalone local values remain persisted
# independently until the release owner migrates a single four-field profile.
static var _combined_owner: WeakRef
static var _combined_bus: String=""
static var _combined_effects: int=80
static var _combined_master_muted: bool=false

static func _combined_owned_by(owner: Node) -> bool:
    return _combined_owner!=null and is_instance_valid(owner) and _combined_owner.get_ref()==owner

static func bind_combined_mix(owner: Node,parent_bus: String) -> bool:
    if not is_instance_valid(owner) or not owner.is_inside_tree() or parent_bus in ["Master",SFX,AMBIENCE]:
        return false
    var index:int=AudioServer.get_bus_index(parent_bus)
    if index<=0 or AudioServer.get_bus_send(index)!="Master":
        return false
    if _combined_owner!=null and is_instance_valid(_combined_owner.get_ref()) and not _combined_owned_by(owner):
        return false
    ensure()
    _combined_owner=weakref(owner)
    _combined_bus=parent_bus
    _combined_effects=int(_levels["effects"])
    _combined_master_muted=false
    _apply()
    return true

static func update_combined_mix(owner: Node,effects: int,master_muted: bool) -> bool:
    if not _combined_owned_by(owner) or effects<0 or effects>100:
        return false
    _combined_effects=effects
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
""")
    m = replace(m, '        AudioServer.set_bus_send(index,"Master")\n    return index', '    AudioServer.set_bus_send(index,_combined_bus if not _combined_bus.is_empty() else "Master")\n    return index')
    m = replace(m, """        var volume: float=float(_levels[key])/100.0
        AudioServer.set_bus_mute(index,volume<=0.0)
        AudioServer.set_bus_volume_db(index,linear_to_db(maxf(volume,0.001)))
        _observe_mute(SFX if key=="effects" else AMBIENCE,volume<=0.0)""", """        var volume: float=float(_combined_effects if key=="effects" and not _combined_bus.is_empty() else _levels[key])/100.0
        var muted:bool=volume<=0.0 or _combined_master_muted
        AudioServer.set_bus_mute(index,muted)
        AudioServer.set_bus_volume_db(index,linear_to_db(maxf(volume,0.001)))
        _observe_mute(SFX if key=="effects" else AMBIENCE,muted)""")
    m = replace(m, '    return int(_levels.get(key,0))', '    return _combined_effects if key=="effects" and not _combined_bus.is_empty() else int(_levels.get(key,0))')
    m = replace(m, '    if not DEFAULTS.has(key):\n        return false\n    ensure()\n    # Commit the profile', '    if not DEFAULTS.has(key) or (key=="effects" and not _combined_bus.is_empty()):\n        return false\n    ensure()\n    # Commit the profile')
    d = replace(d, 'const Prefs=preload("res://scripts/audio/AudioPreferences.gd")', 'const Prefs=preload("res://scripts/audio/AudioPreferences.gd")\nconst Mixer=preload("res://scripts/audio/SfxMixerV1.gd")')
    d = replace(d, '    _values=Prefs.read(config_path)\n    music=AudioStreamPlayer.new()', '    _values=Prefs.read(config_path)\n    if not Mixer.bind_combined_mix(self,str(BUS_MASTER)):\n        push_error("Cannot bind combined audio session")\n        return\n    music=AudioStreamPlayer.new()')
    d = replace(d, '        AudioServer.add_bus()\n        index=AudioServer.bus_count-1', '        index=AudioServer.get_bus_count()\n        AudioServer.set_bus_count(index+1)')
    d = replace(d, '    _gain(BUS_EFFECTS,int(_values["effects"]))\n    if music!=null:', '    _gain(BUS_EFFECTS,int(_values["effects"]))\n    if not Mixer.update_combined_mix(self,int(_values["effects"]),_values["master"]==0):\n        push_error("Cannot update combined audio session")\n    if music!=null:')
    d = replace(d, 'func _exit_tree() -> void:\n    if music!=null:\n        music.stop()\n    _stop_effects()', 'func _exit_tree() -> void:\n    if music!=null:\n        music.stop()\n    _stop_effects()\n    Mixer.unbind_combined_mix(self)')
    # Extend the previously certified reference overlay with the exact V2
    # profile. No production source or legacy preferences are overwritten.
    m = replace(m, 'static var _combined_effects: int=80', 'static var _combined_effects: int=80\nstatic var _combined_ambience: int=65')
    m = replace(m, '    _combined_effects=int(_levels["effects"])', '    _combined_effects=int(_levels["effects"])\n    _combined_ambience=int(_levels["ambience"])')
    m = replace(m, 'static func update_combined_mix(owner: Node,effects: int,master_muted: bool) -> bool:\n    if not _combined_owned_by(owner) or effects<0 or effects>100:', 'static func update_combined_mix(owner: Node,effects: int,ambience: int,master_muted: bool) -> bool:\n    if not _combined_owned_by(owner) or effects<0 or effects>100 or ambience<0 or ambience>100:')
    m = replace(m, '    _combined_effects=effects\n    _combined_master_muted=master_muted', '    _combined_effects=effects\n    _combined_ambience=ambience\n    _combined_master_muted=master_muted')
    m = replace(m, 'float(_combined_effects if key=="effects" and not _combined_bus.is_empty() else _levels[key])', 'float((_combined_effects if key=="effects" else _combined_ambience) if not _combined_bus.is_empty() else _levels[key])')
    m = replace(m, '    return _combined_effects if key=="effects" and not _combined_bus.is_empty() else int(_levels.get(key,0))', '    if not DEFAULTS.has(key):\n        return 0\n    return (_combined_effects if key=="effects" else _combined_ambience) if not _combined_bus.is_empty() else int(_levels[key])')
    m = replace(m, 'if not DEFAULTS.has(key) or (key=="effects" and not _combined_bus.is_empty()):', 'if not DEFAULTS.has(key) or not _combined_bus.is_empty():')
    d = replace(d, 'const Prefs=preload("res://scripts/audio/AudioPreferences.gd")', 'const Prefs=preload("res://scripts/audio/AudioPreferencesV2.gd")')
    d = replace(d, 'var config_path: String=Prefs.FILE_PATH', 'var config_path: String=Prefs.PATH\nvar legacy_audio_path: String=Prefs.LEGACY_AUDIO\nvar legacy_sfx_path: String=Prefs.LEGACY_SFX\nvar profile_status: String=""')
    d = replace(d, 'var _values: Dictionary=Prefs.defaults()', 'var _values: Dictionary=Prefs.DEFAULTS.duplicate()')
    d = replace(d, '    _values=Prefs.read(config_path)', '    var loaded: Dictionary=Prefs.open_or_migrate(config_path,legacy_audio_path,legacy_sfx_path)\n    profile_status=str(loaded["status"])\n    _values=loaded["values"].duplicate()')
    d = replace(d, '    if not Prefs.valid(values) or not Prefs.write(values,config_path):', '    if not Mixer._combined_owned_by(self) or not Prefs.valid(values) or not Prefs.write(values,config_path):')
    d = replace(d, '    _values=values.duplicate()\n    _apply_mix()', '    _values=values.duplicate()\n    profile_status="existing"\n    _apply_mix()')
    d = replace(d, 'Mixer.update_combined_mix(self,int(_values["effects"]),_values["master"]==0)', 'Mixer.update_combined_mix(self,int(_values["effects"]),int(_values["ambience"]),_values["master"]==0)')
    # Tactical receipts in SfxPlayer remain the only tactical cue authority.
    # UI and turn/result stingers retain the music director's four voices.
    d = replace(d, '["ui_accept","ui_cancel","ui_denied","move","attack","impact","turn","victory","defeat"]', '["ui_accept","ui_cancel","ui_denied","turn","victory","defeat"]')
    # Ownership must be checked before any profile I/O, global bus mutation
    # or callback. A competing scene director is inert, even on pause/resume.
    m = replace(m, 'static func bind_combined_mix(owner: Node,parent_bus: String) -> bool:', '''static func combined_available_for(owner: Node) -> bool:
    return is_instance_valid(owner) and owner.is_inside_tree() and (_combined_owner==null or not is_instance_valid(_combined_owner.get_ref()) or _combined_owned_by(owner))

static func bind_combined_mix(owner: Node,parent_bus: String) -> bool:
    if _combined_owned_by(owner):
        return _combined_bus==parent_bus
    if not combined_available_for(owner):
        return false''')
    d = replace(d, '    process_mode=Node.PROCESS_MODE_ALWAYS\n    _bus(BUS_MASTER,&"Master")', '    process_mode=Node.PROCESS_MODE_ALWAYS\n    if not Mixer.combined_available_for(self):\n        profile_status="owner_busy"\n        return\n    _bus(BUS_MASTER,&"Master")')
    d = replace(d, '''    var loaded: Dictionary=Prefs.open_or_migrate(config_path,legacy_audio_path,legacy_sfx_path)
    profile_status=str(loaded["status"])
    _values=loaded["values"].duplicate()
    if not Mixer.bind_combined_mix(self,str(BUS_MASTER)):
        push_error("Cannot bind combined audio session")
        return''', '''    if not Mixer.bind_combined_mix(self,str(BUS_MASTER)):
        profile_status="owner_busy"
        return
    var loaded: Dictionary=Prefs.open_or_migrate(config_path,legacy_audio_path,legacy_sfx_path)
    profile_status=str(loaded["status"])
    _values=loaded["values"].duplicate()''')
    d = replace(d, 'func _apply_mix() -> void:\n    _gain(BUS_MASTER', 'func _apply_mix() -> void:\n    if not Mixer._combined_owned_by(self):\n        return\n    _gain(BUS_MASTER')
    d = replace(d, '    if cue not in EFFECTS or _paused', '    if not Mixer._combined_owned_by(self) or cue not in EFFECTS or _paused')
    mp.write_text(m)
    dp.write_text(d)
    print("PASS exact joint reference overlay; original source checkout untouched")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("usage: patch_joint_audio_contract.py ISOLATED_PROJECT")
    root = Path(sys.argv[1]).resolve()
    if (root / ".git").exists() or not (root / "receipts").is_dir():
        raise SystemExit("refuse production checkout; isolated receipts directory required")
    patch(root)
