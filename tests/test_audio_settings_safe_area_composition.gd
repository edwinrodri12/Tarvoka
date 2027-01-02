extends SceneTree
# Scoped composition test: actual audio Main + exact reconciled Settings
# screen + MenuSafeLayout. Not the full M06/audio integration or Android input.
const Profile=preload("res://tests/helpers/ExternalQaProfile.gd")
const Prefs=preload("res://scripts/audio/AudioPreferencesV2.gd")
const Safe=preload("res://scripts/ui/MenuSafeLayout.gd")
const CANVAS=Vector2i(1520,720)

func _initialize() -> void:
    call_deferred("_run")

func settle() -> void:
    for i in range(10):
        await process_frame

func protected() -> Dictionary:
    var out: Dictionary={}
    for base in [Prefs.LEGACY_AUDIO,Prefs.LEGACY_SFX,"user://tarvoka_display_preferences_v1.cfg","user://tarvoka_autosave_v1.json","user://tarvoka_battle_v1.json"]:
        for suffix in ["",".bak",".tmp"]:
            var path: String=base+suffix
            out[path]=FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else null
    return out

func reach(control: Control,scroll: ScrollContainer,safe: Rect2,label: String) -> void:
    assert(control.is_visible_in_tree())
    scroll.ensure_control_visible(control)
    await settle()
    var bounds: Rect2=control.get_global_rect()
    assert(bounds.size.x>=20 and bounds.size.y>=44,"Small audio target: "+label+" "+str(bounds))
    assert(safe.grow(0.05).encloses(bounds),"Audio target outside safe bounds: "+label)
    assert(scroll.get_global_rect().grow(0.05).encloses(bounds),"Audio target clipped: "+label)
    print("AUDIO REACH ",label," rect=",bounds," scroll=",scroll.scroll_vertical)

func _run() -> void:
    create_timer(90.0).timeout.connect(func(): quit(1))
    assert(Profile.begin([Prefs.PATH,Prefs.LEGACY_AUDIO,Prefs.LEGACY_SFX,"user://tarvoka_display_preferences_v1.cfg","user://tarvoka_autosave_v1.json","user://tarvoka_battle_v1.json"]))
    root.content_scale_size=CANVAS
    root.size=CANVAS
    assert(change_scene_to_file("res://scenes/Main.tscn")==OK)
    await settle()
    var main: Control=current_scene as Control
    var director: Node=main.get_node("AudioBridge").director
    assert(director.preferences()==Prefs.DEFAULTS)
    main.board.autosave_enabled=false
    main.board.ai_enabled=false
    main._show_home_menu()
    await settle()
    var before: Dictionary=protected()
    var state: Dictionary=main.board.state.duplicate(true)
    var pending: Dictionary=main.board.pending_order.duplicate(true)
    main.home_menu.primary_buttons["Ajustes"].pressed.emit()
    await settle()
    var settings: Control=main.home_settings_menu
    settings.category_buttons[4].pressed.emit()
    await settle()
    var panel: Control=settings.audio_panel
    var scroll: ScrollContainer=settings.primary.get_parent() as ScrollContainer
    assert(panel.is_visible_in_tree() and not settings.sound_panel.visible and scroll!=null)
    var original: StyleBox=settings.get_theme_stylebox("panel")
    var initial: Rect2=scroll.get_global_rect()
    var draft: Dictionary={"master":42,"music":17,"effects":80,"ambience":35}
    for key in Prefs.FIELDS:
        panel.sliders[key].value=draft[key]
    assert(panel._draft()==draft and director.preferences()==Prefs.DEFAULTS and not FileAccess.file_exists(Prefs.PATH))
    # Saved by itself shortly after the last slider moves; no button to press.
    assert(not panel.apply_button.is_visible_in_tree())
    await create_timer(0.4).timeout
    assert(director.preferences()==draft and Prefs.open_or_migrate()["values"]==draft)
    var count:=0
    # Four samples are synthetic logical rectangles, not Android measurements.
    for safe in [Rect2(0,0,1520,676),Rect2(40,16,1460,660),Rect2(40,16,1460,500),Rect2(0,0,1520,676)]:
        assert(Safe.apply(settings,safe))
        await settle()
        assert(settings.get_global_rect().is_equal_approx(Rect2(Vector2.ZERO,Vector2(CANVAS))))
        assert(Safe.extent(settings)==safe.size)
        assert(settings.compact_landscape==(safe.size.y<=560))
        assert(safe.grow(0.05).encloses(settings.category_buttons[4].get_global_rect()) and safe.grow(0.05).encloses(settings.back_button.get_global_rect()))
        assert(safe.grow(0.05).encloses(scroll.get_global_rect()))
        scroll.scroll_vertical=0
        await settle()
        for key in Prefs.FIELDS:
            var slider: HSlider=panel.sliders[key]
            assert(slider.editable and slider.min_value==0 and slider.max_value==100 and slider.step==1)
            await reach(slider,scroll,safe,key)
            var label: Label=panel.values[key]
            assert(label.text=="%d%%"%draft[key] and scroll.get_global_rect().grow(0.05).encloses(label.get_global_rect()))
            count+=1
        await reach(panel.preview_button,scroll,safe,"preview")
        var restore: Button=null
        for child in panel.get_children():
            if child is Button and child.text=="RESTABLECER":
                restore=child
        assert(restore!=null)
        await reach(restore,scroll,safe,"restore")
        count+=2
        assert(panel._draft()==draft and director.preferences()==draft)
        assert(protected()==before and main.board.state==state and main.board.pending_order==pending)
    assert(count==24)
    # Restoring saves at once, and leaving the tab saves what was still pending.
    panel._restore_defaults()
    assert(panel._draft()==Prefs.DEFAULTS and director.preferences()==Prefs.DEFAULTS)
    for key in Prefs.FIELDS:
        panel.sliders[key].value=draft[key]
    settings.category_buttons[0].pressed.emit()
    settings.category_buttons[4].pressed.emit()
    await settle()
    assert(panel._draft()==draft)
    assert(director.preferences()==draft and Prefs.open_or_migrate()["values"]==draft)
    var saved: PackedByteArray=FileAccess.get_file_as_bytes(Prefs.PATH)
    assert(not saved.is_empty())
    # A blocked temporary save must revert the draft, not change saved values.
    var blocked: String=ProjectSettings.globalize_path(Prefs.PATH+".tmp")
    assert(DirAccess.make_dir_absolute(blocked)==OK)
    panel.sliders["master"].value=0
    panel.apply_button.pressed.emit()
    assert(panel._draft()==draft and panel.status.text.contains("No se pudieron guardar"))
    assert(director.preferences()==draft and FileAccess.get_file_as_bytes(Prefs.PATH)==saved)
    assert(DirAccess.remove_absolute(blocked)==OK)
    Safe.clear(settings)
    await settle()
    assert(settings.get_theme_stylebox("panel")==original and scroll.get_global_rect().is_equal_approx(initial))
    assert(protected()==before and main.board.state==state and main.board.pending_order==pending)
    settings.close_requested.emit()
    await settle()
    main.home_menu.primary_buttons["Ajustes"].pressed.emit()
    await settle()
    settings.category_buttons[4].pressed.emit()
    await settle()
    assert(panel._draft()==draft and FileAccess.get_file_as_bytes(Prefs.PATH)==saved)
    main.queue_free()
    await settle()
    assert(Profile.finish())
    print("PASS 24 audio controls across four safe samples; saved by themselves and on leaving, failed save rollback and unchanged battle")
    quit(0)
