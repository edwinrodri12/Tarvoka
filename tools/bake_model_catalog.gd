extends SceneTree

const Catalog = preload("res://scripts/ui/ModelCatalog3D.gd")

func _initialize() -> void:
    call_deferred("_bake")

func _bake() -> void:
    var viewport := SubViewport.new()
    viewport.size = Vector2i.ONE*Catalog.CELL*2
    viewport.transparent_bg = true
    viewport.own_world_3d = true
    viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
    root.add_child(viewport)
    var camera := Catalog.light_world(viewport)
    var ids := Catalog.IDS
    assert(ids.size()==43)
    var partial := "--variants" in OS.get_cmdline_user_args()
    for faction in range(0 if partial else -1,8):
        ids = Catalog.SITES if faction == -1 else Catalog.IDS
        var sheet := Image.create(Catalog.CELL*Catalog.COLUMNS,Catalog.CELL*ceili(float(ids.size())/Catalog.COLUMNS),false,Image.FORMAT_RGBA8)
        var path := "res://assets/catalog/faction_%d.png"%faction
        if partial:
            # Leave existing approved renders outside the changed roles intact.
            var original := Image.load_from_file(ProjectSettings.globalize_path(path))
            assert(original!=null and original.get_size()==sheet.get_size(),path)
            original.convert(Image.FORMAT_RGBA8)
            sheet = original
        for i in range(ids.size()):
            var key: String = ids[i]
            if partial and key not in Catalog.Terrain.Variants.ROLES:
                continue
            var model := Catalog.build(key,faction)
            assert(model != null and not model.get_meta("tarvoka_missing_site_model",false),key)
            viewport.add_child(model)
            # Show the equipment end (local -Z) of the commissioned variants.
            var angle := -137.0 if key in Catalog.Terrain.Variants.ROLES else 42.0
            Catalog.frame(camera,model,deg_to_rad(angle))
            viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
            await RenderingServer.frame_post_draw
            var image := viewport.get_texture().get_image()
            image.resize(Catalog.CELL,Catalog.CELL,Image.INTERPOLATE_LANCZOS)
            image.convert(Image.FORMAT_RGBA8)
            var used := image.get_used_rect()
            print("RENDER ",faction," ",key," ",used)
            assert(used.get_area()>256 and used.size.x<Catalog.CELL and used.size.y<Catalog.CELL,key)
            var offset := Vector2i(i%Catalog.COLUMNS,i/Catalog.COLUMNS)*Catalog.CELL
            sheet.blit_rect(image,Rect2i(Vector2i.ZERO,image.get_size()),offset)
            model.free()
        var status := sheet.save_png(path)
        assert(status==OK,path)
    viewport.free()
    Catalog.Terrain.TemplateCache.clear()
    print("PASS catalog renders: ",Catalog.Terrain.Variants.ROLES.size() if partial else ids.size()," entries x 8 factions")
    quit()
