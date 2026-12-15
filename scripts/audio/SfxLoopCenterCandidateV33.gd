extends RefCounted
# Private audition candidate only. The released Bank.clip and v32 baked
# directory remain untouched until exact native PCM and mix parity pass.
const Bank=preload("res://scripts/audio/SfxBankV1.gd")
const MECHANICAL: Array[String]=["boat_light","drone_rotor","engine_tracked","engine_wheeled","jet_heavy","jet_light","rotor_heavy","rotor_light","ship_heavy","submarine"]

static func center_pcm(data:PackedByteArray)->PackedByteArray:
    if data.is_empty() or data.size()%2!=0:
        return PackedByteArray()
    var frames:int=data.size()>>1
    var total:int=0
    for i in range(frames):
        total+=data.decode_s16(i*2)
    var offset:int=roundi(float(total)/float(frames))
    var centered:PackedByteArray=data.duplicate()
    for i in range(frames):
        var value:int=data.decode_s16(i*2)-offset
        if value< -32768 or value>32767:
            # Fail closed. Never hide an overflow through clipping or scaling.
            return PackedByteArray()
        centered.encode_s16(i*2,value)
    return centered

static func candidate_clip(cue:String)->AudioStreamWAV:
    # Use the uncached original generator: never mutate Bank.clip's shared
    # stream or publish a candidate through the production resource cache.
    var stream:AudioStreamWAV=Bank.synthesize(cue)
    if stream==null or cue not in MECHANICAL:
        return stream
    if not Bank.is_loop(cue) or not Bank.matches_spec(cue,stream):
        return null
    var centered:PackedByteArray=center_pcm(stream.data)
    if centered.is_empty():
        return null
    stream.data=centered
    return stream
