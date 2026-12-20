extends SceneTree

const Flash = preload("res://scripts/ui/CommanderFlash.gd")
const Powers = preload("res://scripts/core/CommanderPowers.gd")
const Style = preload("res://scripts/ui/VisualStyle.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var parent := Control.new()
    root.add_child(parent)
    Flash.present(parent, "invalid", "", "")
    assert(parent.get_child_count() == 0)
    for index in range(Style.FACTIONS.size()):
        var key: String = Style.FACTIONS[index].key
        Flash.present(parent, key, "Orden inicial", "Primera orden")
        var profile: Array = Powers.POWERS[key]
        Flash.present(parent, key, profile[0], profile[1], true)
        assert(parent.get_child_count() == 1)
        var flash = parent.get_node("CommanderFlash")
        for i in range(4):
            await process_frame
        assert(flash.offset == Vector2.ZERO and flash.card.modulate.a == 1)
        assert(flash.portrait.texture != null and flash.crest.texture != null)
        assert(flash.heading.text.contains(str(Style.FACTIONS[index].name).to_upper()))
        assert(flash.power.text == profile[0].to_upper() and flash.effect.text == profile[1])
        assert(root.get_visible_rect().encloses(flash.card.get_global_rect()))
        assert(flash.card.get_theme_stylebox("panel").border_color == Style.faction_color(index))
        assert(flash.effect.get_visible_line_count() == flash.effect.get_line_count())
        assert(flash.effect.get_global_rect().end.x <= flash.crest.global_position.x)
        for control in flash.find_children("*", "Control", true, false):
            assert(control.mouse_filter == Control.MOUSE_FILTER_IGNORE)
        if OS.has_environment("TARVOKA_FLASH_CAPTURE") and DisplayServer.get_name() != "headless":
            await RenderingServer.frame_post_draw
            assert(root.get_texture().get_image().save_png(OS.get_environment("TARVOKA_FLASH_CAPTURE").path_join(key + ".png")) == OK)
    Flash.present(parent, "alianza_norte", "Nueva orden", "Activada")
    assert(parent.get_child(0).offset.x < 0)
    await create_timer(0.5).timeout
    assert(parent.get_child(0).offset == Vector2.ZERO)
    await create_timer(3.0).timeout
    assert(parent.get_child_count() == 0)
    var mobile := SubViewport.new()
    parent.add_child(mobile)
    mobile.size = Vector2i(640, 360)
    Flash.present(mobile, "confederacion_solar", "Contraataque", "Restaura la resistencia de los aliados cercanos.", true)
    for extent in [Vector2i(640, 360), Vector2i(360, 640), Vector2i(1024, 576)]:
        mobile.size = extent
        for frame in range(5):
            await process_frame
        var banner = mobile.get_node("CommanderFlash")
        assert(mobile.get_visible_rect().encloses(banner.card.get_global_rect()))
        assert(banner.effect.get_visible_line_count() == banner.effect.get_line_count())
        assert(banner.portrait.visible == (extent.x >= 640))
    parent.queue_free()
    print("PASS commander activation artwork, layout, replacement, motion and teardown")
    quit()
