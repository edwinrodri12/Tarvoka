extends SceneTree
# Fresh process, no synthesis allowed for a packaged cue.
const Bank=preload("res://scripts/audio/SfxBankV1.gd")
var failures: int=0
func _initialize() -> void:
    call_deferred("_run")
func check(ok: bool,message: String) -> void:
    if not ok:
        failures+=1
        push_error("SFX baked: "+message)
func _run() -> void:
    var path: String=Bank.BAKED_DIR.path_join("manifest.json")
    if not FileAccess.file_exists(path):
        push_error("SFX baked manifest missing")
        quit(1)
        return
    var raw: Variant=JSON.parse_string(FileAccess.get_file_as_string(path))
    if not raw is Dictionary:
        push_error("SFX baked manifest invalid")
        quit(1)
        return
    var rows: Dictionary=raw.get("cues",{})
    check(rows.size()==Bank.SPECS.size(),"complete exact cue inventory")
    var total: int=0
    var loops: int=0
    for key in Bank.SPECS:
        var cue: String=str(key)
        var stream: AudioStreamWAV=Bank.clip(cue)
        check(Bank.source_of(cue)=="baked","no procedural fallback "+cue)
        check(Bank.matches_spec(cue,stream),"resource contract "+cue)
        if stream==null:
            continue
        var row: Dictionary=rows.get(cue,{})
        var hash:=HashingContext.new()
        check(hash.start(HashingContext.HASH_SHA256)==OK and hash.update(stream.data)==OK,"hash "+cue)
        check(hash.finish().hex_encode()==str(row.get("pcm_sha256","")),"exact PCM "+cue)
        check(stream.data.size()==int(row.get("bytes",-1)) and Bank.is_loop(cue)==bool(row.get("loop",false)),"manifest metadata "+cue)
        check(Bank.clip(cue)==stream,"same cached resource "+cue)
        total+=stream.data.size()
        if Bank.is_loop(cue):
            loops+=1
    check(total==int(raw.get("pcm_bytes",-1)) and loops==int(raw.get("loops",-1)) and rows.size()==int(raw.get("count",-1)),"manifest totals")
    check(Bank.clip("invalid_cue")==null and Bank.source_of("invalid_cue").is_empty(),"unknown cue denied")
    print("SFX baked bank: %d cues, %d loops, %d PCM bytes, failures=%d"%[rows.size(),loops,total,failures])
    quit(1 if failures else 0)
