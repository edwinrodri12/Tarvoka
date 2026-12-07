extends SceneTree

# Verify the real exported APK, not only the project's path or a template
# filename. Godot 4.3 Android's exporter resizes the main and fallback
# adaptive foreground using Lanczos, then encodes lossless PNG.
const SOURCE = "res://assets/branding/tarvoka_emblem_fictional_planet_512.webp"
const PACKAGE = "res://build/TARVOKA-debug.apk"
const DENSITIES = [
    ["mipmap-xxxhdpi-v4",192,432],
    ["mipmap-xxhdpi-v4",144,324],
    ["mipmap-xhdpi-v4",96,216],
    ["mipmap-hdpi-v4",72,162],
    ["mipmap-mdpi-v4",48,108],
    ["mipmap",192,432]
]

func _initialize()->void:
    call_deferred("_run")

func _matches(archive:ZIPReader,path:String,dimension:int,source:Image)->bool:
    if not archive.get_files().has(path):
        push_error("Missing APK launcher raster: "+path)
        return false
    var actual:=Image.new()
    if actual.load_png_from_buffer(archive.read_file(path))!=OK or actual.is_empty():
        push_error("Invalid APK launcher PNG: "+path)
        return false
    if actual.get_size()!=Vector2i(dimension,dimension):
        push_error("Incorrect APK launcher dimensions: "+path)
        return false
    var expected:Image=source.duplicate()
    expected.resize(dimension,dimension,Image.INTERPOLATE_LANCZOS)
    expected.convert(Image.FORMAT_RGBA8)
    actual.convert(Image.FORMAT_RGBA8)
    if actual.get_data()!=expected.get_data():
        push_error("APK launcher pixels differ from approved internal emblem: "+path)
        return false
    return true

func _run()->void:
    if ProjectSettings.get_setting("application/config/icon","")!=SOURCE:
        push_error("Interim debug launcher source is missing or changed")
        quit(1)
        return
    # This is an editor/CI test of original source bytes, not a runtime
    # texture loader. Decode explicitly to mirror the exporter without
    # emitting the exported-resource warning from Image.load(res://...).
    var raw:PackedByteArray=FileAccess.get_file_as_bytes(SOURCE)
    var source:=Image.new()
    if raw.is_empty() or source.load_webp_from_buffer(raw)!=OK or source.is_empty() or source.get_size()!=Vector2i(512,512):
        push_error("Approved 512px source is unavailable")
        quit(1)
        return
    var archive:=ZIPReader.new()
    if archive.open(ProjectSettings.globalize_path(PACKAGE))!=OK:
        push_error("Cannot read actual debug APK")
        quit(1)
        return
    var checked:=0
    for entry in DENSITIES:
        var prefix:String="res/"+str(entry[0])+"/"
        if not _matches(archive,prefix+"icon.png",int(entry[1]),source) or not _matches(archive,prefix+"icon_foreground.png",int(entry[2]),source):
            archive.close()
            quit(1)
            return
        checked+=2
    archive.close()
    if checked!=12:
        push_error("Incomplete density coverage")
        quit(1)
        return
    print("PASS Android debug launcher: 12 packaged PNGs, six densities and exact approved-emblem pixels")
    quit(0)
