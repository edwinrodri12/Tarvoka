extends SceneTree

const Atlas = preload("res://scripts/ui/UnitSpriteAtlas.gd")
const HEADER := "<svg xmlns='http://www.w3.org/2000/svg' width='96' height='96' viewBox='0 0 96 96'>"
const MARK := "<g transform='translate(48 46) scale(0.7)'>"
const END := "</g></svg>"

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool, message: String) -> bool:
    if not ok:
        push_error(message)
        quit(1)
    return ok

func _run() -> void:
    var atlas: Image = Atlas.image_copy()
    if not check(atlas != null and atlas.get_size() == Vector2i(768,1536), "Atlas dimensions"):
        return
    var total := 0
    var visible := 0
    for role: String in Atlas.role_order():
        for pose: String in Atlas.POSES:
            var svg: String = Atlas.svg_source(role,pose)
            var start: int = svg.rfind(MARK)
            if not check(start >= 0 and svg.ends_with(END), "Missing bounded overlay: " + role + "/" + pose):
                return
            var fragment: String = svg.substr(start + MARK.length(),svg.length() - start - MARK.length() - END.length())
            var effect := Image.new()
            var effect_status: int = effect.load_svg_from_string(HEADER + MARK + fragment + END)
            if not check(effect_status == OK and effect.get_size() == Vector2i(96,96), "Overlay raster: " + role + "/" + pose):
                return
            var box: Rect2i = effect.get_used_rect()
            if pose == "idle":
                if not check(fragment.is_empty() and not box.has_area(), "Idle must not contain effect: " + role):
                    return
            else:
                if not check(not fragment.is_empty() and box.has_area() and Rect2i(2,2,92,92).encloses(box), "Effect outside guarded cell: " + role + "/" + pose):
                    return
                visible += 1
            var full := Image.new()
            var base := Image.new()
            if not check(full.load_svg_from_string(svg) == OK and base.load_svg_from_string(svg.substr(0,start) + "</svg>") == OK, "Full and base raster: " + role + "/" + pose):
                return
            full.convert(Image.FORMAT_RGBA8)
            base.convert(Image.FORMAT_RGBA8)
            if not check((full.get_data() == base.get_data()) == (pose == "idle"), "Effect has no composited impact: " + role + "/" + pose):
                return
            var cell: Image = atlas.get_region(Atlas.region(role,pose))
            if not check(cell.get_data() == full.get_data(), "Exported atlas cell mismatch: " + role + "/" + pose):
                return
            total += 1
    if not check(total == 128 and visible == 96, "Unexpected atlas roster"):
        return
    print("PASS 128 atlas cells preserve exact source raster and 96 visible bounded pose overlays")
    quit(0)
