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
    studio.queue_free()
    await process_frame
    print("PASS restored studio inheritance: real adapter, viewport, camera, selectors and native model")
    quit(0)
