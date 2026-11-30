extends SceneTree

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    # The actual studio adapter must compile against the recovered source;
    # a stub or a plain Node would not pass this inheritance check.
    var unit_base: Script = load("res://scripts/ui/UnitArtStudioWeb.gd")
    var combined: Script = load("res://scripts/ui/CombinedArtStudioWeb.gd")
    var adapter: Script = load("res://scripts/ui/BastionStudioAdapter.gd")
    assert(unit_base != null and unit_base.can_instantiate())
    assert(combined != null and combined.can_instantiate())
    assert(adapter != null and adapter.can_instantiate())
    assert(combined.get_base_script() == unit_base)
    assert(adapter.get_base_script() == combined)
    var studio = adapter.new()
    assert(studio is Control)
    root.add_child(studio)
    await process_frame
    await process_frame
    assert(studio.camera != null and studio.preview != null and studio.model_root != null)
    assert(studio.role_picker != null and studio.category_picker != null)
    assert(studio.role_picker.item_count > 0)
    assert(studio.model_root.get_child_count() > 0)
    if DisplayServer.get_name() != "headless":
        studio.preview.render_target_update_mode = SubViewport.UPDATE_ALWAYS
        await RenderingServer.frame_post_draw
        await RenderingServer.frame_post_draw
        var frame: Image = studio.preview.get_texture().get_image()
        assert(frame != null and not frame.is_empty())
        assert(frame.get_width() >= 64 and frame.get_height() >= 64)
        var colors: Dictionary = {}
        for y in range(0,frame.get_height(),maxi(1,frame.get_height()/32)):
            for x in range(0,frame.get_width(),maxi(1,frame.get_width()/32)):
                var color: Color = frame.get_pixel(x,y)
                colors[Color8(int(color.r*31),int(color.g*31),int(color.b*31))] = true
        assert(colors.size() >= 8,"Native preview must contain rendered geometry, not just a flat clear color")
        var output: String = OS.get_environment("TARVOKA_STUDIO_FRAME")
        if not output.is_empty():
            assert(frame.save_png(output) == OK)
        print("PASS restored studio OpenGL rendered preview: %dx%d, %d quantized colors" % [frame.get_width(),frame.get_height(),colors.size()])
    studio.queue_free()
    await process_frame
    print("PASS restored studio inheritance: real adapter, viewport, camera, selectors and native model")
    quit(0)
