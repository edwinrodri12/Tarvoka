extends SceneTree
# Coordinates from the real Settings controls of the exact APK source.
# This test is never included in the playable Android package.
const Profile=preload("res://tests/helpers/ExternalQaProfile.gd")
const Prefs=preload("res://scripts/audio/AudioPreferencesV2.gd")
const CANVAS=Vector2i(1520,720)
const SafeRect=preload("res://scripts/ui/MobileSafeRect.gd")
var safe_region: Rect2

func _initialize() -> void:
    call_deferred("_run")

func _settle() -> void:
    for i in range(8):
        await process_frame
    await create_timer(0.45).timeout

func _rect(control: Control) -> Array:
    assert(is_instance_valid(control) and control.is_visible_in_tree())
    var viewport: Rect2=root.get_visible_rect()
    var bounds: Rect2=control.get_global_rect()
    assert(viewport.encloses(bounds) and safe_region.grow(0.001).encloses(bounds) and bounds.size.x>0 and bounds.size.y>0)
    var a: Vector2=(bounds.position-viewport.position)/viewport.size
    var b: Vector2=(bounds.end-viewport.position)/viewport.size
    return [a.x,a.y,b.x,b.y]

func _run() -> void:
    assert(Profile.begin([Prefs.PATH,Prefs.LEGACY_AUDIO,Prefs.LEGACY_SFX,"user://tarvoka_display_preferences_v1.cfg","user://tarvoka_autosave_v1.json","user://tarvoka_battle_v1.json"]))
    var target: String=OS.get_environment("TARVOKA_SOUND_REFERENCE")
    assert(target.is_absolute_path() and not FileAccess.file_exists(target))
    root.content_scale_size=CANVAS
    root.size=CANVAS
    var screen: Control=load("res://scenes/Main.tscn").instantiate()
    root.add_child(screen)
    current_scene=screen
    await _settle()
    assert(screen.get_node("AudioBridge").director.profile_status=="defaults")
    screen._set_compact_hud(true)
    screen._show_home_menu()
    await _settle()
    assert(root.get_visible_rect().size.is_equal_approx(Vector2(CANVAS)))
    safe_region=SafeRect.project(Rect2(0,0,2280,1080),Rect2(0,0,2280,1014),root.get_visible_rect())
    assert(safe_region.is_equal_approx(Rect2(0,0,1520,676)))
    assert(screen.apply_safe_menu_viewport_rect(safe_region))
    await _settle()
    var rects: Dictionary={"settings":_rect(screen.home_menu.primary_buttons["Ajustes"])}
    screen.home_menu.primary_buttons["Ajustes"].pressed.emit()
    await _settle()
    var settings: Control=screen.home_settings_menu
    assert(settings.is_visible_in_tree() and settings.category_buttons.size()==5)
    rects["sound"]=_rect(settings.category_buttons[4])
    rects["back"]=_rect(settings.back_button)
    settings.category_buttons[4].pressed.emit()
    await _settle()
    var panel: Control=settings.audio_panel
    assert(panel.is_visible_in_tree() and not settings.sound_panel.visible and settings.category_index==4)
    var primary_bounds: Rect2=settings.primary_panel.get_global_rect()
    var scroll: ScrollContainer=settings.primary.get_parent() as ScrollContainer
    assert(scroll!=null and scroll.scroll_vertical==0 and safe_region.grow(0.001).encloses(scroll.get_global_rect()))
    var clip: Rect2=scroll.get_global_rect()
    for key in Prefs.FIELDS:
        var slider: HSlider=panel.sliders[key]
        var label: Label=panel.values[key]
        assert(slider.min_value==0 and slider.max_value==100 and slider.step==1)
        assert(slider.value==Prefs.DEFAULTS[key] and label.text=="%d%%"%int(slider.value) and slider.size.y>=44)
        assert(primary_bounds.encloses(slider.get_global_rect()) and primary_bounds.encloses(label.get_global_rect()))
        assert(clip.grow(0.001).encloses(slider.get_global_rect()) and clip.grow(0.001).encloses(label.get_global_rect()))
        rects[key+"_slider"]=_rect(slider)
        rects[key+"_label"]=_rect(label)
    assert(primary_bounds.encloses(panel.apply_button.get_global_rect()) and clip.grow(0.001).encloses(panel.apply_button.get_global_rect()) and scroll.scroll_vertical==0)
    # Check actual pixel dimensions before normalized JSON serialization.
    assert(panel.apply_button.size.x>=20 and panel.apply_button.size.y>=44,
        "Actual Apply is smaller than the 20x44 minimum: %s" % panel.apply_button.size)
    print("Native Apply actual size: ",panel.apply_button.size)
    rects["apply"]=_rect(panel.apply_button)
    for path in [Prefs.PATH,Prefs.LEGACY_AUDIO,Prefs.LEGACY_SFX]:
        assert(not FileAccess.file_exists(path))
    var output:=FileAccess.open(target,FileAccess.WRITE)
    assert(output!=null)
    output.store_string(JSON.stringify({"schema":3,"canvas":[1520,720],"physical":[2280,1080],"physical_safe":[0,0,2280,1014],"logical_safe":[0,0,1520,676],"rects":rects}))
    output.close()
    screen.queue_free()
    await _settle()
    assert(not is_instance_valid(screen))
    assert(Profile.finish())
    print("PASS native API36 safe audio reference: four sliders and apply visible without scroll, untouched defaults")
    quit(0)
