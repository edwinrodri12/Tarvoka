extends RefCounted
# Desktop-only QA evidence for calibration of future actual Android captures.
# These screenshots are not physical-device proof and never enter the APK.
const SafeRect=preload("res://scripts/ui/MobileSafeRect.gd")

static func safe(root: Window) -> Rect2:
    return SafeRect.project(Rect2(0,0,2280,1080),Rect2(0,0,2280,1014),root.get_visible_rect())

static func require_dispatch_point(root: Window, point: Vector2) -> void:
    assert(root.get_visible_rect().has_point(point))
    if OS.get_environment("TARVOKA_QA_SAFE_MENU")=="1" or OS.get_environment("TARVOKA_QA_SAFE_HUD")=="1":
        # Eight physical pixels of clearance from the navigation bar.
        var inset: Rect2=safe(root).grow(-8.0/1.5)
        assert(inset.has_point(point),"Reference input overlaps Android system margin")

static func capture(root: Window, tag: String) -> void:
    var directory: String=OS.get_environment("TARVOKA_3D_CALIBRATION_DIR")
    if directory.is_empty():
        return
    assert(directory.is_absolute_path() and DirAccess.dir_exists_absolute(directory))
    assert(DisplayServer.get_name()!="headless")
    assert(tag.is_valid_filename())
    var path: String=directory.path_join(tag+".png")
    assert(not FileAccess.file_exists(path))
    await RenderingServer.frame_post_draw
    var image: Image=root.get_texture().get_image()
    assert(image!=null and not image.is_empty() and image.get_size()==Vector2i(1520,720))
    assert(image.save_png(path)==OK)
