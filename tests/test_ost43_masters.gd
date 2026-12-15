extends SceneTree
const Catalog=preload("res://scripts/audio/SoundtrackCatalog.gd")
const Director=preload("res://scripts/audio/AudioDirector.gd")
var failures: int=0
func _initialize() -> void:
    call_deferred("_run")
func check(value: bool,label: String) -> void:
    if not value:
        failures+=1
        push_error("OST43 masters: "+label)
func _run() -> void:
    var data: Variant=JSON.parse_string(FileAccess.get_file_as_string("res://assets/audio/music/soundtrack_manifest.json"))
    if not data is Dictionary:
        push_error("missing master manifest")
        quit(1)
        return
    var rows: Array=data.get("tracks",[])
    check(rows.size()==43,"manifest count")
    var d:=Director.new()
    d.config_path="user://ost43_masters_qa.cfg"
    root.add_child(d)
    var seen: Dictionary={}
    for row: Dictionary in rows:
        var id: String=str(row["id"])
        check(not seen.has(id) and Catalog.TRACKS.has(id),"unique catalog entry "+id)
        seen[id]=true
        var clip: AudioStreamOggVorbis=d._load_music(id)
        if clip==null:
            check(false,"imported master "+id)
            continue
        check(absf(clip.get_length()-float(row["seconds"]))<0.12,"exact duration "+id)
        check(clip.loop==bool(row["loop"]),"loop metadata "+id)
        check(absf(Catalog.gain(id)+float(row["lufs"])+26.0)<0.06,"uniform mastered gain "+id)
        check(clip.get_length()>5.0,"not temporary fixture "+id)
        clip=null
    check(seen.size()==Catalog.TRACKS.size(),"all catalog entries imported")
    d.free()
    await process_frame
    await process_frame
    if failures==0:
        print("PASS OST43 MASTERS: 43 actual imported Vorbis tracks, durations, loop and gain")
    quit(0 if failures==0 else 1)
