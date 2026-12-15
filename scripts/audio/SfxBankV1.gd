extends RefCounted
class_name TarvokaSfxBankV1

# Original procedural SFX; no music, external recordings or global gameplay RNG.
# Each entry: duration, low body frequency, noise weight, body weight,
# high mechanical component, decay, pulse count, pulse spacing, loop.
const RATE := 22050
const SPECS := {
    "pistol":[0.24,175.0,0.76,0.27,1150.0,26.0,1,0.0,false],
    "rifle":[0.35,145.0,0.82,0.36,870.0,18.0,3,0.085,false],
    "rifle_single":[0.24,145.0,0.82,0.36,870.0,18.0,1,0.0,false],
    "optical_servo":[0.29,310.0,0.18,0.30,980.0,9.0,1,0.0,false],
    "sniper":[0.52,118.0,0.70,0.56,640.0,9.0,1,0.0,false],
    "mounted_mg":[0.56,95.0,0.67,0.62,560.0,20.0,5,0.085,false],
    "autocannon":[0.70,72.0,0.65,0.74,430.0,13.0,4,0.135,false],
    "tank_cannon":[0.92,53.0,0.48,0.91,265.0,4.8,1,0.0,false],
    "artillery":[1.12,42.0,0.54,0.94,190.0,3.9,1,0.0,false],
    "rocket":[0.64,95.0,0.85,0.36,340.0,5.2,1,0.0,false],
    "rocket_pulse":[0.19,100.0,0.82,0.46,410.0,21.0,1,0.0,false],
    "autocannon_pulse":[0.19,80.0,0.68,0.75,440.0,22.0,1,0.0,false],
    "bay_servo":[0.32,105.0,0.22,0.42,410.0,9.5,1,0.0,false],
    "debris":[0.42,92.0,0.72,0.33,620.0,9.0,2,0.12,false],
    "rocket_salvo":[1.04,85.0,0.82,0.42,310.0,7.0,3,0.23,false],
    "missile":[0.78,112.0,0.76,0.42,410.0,4.5,1,0.0,false],
    "naval_cannon":[1.08,47.0,0.60,0.86,220.0,4.0,1,0.0,false],
    "torpedo":[0.82,68.0,0.50,0.60,170.0,4.2,1,0.0,false],
    "bomb_release":[0.44,135.0,0.48,0.42,580.0,12.0,1,0.0,false],
    "impact_soft":[0.18,125.0,0.65,0.28,0.0,23.0,1,0.0,false],
    "body_fall":[0.40,72.0,0.51,0.50,0.0,11.0,2,0.12,false],
    "sinking_hull":[2.10,32.0,0.73,0.72,180.0,1.9,2,0.48,false],
    "airframe_crash":[1.35,48.0,0.78,0.76,470.0,3.1,2,0.31,false],
    "track_clank":[0.30,116.0,0.41,0.46,830.0,16.0,2,0.10,false],
    "impact_metal":[0.32,180.0,0.45,0.38,1450.0,13.0,1,0.0,false],
    "impact_airframe":[0.36,240.0,0.62,0.30,1050.0,11.0,1,0.0,false],
    "impact_water":[0.51,70.0,0.77,0.25,0.0,6.5,1,0.0,false],
    "impact_structure":[0.48,82.0,0.72,0.45,330.0,7.0,1,0.0,false],
    "explosion_light":[0.80,64.0,0.68,0.68,210.0,5.0,1,0.0,false],
    "explosion_heavy":[1.50,37.0,0.60,0.97,150.0,2.8,1,0.0,false],
    "fire_loop":[2.0,100.0,0.85,0.05,0.0,1.0,1,0.0,true],
    "step_grass":[0.24,100.0,0.65,0.28,0.0,12.0,1,0.0,false],
    "step_urban":[0.22,150.0,0.40,0.40,680.0,16.0,1,0.0,false],
    "step_snow":[0.28,87.0,0.83,0.15,0.0,10.0,1,0.0,false],
    "step_mud":[0.30,67.0,0.65,0.30,0.0,9.0,1,0.0,false],
    "step_sand":[0.29,74.0,0.78,0.16,0.0,13.0,1,0.0,false],
    "step_gravel":[0.30,118.0,0.70,0.26,720.0,18.0,3,0.052,false],
    "engine_wheeled":[1.8,83.0,0.20,0.72,166.0,1.0,1,0.0,true],
    "engine_tracked":[1.8,52.0,0.34,0.85,208.0,1.0,1,0.0,true],
    "rotor_light":[1.8,28.0,0.37,0.75,112.0,1.0,1,0.0,true],
    "rotor_heavy":[1.8,20.0,0.38,0.86,80.0,1.0,1,0.0,true],
    "drone_rotor":[1.4,245.0,0.22,0.62,490.0,1.0,1,0.0,true],
    "jet_light":[1.8,136.0,0.74,0.26,540.0,1.0,1,0.0,true],
    "jet_heavy":[1.8,77.0,0.75,0.43,308.0,1.0,1,0.0,true],
    "boat_light":[1.8,61.0,0.50,0.55,183.0,1.0,1,0.0,true],
    "ship_heavy":[1.8,38.0,0.44,0.78,114.0,1.0,1,0.0,true],
    "submarine":[1.8,43.0,0.21,0.65,86.0,1.0,1,0.0,true],
    "rain":[3.0,80.0,0.90,0.02,0.0,1.0,1,0.0,true],
    "snow_wind":[3.0,55.0,0.82,0.04,0.0,1.0,1,0.0,true],
    "thunder":[3.3,31.0,0.70,0.85,67.0,1.25,3,0.39,false],
    "wind":[3.0,65.0,0.78,0.05,0.0,1.0,1,0.0,true],
    "waves":[3.0,45.0,0.78,0.07,0.0,1.0,1,0.0,true],
    "forest_air":[5.0,80.0,0.85,0.02,0.0,1.0,1,0.0,true],
    "urban_air":[5.0,50.0,0.80,0.02,0.0,1.0,1,0.0,true],
    "desert_air":[5.0,60.0,0.85,0.02,0.0,1.0,1,0.0,true],
    "ramp":[0.74,74.0,0.34,0.42,370.0,4.0,2,0.32,false],
    "reload":[0.46,160.0,0.44,0.24,1050.0,18.0,3,0.13,false],
    "repair":[0.66,115.0,0.40,0.36,760.0,13.0,4,0.15,false],
    "medical":[0.40,220.0,0.20,0.14,0.0,10.0,2,0.18,false],
    "supply":[0.48,102.0,0.48,0.34,490.0,12.0,2,0.22,false],
    "capture":[0.34,170.0,0.32,0.24,560.0,12.0,2,0.13,false],
    "radar":[0.42,510.0,0.10,0.35,1020.0,10.0,2,0.16,false],
    "sonar":[0.72,360.0,0.07,0.52,720.0,5.0,1,0.0,false],
    "ew":[0.60,330.0,0.43,0.28,930.0,5.5,1,0.0,false],
    "ui_select":[0.10,340.0,0.08,0.20,680.0,30.0,1,0.0,false],
    "ui_confirm":[0.20,440.0,0.06,0.28,880.0,17.0,1,0.0,false],
    "ui_error":[0.22,105.0,0.12,0.34,210.0,13.0,1,0.0,false]
}
# V3 original layered impulse model: crack gain/decay, pressure gain/decay,
# diffuse tail gain/decay. Keep all previous cue identities and durations.
const WEAPON_LAYERS := {
    "pistol":[0.92,135,0.22,42,0.14,17],
    "rifle":[1.02,150,0.34,34,0.19,13],
    "rifle_single":[1.02,150,0.34,34,0.19,13],
    "sniper":[1.14,115,0.56,23,0.26,7.5],
    "mounted_mg":[0.87,105,0.7,32,0.2,15],
    "autocannon":[0.83,84,0.92,22,0.28,10],
    "autocannon_pulse":[0.83,84,0.92,34,0.21,19],
    "tank_cannon":[0.65,72,1.35,8,0.55,3.9],
    "artillery":[0.58,58,1.4,6,0.62,3],
    "naval_cannon":[0.7,65,1.38,7,0.63,3.4],
    "explosion_light":[0.6,64,0.97,10,0.45,5],
    "explosion_heavy":[0.49,48,1.48,4.7,0.78,2.2],
    "thunder":[0.24,27,1,2.2,0.84,1.1],
    "airframe_crash":[0.72,65,1.03,8,0.56,3.4],
    "rocket":[0.74,86,0.47,16,0.32,5.6],
    "rocket_pulse":[0.73,100,0.48,27,0.18,24],
    "rocket_salvo":[0.74,86,0.47,16,0.32,7],
    "missile":[0.66,75,0.44,13,0.36,4.7]
}
# V3.1 impact layers: transient gain/decay, thump gain/decay,
# modal gain/decay, scatter gain/decay. Original synthetic material textures.
const MATERIAL_LAYERS := {
    "impact_soft":[0.38,95,0.48,31,0,1,0.22,22],
    "body_fall":[0.28,70,0.82,19,0,1,0.28,12],
    "impact_metal":[0.72,155,0.2,52,0.62,16,0.08,19],
    "impact_airframe":[0.66,120,0.24,36,0.45,12,0.26,16],
    "impact_water":[0.48,82,0.22,18,0,1,0.92,7],
    "impact_structure":[0.66,95,0.55,21,0.12,25,0.62,9],
    "debris":[0.55,130,0.22,37,0.48,22,0.5,12],
    "sinking_hull":[0.12,28,0.42,3,0.48,2.1,0.85,1.8]
}
# Generated by the official Godot build, never a second source of sound.
# Source checkouts still synthesize the identical procedural bank.
const BAKED_DIR: String="res://assets/generated/sfx_pcm_v32"
static var _cache: Dictionary = {}
static var _sources: Dictionary = {}

