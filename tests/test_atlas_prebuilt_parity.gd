extends SceneTree
# Run after the exporter and editor import. Unlike the source raster test,
# this requires the actual prebuilt ResourceLoader path and every frame.
const Atlas = preload("res://scripts/ui/UnitSpriteAtlas.gd")

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool,message: String) -> bool:
    if not ok:
        push_error(message)
        quit(1)
    return ok

func _run() -> void:
    if not check(ResourceLoader.exists(Atlas.PREBUILT,"Texture2D"),"Prebuilt atlas import required"):
        return
    var loaded: Texture2D=ResourceLoader.load(Atlas.PREBUILT) as Texture2D
    if not check(loaded!=null and loaded.get_size()==Vector2(Atlas.dimension()),"Prebuilt atlas dimensions"):
        return
    var selected: Texture2D=Atlas.atlas_texture()
    if not check(selected==loaded,"Atlas must use imported prebuilt texture, not fallback"):
        return
    var expected: Image=Atlas.image_copy()
    var actual: Image=selected.get_image()
    if not check(actual!=null and not actual.is_empty() and expected!=null,"Prebuilt atlas image required"):
        return
    actual.convert(Image.FORMAT_RGBA8)
    expected.convert(Image.FORMAT_RGBA8)
    # Prove the generated file independently of editor import. The importer
    # may fill RGB at transparent borders to prevent filtering halos.
    var raw: Image=Image.load_from_file(Atlas.PREBUILT)
    if not check(raw!=null and not raw.is_empty(),"Raw generated atlas required"):
        return
    raw.convert(Image.FORMAT_RGBA8)
    if not check(raw.get_size()==expected.get_size() and raw.get_data()==expected.get_data(),"Prebuilt atlas pixels differ from source raster (raw PNG)"):
        return
    var config:=ConfigFile.new()
    if not check(config.load(Atlas.PREBUILT+".import")==OK,"Atlas import settings required"):
        return
    var alpha_border: Variant=config.get_value("params","process/fix_alpha_border",null)
    if not check(alpha_border is bool,"Explicit atlas alpha border setting required"):
        return
    # No tolerance or masking: model only the declared Godot import transform.
    # Any other transformation or stale imported texture must fail byte parity.
    if alpha_border:
        expected.fix_alpha_edges()
    print("ATLAS import alpha_border=%s raw=%s expected=%s imported=%s" % [str(alpha_border),raw.get_data().hex_encode().substr(0,32),str(expected.get_size()),str(actual.get_size())])
    if not check(actual.get_size()==expected.get_size() and actual.get_data()==expected.get_data(),"Prebuilt atlas pixels differ from source raster (configured import)"):
        return
    var file:=FileAccess.open("res://assets/generated/tarvoka_units_32x4.json",FileAccess.READ)
    if not check(file!=null,"Atlas manifest required"):
        return
    var manifest: Variant=JSON.parse_string(file.get_as_text())
    file.close()
    if not check(manifest is Dictionary and manifest.get("schema")==1 and manifest.get("size")==[768,1536] and manifest.get("cell_px")==96 and manifest.get("columns")==8 and manifest.get("poses")==Atlas.POSES,"Atlas manifest metadata"):
        return
    var frames: Variant=manifest.get("frames")
    if not check(frames is Dictionary and frames.size()==128,"Atlas manifest frame count"):
        return
    var seen: Dictionary={}
    for role in Atlas.role_order():
        for pose in Atlas.POSES:
            var region: Rect2i=Atlas.region(role,pose)
            var key: String=role+"/"+pose
            var frame: AtlasTexture=Atlas.frame_texture(role,pose) as AtlasTexture
            if not check(frame!=null and frame.atlas==loaded and frame.region==Rect2(region) and frame.filter_clip and frame==Atlas.frame_texture(role,pose),"Imported frame routing: "+key):
                return
            if not check(frames.get(key)==[region.position.x,region.position.y,region.size.x,region.size.y] and not seen.has(region.position),"Imported frame manifest: "+key):
                return
            seen[region.position]=true
            if not check(actual.get_region(region).get_data()==expected.get_region(region).get_data(),"Imported frame pixels: "+key):
                return
    if not check(seen.size()==128 and Atlas.frame_texture("invalid","idle")==null and Atlas.frame_texture("line","invalid")==null,"Atlas frame coverage and invalid roles"):
        return
    print("PASS raw atlas and configured import match all 128 source frames and manifest regions exactly")
    quit(0)
