extends SceneTree
const Bank=preload("res://scripts/audio/SfxBankV1.gd")
const Center=preload("res://scripts/audio/SfxLoopCenterCandidateV33.gd")
const ORIGINAL="d134a4239abe4e5b492a7aff60477e6e217922d1cef777346f23a24083ad8661"
const CANDIDATE="6344011b783f73b41476f7f46f64b3635de8afbb6c4924585816ede61588241b"
var failures:int=0

func _initialize()->void:
    call_deferred("_run")

func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        push_error("DC candidate: "+label)

func digest(data:PackedByteArray)->String:
    var h:=HashingContext.new()
    check(h.start(HashingContext.HASH_SHA256)==OK and h.update(data)==OK,"hash input")
    return h.finish().hex_encode()

func fixture(samples:Array[int])->PackedByteArray:
    var data:=PackedByteArray()
    data.resize(samples.size()*2)
    for i in range(samples.size()):
        data.encode_s16(i*2,samples[i])
    return data

func _run()->void:
    check(Center.center_pcm(fixture([1,2]))==fixture([-1,0]),"positive half tie")
    check(Center.center_pcm(fixture([-1,-2]))==fixture([1,0]),"negative half tie")
    check(Center.center_pcm(PackedByteArray()).is_empty() and Center.center_pcm(PackedByteArray([1])).is_empty(),"reject malformed samples")
    check(Center.center_pcm(fixture([32767,-32768,-32768])).is_empty(),"reject overflow")
    check(Center.candidate_clip("not_a_cue")==null,"unknown cue rejected")
    var names:Array=Bank.SPECS.keys()
    names.sort()
    var original_rows:PackedStringArray=[]
    var candidate_rows:PackedStringArray=[]
    var changed:int=0
    var loops:int=0
    var bytes:int=0
    for name in names:
        var cue:String=str(name)
        var original:AudioStreamWAV=Bank.synthesize(cue)
        var candidate:AudioStreamWAV=Center.candidate_clip(cue)
        if original==null or candidate==null:
            check(false,"missing stream "+cue)
            continue
        var before:PackedByteArray=original.data
        var after:PackedByteArray=candidate.data
        check(Bank.matches_spec(cue,original) and Bank.matches_spec(cue,candidate),"exact format and loop metadata "+cue)
        check(before.size()==after.size(),"same duration "+cue)
        if before.size()!=after.size():
            continue
        var old_hash:String=digest(before)
        var new_hash:String=digest(after)
        original_rows.append('"%s":{"bytes":%d,"pcm_sha256":"%s"}'%[cue,before.size(),old_hash])
        candidate_rows.append('"%s":{"bytes":%d,"pcm_sha256":"%s"}'%[cue,after.size(),new_hash])
        bytes+=before.size()
        if Bank.is_loop(cue):
            loops+=1
        if cue in Center.MECHANICAL:
            changed+=1 if old_hash!=new_hash else 0
            var total:int=0
            var peak_before:int=0
            var peak_after:int=0
            var offset:int=before.decode_s16(0)-after.decode_s16(0)
            var constant:bool=true
            for i in range(0,before.size(),2):
                var a:int=before.decode_s16(i)
                var b:int=after.decode_s16(i)
                constant=constant and a-b==offset
                total+=b
                peak_before=maxi(peak_before,absi(a))
                peak_after=maxi(peak_after,absi(b))
            check(constant and absf(float(total)/float(after.size()>>1))<=0.5 and peak_after<peak_before,"zero DC, same AC samples, lower peak "+cue)
        else:
            check(before==after,"untouched cue "+cue)
        check(digest(original.data)==old_hash,"source stream not mutated "+cue)
    check(names.size()==67 and loops==18 and changed==10 and bytes==3352912,"exact bank inventory")
    check(("{"+",".join(original_rows)+"}").sha256_text()==ORIGINAL,"exact v32 original PCM")
    check(("{"+",".join(candidate_rows)+"}").sha256_text()==CANDIDATE,"exact independent v33 audition PCM")
    print("DC candidate: 67 cues, 18 loops, 10 centered, 57 unchanged; failures=%d"%failures)
    quit(1 if failures else 0)