static func is_cached(cue: String) -> bool:
    return _cache.has(cue)

static func is_loop(cue: String) -> bool:
    return SPECS.has(cue) and bool(SPECS[cue][8])

static func clip(cue: String) -> AudioStreamWAV:
    if not SPECS.has(cue):
        return null
    if _cache.has(cue):
        return _cache[cue] as AudioStreamWAV
    var stream: AudioStreamWAV=load_baked(cue)
    var source: String="baked"
    if stream==null:
        stream=synthesize(cue)
        source="procedural"
    if stream!=null:
        _cache[cue]=stream
        _sources[cue]=source
    return stream

static func source_of(cue: String) -> String:
    return str(_sources.get(cue,""))

static func matches_spec(cue: String,stream: AudioStreamWAV) -> bool:
    if not SPECS.has(cue) or stream==null:
        return false
    var frames: int=int(float(SPECS[cue][0])*RATE)
    if stream.format!=AudioStreamWAV.FORMAT_16_BITS or stream.stereo or stream.mix_rate!=RATE or stream.data.size()!=frames*2:
        return false
    if is_loop(cue):
        return stream.loop_mode==AudioStreamWAV.LOOP_FORWARD and stream.loop_begin==0 and stream.loop_end==frames
    return stream.loop_mode==AudioStreamWAV.LOOP_DISABLED

