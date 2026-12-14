extends SceneTree
const Director=preload("res://scripts/audio/AudioDirector.gd")
const SoundPanel=preload("res://scripts/audio/AudioSettingsPanel.gd")
const Prefs=preload("res://scripts/audio/AudioPreferencesV2.gd")
const Legacy=preload("res://scripts/audio/AudioPreferences.gd")
const Mixer=preload("res://scripts/audio/SfxMixerV1.gd")
const V2: String="user://unified_panel_qa.cfg"
const MUSIC: String="user://unified_panel_legacy_music.cfg"
var failures: int=0
var checks: int=0

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool,label: String) -> void:
    checks+=1
    if not ok:
        failures+=1
        push_error("Unified panel: "+label)

func _director() -> Director:
    var d:=Director.new()
    d.config_path=V2
    d.legacy_audio_path=MUSIC
    root.add_child(d)
    return d

func _panel(host: Control,director: Director) -> SoundPanel:
    var panel:=SoundPanel.new()
    panel.bind_audio(director)
    panel.position=Vector2(10,10)
    panel.size=Vector2(620,440)
    host.add_child(panel)
    return panel

func _draft(panel: SoundPanel,values: Dictionary) -> void:
    for key in Prefs.FIELDS:
        panel.sliders[key].value=values[key]

func _shown(panel: SoundPanel,values: Dictionary) -> bool:
    if panel._draft()!=values:
        return false
    for key in Prefs.FIELDS:
        if panel.values[key].text!="%d%%"%values[key]:
            return false
    return true

func _run() -> void:
    root.size=Vector2i(640,480)
    check(Legacy.write({"master":65,"music":40,"effects":25},MUSIC),"seed music")
    check(Mixer.set_level("effects",78) and Mixer.set_level("ambience",55),"seed SFX")
    var original_music: PackedByteArray=FileAccess.get_file_as_bytes(MUSIC)
    var original_sfx: PackedByteArray=FileAccess.get_file_as_bytes(Mixer.PATH)
    var d: Director=_director()
    var host:=Control.new()
    host.size=Vector2(640,480)
    root.add_child(host)
    var panel: SoundPanel=_panel(host,d)
    await process_frame
    await process_frame
    var initial: Dictionary={"master":65,"music":40,"effects":78,"ambience":55}
    check(panel.sliders.size()==4 and panel.values.size()==4,"exact four controls")
    check(_shown(panel,initial) and d.preferences()==initial,"actual migrated profile shown")
    var last_bottom: float=0.0
    for key in Prefs.FIELDS:
        var slider: HSlider=panel.sliders[key]
        var rect: Rect2=slider.get_global_rect()
        check(slider.min_value==0.0 and slider.max_value==100.0 and slider.step==1.0,"range "+key)
        check(rect.size.y>=44.0 and rect.size.x>=100.0 and rect.position.y>=last_bottom,"separate touch-size row "+key)
        check(rect.end.x<=640.0 and rect.end.y<=480.0,"visible fixture row "+key)
        last_bottom=rect.end.y
    check(panel.apply_button.get_global_rect().end.y<=480.0 and panel.preview_button.get_global_rect().end.y<=480.0,"apply and preview fit fixture")
    var original_v2: PackedByteArray=FileAccess.get_file_as_bytes(V2)
    var silent: Dictionary={"master":100,"music":0,"effects":0,"ambience":0}
    _draft(panel,silent)
    check(_shown(panel,silent) and d.preferences()==initial,"draft not applied")
    check(FileAccess.get_file_as_bytes(V2)==original_v2 and Mixer.level("effects")==78 and Mixer.level("ambience")==55,"draft does not save or alter live mix")
    panel.apply_button.pressed.emit()
    check(_shown(panel,silent) and d.preferences()==silent and panel.status.text=="Ajustes guardados.","four-level apply")
    check(Mixer.bus_muted(Mixer.SFX) and Mixer.bus_muted(Mixer.AMBIENCE),"independent bus mute from actual panel")
    var stopped_count: int=d.effects_started
    panel.preview_button.pressed.emit()
    check(d.effects_started==stopped_count and panel.status.text.contains("silenciados"),"preview respects committed mute")
    var committed: PackedByteArray=FileAccess.get_file_as_bytes(V2)
    var next: Dictionary={"master":100,"music":55,"effects":70,"ambience":35}
    _draft(panel,next)
    var blocked: String=ProjectSettings.globalize_path(V2+".tmp")
    check(DirAccess.make_dir_absolute(blocked)==OK,"obstruct profile save")
    panel.apply_button.pressed.emit()
    check(panel.status.text.contains("No se pudieron guardar") and _shown(panel,silent),"failed save restores all sliders and labels")
    check(d.preferences()==silent and FileAccess.get_file_as_bytes(V2)==committed and Mixer.bus_muted(Mixer.SFX) and Mixer.bus_muted(Mixer.AMBIENCE),"failed save preserves bytes and live state")
    check(DirAccess.remove_absolute(blocked)==OK,"unblock save")
    _draft(panel,next)
    panel.apply_button.pressed.emit()
    check(_shown(panel,next) and d.preferences()==next and Mixer.level("effects")==70 and Mixer.level("ambience")==35,"retry commits both groups")
    check(not Mixer.bus_muted(Mixer.SFX) and not Mixer.bus_muted(Mixer.AMBIENCE),"retry unmutes actual buses")
    panel.preview_button.pressed.emit()
    check(d.effects_started==stopped_count+1 and panel.status.text.contains("guardado"),"preview plays real saved UI cue")
    committed=FileAccess.get_file_as_bytes(V2)
    panel._restore_defaults()
    check(_shown(panel,Prefs.DEFAULTS) and d.preferences()==next and FileAccess.get_file_as_bytes(V2)==committed,"restore defaults is draft only")
    panel.reload()
    check(_shown(panel,next),"navigation restores committed controls")
    panel.queue_free()
    d.queue_free()
    await process_frame
    await process_frame
    await create_timer(0.35,true,false,true).timeout
    check(not is_instance_valid(panel) and not is_instance_valid(d),"previous panel and audio owner retired")
    d=_director()
    panel=_panel(host,d)
    await process_frame
    await process_frame
    check(d.profile_status=="existing" and _shown(panel,next) and d.preferences()==next,"recreated panel uses persisted profile")
    check(FileAccess.get_file_as_bytes(MUSIC)==original_music and FileAccess.get_file_as_bytes(Mixer.PATH)==original_sfx,"legacy files unchanged")
    check(FileAccess.get_file_as_bytes(V2)==committed,"recreated screen does not rewrite profile")
    panel.bind_audio(null)
    check(panel.apply_button.disabled and panel.preview_button.disabled,"detached panel cannot write")
    host.queue_free()
    d.queue_free()
    await process_frame
    await process_frame
    # Allow the audio server to retire stopped playback after node teardown.
    await create_timer(0.35,true,false,true).timeout
    check(not is_instance_valid(host) and not is_instance_valid(d),"all fixture owners retired")
    check(Mixer.managed_voice_count()==0,"no managed audio reservations after teardown")
    print("Unified audio panel: checks=%d failures=%d"%[checks,failures])
    quit(1 if failures else 0)
