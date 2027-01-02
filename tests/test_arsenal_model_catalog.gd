extends SceneTree

const Home = preload("res://scripts/ui/ArsenalHomeScreen.gd")
const Catalog = preload("res://scripts/ui/ModelCatalog3D.gd")

func _initialize() -> void:
    call_deferred("_run")

func _capture(key: String) -> void:
    if DisplayServer.get_name()=="headless":
        return
    await RenderingServer.frame_post_draw
    var folder := ProjectSettings.globalize_path("res://build/qa")
    DirAccess.make_dir_recursive_absolute(folder)
    assert(root.get_texture().get_image().save_png(folder.path_join("arsenal-"+key+".png"))==OK)

func _run() -> void:
    var gallery := Home.new()
    root.add_child(gallery)
    gallery.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    await process_frame
    assert(gallery.find_children("*","SubViewport",true,false).is_empty())
    assert(gallery.role_icons.size()==40)
    for faction in range(-1,8):
        var tint := Color.WHITE if faction<0 else Catalog.Style.faction_color(faction)
        var keys := Catalog.SITES if faction<0 else Catalog.IDS
        var sheet: Texture2D
        for key in keys:
            var texture := Catalog.thumbnail(key,tint)
            assert(texture!=null and texture==Catalog.thumbnail(key,tint))
            assert(texture.get_size()==Vector2(128,128))
            assert(Rect2(Vector2.ZERO,texture.atlas.get_size()).encloses(texture.region))
            if not sheet:
                sheet = texture.atlas
            assert(texture.atlas == sheet)
    assert(Catalog.thumbnail("tank",Color.WHITE)==null)
    gallery.open_for()
    var preview: Control = gallery.unit_preview
    for key in ["tank","fighter","corvette","frigate","landing_ship","usv","city","armor_plant","shipyard"]:
        if key in Catalog.SITES:
            gallery._choose_category(3)
            gallery._select_site(key)
        else:
            gallery._choose_category(gallery._role_category(key))
            gallery._select_role(key)
        await process_frame
        await process_frame
        assert(gallery.find_children("*","SubViewport",true,false).size()==1)
        assert(preview.role==key and is_instance_valid(preview._model))
        assert(preview._camera.size>0.01)
        if key in ["tank","fighter","armor_plant"]:
            await _capture(key)
        if key not in Catalog.SITES:
            for pose in [1,2,3,0]:
                gallery.pose_picker.select(pose)
                gallery._select_pose(pose)
                await process_frame
                if pose in [1,2]:
                    assert(preview.is_processing())
                    for i in range(22):
                        preview._process(0.08)
                assert(not preview.is_processing())
    var drag := InputEventMouseMotion.new()
    drag.button_mask = MOUSE_BUTTON_MASK_LEFT
    drag.relative = Vector2(20,0)
    var before: float = preview._yaw
    preview._gui_input(drag)
    assert(preview._yaw!=before)
    gallery.hide()
    await process_frame
    assert(gallery.find_children("*","SubViewport",true,false).is_empty())
    gallery.queue_free()
    await process_frame
    print("PASS Arsenal: 312 shared thumbnails, 7 neutral sites, single viewport, animations, rotation, teardown")
    quit()