static func load_baked(cue: String) -> AudioStreamWAV:
    if not SPECS.has(cue):
        return null
    var path: String=BAKED_DIR.path_join(cue+".res")
    if not ResourceLoader.exists(path,"AudioStreamWAV"):
        return null
    var stream:=ResourceLoader.load(path,"AudioStreamWAV") as AudioStreamWAV
    return stream if matches_spec(cue,stream) else null

# Explicit build/QA entrypoint always regenerates the original equations,
# independent of any cached or previously exported resource.
static func synthesize(cue: String) -> AudioStreamWAV:
    if not SPECS.has(cue):
        return null
    var p: Array = SPECS[cue]
    var layers: Array=WEAPON_LAYERS.get(cue,[])
    var material_layers: Array=MATERIAL_LAYERS.get(cue,[])
    var rocket_layer: bool=cue in ["rocket","rocket_pulse","rocket_salvo","missile"]
    var mid: float=0.0
    var frames: int = int(float(p[0])*RATE)
    var pcm := PackedByteArray()
    pcm.resize(frames*2)
    # Portable 32-bit seed and noise: offline audition uses the same equations.
    var seed: int=19731
    for j in range(cue.length()):
        seed=(seed*31+cue.unicode_at(j))&0xffffffff
    var low: float = 0.0
    var slow: float = 0.0
    var prev: float = 0.0
    var transient: float=0.0
    var looped: bool = bool(p[8])
    var environmental: bool = cue in ["rain","snow_wind","wind","waves","fire_loop","forest_air","urban_air","desert_air"]
    # Extend the source past the loop boundary, then splice that continuation
    # into the start. No periodic fade-to-silence or motor speed fluctuation.
    var seam: int=int(0.055*RATE) if looped else 0
    var lead:=PackedFloat64Array()
    lead.resize(seam)
    var low_freq: float=roundf(float(p[1])*float(p[0]))/float(p[0]) if looped else float(p[1])
    var high_freq: float=roundf(float(p[4])*float(p[0]))/float(p[0]) if looped else float(p[4])
    for i in range(frames+seam):
        var t: float = float(i)/RATE
        seed=(seed*1664525+1013904223)&0xffffffff
        var raw: float=float(seed)/2147483647.5-1.0
        low = lerpf(low,raw,0.045)
        slow = lerpf(slow,raw,0.002)
        mid=lerpf(mid,raw,0.24)
        var bright: float = raw-prev
        prev = raw
        var body: float = sin(TAU*low_freq*t)
        var harmonic: float = sin(TAU*high_freq*t) if high_freq>0.0 else 0.0
        var noise: float = 0.53*raw+0.31*low+0.16*bright
        var value: float = 0.0
        if looped:
            if environmental:
                var cycle: float=TAU*t/float(p[0])
                var swell: float=0.65+0.35*sin(cycle)
                if cue=="rain":
                    transient*=0.86
                    if absf(raw)>0.997:
                        transient+=0.7*raw
                    value=0.26*raw+0.10*bright+0.42*low+0.24*transient
                elif cue=="fire_loop":
                    transient*=0.89
                    if absf(raw)>0.994:
                        transient+=0.9*raw
                    value=0.10*raw+0.32*low+0.65*transient
                elif cue=="snow_wind":
                    value=(0.025*raw+0.65*low+0.55*slow)*(0.78+0.22*sin(cycle))
                elif cue=="waves":
                    var breaker: float=pow(0.5+0.5*sin(cycle-PI*0.5),1.7)
                    value=(0.08*raw+0.75*low+0.8*slow)*(0.18+0.82*breaker)+0.11*bright*breaker
                elif cue=="forest_air":
                    # Irregular foliage rustle, without artificial bird calls.
                    var flutter: float=0.58+0.22*sin(cycle*3.0)+0.16*sin(cycle*7.0+0.9)
                    value=(0.08*raw+0.55*mid+0.42*low)*flutter+0.26*slow
                elif cue=="urban_air":
                    # Distant non-identifying air/ventilation bed, no traffic events.
                    var hum: float=0.09*sin(TAU*50.0*t)+0.035*sin(TAU*100.0*t)
                    value=(0.04*raw+0.40*low+0.80*slow)*(0.82+0.18*sin(cycle))+hum
                elif cue=="desert_air":
                    var gust: float=0.35+0.65*pow(0.5+0.5*sin(cycle*2.0+0.3),1.5)
                    value=(0.06*raw+0.44*mid+0.54*low+0.34*slow)*gust
                else:
                    value=(0.07*raw+0.72*low+0.72*slow)*swell
            else:
                value=(noise*float(p[2])+body*float(p[3])+0.12*harmonic)*(0.67+0.33*body)
        elif not material_layers.is_empty():
            for shot in range(int(p[6])):
                var age: float=t-float(shot)*float(p[7])
                if age<0.0:
                    continue
                var onset: float=minf(1.0,age/0.0025)
                var snap: float=(0.55*(raw-mid)+0.45*bright)*float(material_layers[0])*exp(-age*float(material_layers[1]))
                var thump: float=(0.58*sin(TAU*float(p[1])*(0.72*age+0.007*(1.0-exp(-age*55.0))))+0.42*low)*float(material_layers[2])*exp(-age*float(material_layers[3]))
                var ring: float=0.0
                if float(p[4])>0.0:
                    var phase: float=TAU*float(p[4])*age
                    if cue=="sinking_hull":
                        phase=TAU*float(p[4])*(0.38*age+0.14*(1.0-exp(-age*3.0)))
                    ring=(0.66*sin(phase)+0.23*sin(phase*1.47)+0.11*sin(phase*2.13))*float(material_layers[4])*exp(-age*float(material_layers[5]))
                var scatter: float=(0.18*raw+0.42*mid+0.62*low)*float(material_layers[6])*(1.0-exp(-age*35.0))*exp(-age*float(material_layers[7]))
                if cue in ["impact_water","sinking_hull"]:
                    scatter=(0.35*raw+0.33*mid+0.75*low+0.55*slow)*float(material_layers[6])*(1.0-exp(-age*18.0))*exp(-age*float(material_layers[7]))*(0.72+0.28*sin(TAU*(11.0*age+2.0*age*age)))
                value+=onset*(snap+thump+ring+scatter)
            value*=clampf(float(frames-1-i)/(0.035*RATE),0.0,1.0)
        elif not layers.is_empty():
            for shot in range(int(p[6])):
                var age: float=t-float(shot)*float(p[7])
                if age<0.0:
                    continue
                var onset: float=minf(1.0,age/0.0012)
                var crack: float=(0.48*bright+0.52*(raw-mid))*float(layers[0])*exp(-age*float(layers[1]))
                var phase: float=TAU*float(p[1])*(0.65*age+0.014*(1.0-exp(-age*42.0)))
                var pressure: float=(0.54*sin(phase)+0.46*low)*float(layers[2])*exp(-age*float(layers[3]))
                var tail: float=(0.20*raw+0.65*low+0.85*slow)*float(layers[4])*exp(-age*float(layers[5]))
                var ring: float=0.12*sin(TAU*float(p[4])*age)*exp(-age*35.0)
                if rocket_layer:
                    tail+=0.32*(mid-low)*exp(-age*float(layers[5]))*(0.5+0.5*sin(TAU*(58.0*age+15.0*age*age)))
                value+=onset*(crack+pressure+tail+ring)
                var echo: float=age-0.041
                if echo>0.0:
                    value+=0.12*minf(1.0,echo/0.006)*(mid+0.35*low)*exp(-echo*16.0)
            value*=clampf(float(frames-1-i)/(0.035*RATE),0.0,1.0)
        else:
            for shot in range(int(p[6])):
                var age: float = t-float(shot)*float(p[7])
                if age<0.0:
                    continue
                var env: float = minf(1.0,age/0.003)*exp(-age*float(p[5]))
                var bass: float = sin(TAU*float(p[1])*(age+0.018*(1.0-exp(-age*30.0))))
                var metal: float = sin(TAU*float(p[4])*age)*exp(-age*24.0) if float(p[4])>0.0 else 0.0
                var texture: float = noise if cue not in ["thunder","explosion_heavy","artillery","naval_cannon","sinking_hull","airframe_crash"] else 0.35*raw+1.1*low
                value += env*(texture*float(p[2])+bass*float(p[3])+0.22*metal)
            value *= clampf(float(frames-1-i)/(0.035*RATE),0.0,1.0)
        var index: int=i
        if looped and i<seam:
            lead[i]=value
        if i>=frames:
            index=i-frames
            var weight: float=float(index)/float(maxi(1,seam-1))
            weight=weight*weight*(3.0-2.0*weight)
            value=lerpf(value,lead[index],weight)
        # Soft saturation with headroom; no integer overflow or hard clipping.
        var sample: int = int(tanh(value*1.25)*26000.0)
        pcm[index*2]=sample&255
        pcm[index*2+1]=(sample>>8)&255
    var stream := AudioStreamWAV.new()
    stream.format=AudioStreamWAV.FORMAT_16_BITS
    stream.mix_rate=RATE
    stream.stereo=false
    stream.data=pcm
    if looped:
        stream.loop_mode=AudioStreamWAV.LOOP_FORWARD
        stream.loop_begin=0
        stream.loop_end=frames
    return stream
