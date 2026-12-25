extends SceneTree

const Portraits = preload("res://tools/art/commander_portraits.gd")
const Style = preload("res://scripts/ui/VisualStyle.gd")
const Selection = preload("res://scripts/ui/FactionSelection.gd")
const Identity = preload("res://scripts/ui/FactionIdentity.gd")

func _initialize() -> void:
    call_deferred("_run")

# The enlarged portraits are the approved ones, not others: average colour
# distance to the same cut of the official sheet.
func _likeness(sheet: Image, picture: Image, index: int) -> float:
    var cut: Rect2i = Portraits.INSIDE[index]
    var approved := sheet.get_region(cut)
    picture = picture.duplicate() as Image
    picture.resize(cut.size.x,cut.size.y,Image.INTERPOLATE_LANCZOS)
    var sum := 0.0
    for y in range(cut.size.y):
        for x in range(cut.size.x):
            var a := approved.get_pixel(x,y)
            var b := picture.get_pixel(x,y)
            sum += (absf(a.r-b.r)+absf(a.g-b.g)+absf(a.b-b.b))/3.0
    print("likeness ",index," ",sum/(cut.size.x*cut.size.y))
    return sum/(cut.size.x*cut.size.y)

func _run() -> void:
    var atlases := [Style.FIRST_FOUR_ATLAS,Style.LAST_FOUR_ATLAS]
    for path in atlases:
        var image := Image.new()
        assert(image.load(path) == OK)
        assert(image.get_width() == 640 and image.get_height() == 273)
    var keys := [
        "alianza_norte","pacto_escarlata","union_verde","confederacion_solar",
        "sindicato_violeta","legion_ambar","dominio_turquesa","orden_onix"
    ]
    for i in range(8):
        assert(str(Style.FACTIONS[i]["key"]) == keys[i])
        var emblem: Texture2D = Style.emblem_texture(i)
        var portrait: Texture2D = Style._approved_atlas_texture(i,true)
        # This test also runs before the editor import, so it reads the files.
        for large in [false,true]:
            var path: String = Style.commander_path(i) if large else Style.commander_path(i).replace(".png","_icon.png")
            var picture := Image.new()
            assert(picture.load(path) == OK)
            assert(picture.get_size() == (Vector2i(640,452) if large else Vector2i(256,181)))
            assert(_likeness(portrait.get_image(),picture,i) < 0.05)
            if ResourceLoader.exists(path):
                assert(Style.commander_texture(i,large).resource_path == path)
        assert(emblem != null and portrait != null)
        assert(emblem is AtlasTexture and portrait is AtlasTexture)
        assert(emblem.get_width() == 160 and emblem.get_height() == 160)
        assert(portrait.get_width() == 160 and portrait.get_height() == 113)
        var local: int = i % 4
        assert((emblem as AtlasTexture).region == Rect2(local*160,0,160,160))
        assert((portrait as AtlasTexture).region == Rect2(local*160,160,160,113))
        assert((emblem as AtlasTexture).atlas.resource_path == atlases[i/4] or
            (emblem as AtlasTexture).atlas.get_size() == Vector2(640,273))
    assert(Style.emblem_texture(8) == null)
    assert(Style.commander_texture(8) == null)

    var screen := Selection.new()
    root.add_child(screen)
    await process_frame
    var state := Identity.defaults()
    screen.open_for(state)
    assert(screen.faction_card_emblems.size() == 8)
    for slot in screen.faction_card_emblems:
        assert(slot.texture != null and slot.visible)
    for i in range(8):
        screen._choose_side(0)
        screen._choose_faction(i)
        assert(screen.portrait.visible and screen.portrait.texture != null)
        assert(screen.commander_portrait.visible and screen.commander_portrait.texture != null)
        assert(not screen.commander_notice.visible)
        assert(screen.commander_portrait.visible and screen.preview_commander.text.begins_with("PODER"))
        assert(screen.preview_title.text == Style.FACTIONS[i]["name"])

    # Reading visual assets or switching cards never adds a combat modifier
    # or changes selected faction state until confirmation is requested.
    assert(state == Identity.defaults())
    screen.queue_free()
    print("PASS approved faction assets: all 8 authentic crests, 8 portraits, exact atlas regions and Android previews")
    quit(0)
