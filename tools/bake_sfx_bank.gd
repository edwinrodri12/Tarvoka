extends SceneTree
# Bake exact native PCM into ordinary AudioStreamWAV binary resources.
# No audio importer, compression, normalization or alternate sound equations.
const Bank=preload("res://scripts/audio/SfxBankV1.gd")

func _initialize() -> void:
    call_deferred("_run")

func _fail(message: String) -> void:
    push_error("SFX bake: "+message)
    quit(1)

func _run() -> void:
    var folder: String=ProjectSettings.globalize_path(Bank.BAKED_DIR)
    if DirAccess.make_dir_recursive_absolute(folder)!=OK:
        _fail("output directory")
        return
    var rows: Dictionary={}
    var bytes: int=0
    var loop_count: int=0
    var synth_total_us: int=0
    var timings: Dictionary={}
    for key in Bank.SPECS:
        var cue: String=str(key)
        var start: int=Time.get_ticks_usec()
        var original: AudioStreamWAV=Bank.synthesize(cue)
        var synth_us: int=Time.get_ticks_usec()-start
        synth_total_us+=synth_us
        timings[cue]={"synthesize_us":synth_us}
        if not Bank.matches_spec(cue,original):
            _fail("invalid synthesized cue "+cue)
            return
        var path: String=Bank.BAKED_DIR.path_join(cue+".res")
        if ResourceSaver.save(original,path)!=OK:
            _fail("save "+cue)
            return
        var restored:=ResourceLoader.load(path,"AudioStreamWAV",ResourceLoader.CACHE_MODE_IGNORE) as AudioStreamWAV
        if not Bank.matches_spec(cue,restored) or restored.data!=original.data:
            _fail("resource roundtrip PCM/loop mismatch "+cue)
            return
        var hash:=HashingContext.new()
        if hash.start(HashingContext.HASH_SHA256)!=OK or hash.update(original.data)!=OK:
            _fail("hash "+cue)
            return
        rows[cue]={"pcm_sha256":hash.finish().hex_encode(),"bytes":original.data.size(),"loop":Bank.is_loop(cue)}
        bytes+=original.data.size()
        if Bank.is_loop(cue):
            loop_count+=1
    var directory:=DirAccess.open(folder)
    if directory==null:
        _fail("read generated inventory")
        return
    var expected: Array[String]=[]
    for cue in rows:
        expected.append(str(cue)+".res")
    expected.sort()
    var actual: PackedStringArray=directory.get_files()
    var actual_resources: Array[String]=[]
    for name in actual:
        if name.ends_with(".res"):
            actual_resources.append(name)
    actual_resources.sort()
    if actual_resources!=expected:
        _fail("unexpected generated resource inventory")
        return
    var manifest:=FileAccess.open(Bank.BAKED_DIR.path_join("manifest.json"),FileAccess.WRITE)
    if manifest==null:
        _fail("manifest")
        return
    manifest.store_string(JSON.stringify({"schema":1,"count":rows.size(),"pcm_bytes":bytes,"loops":loop_count,"cues":rows},"  ")+"\n")
    manifest.flush()
    var result: Error=manifest.get_error()
    manifest.close()
    if result!=OK:
        _fail("manifest write")
        return
    # Observational timing only: no machine-specific pass threshold.
    var timing:=FileAccess.open(Bank.BAKED_DIR.path_join("bake-timing.json"),FileAccess.WRITE)
    if timing==null:
        _fail("bake timing receipt")
        return
    timing.store_string(JSON.stringify({"schema":1,"platform":OS.get_name(),"scope":"build host synthesis, not Android frame time","total_synthesize_us":synth_total_us,"cues":timings},"  ")+"\n")
    timing.flush()
    var timing_result: Error=timing.get_error()
    timing.close()
    if timing_result!=OK:
        _fail("bake timing write")
        return
    print("PASS SFX baked resources: %d cues, %d loops, %d PCM bytes" % [rows.size(),loop_count,bytes])
    quit(0)
