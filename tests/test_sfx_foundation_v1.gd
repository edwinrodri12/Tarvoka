extends SceneTree
const Bank=preload("res://scripts/audio/SfxBankV1.gd")
const Profiles=preload("res://scripts/audio/SfxProfilesV1.gd")
const Arsenal=preload("res://scripts/core/ModernArsenal.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Models=preload("res://scripts/ui/UnitModels3D.gd")
const Player=preload("res://scripts/audio/SfxPlayerV1.gd")
var failures:=0

func check(ok: bool, message: String) -> void:
    if not ok:
        failures+=1
        push_error("SFX: "+message)

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var total:=0
    for key in Bank.SPECS:
        var cue:=str(key)
        var stream: AudioStreamWAV=Bank.clip(cue)
        check(stream!=null,cue+" exists")
        if stream==null: continue
        check(stream==Bank.clip(cue),cue+" cached")
        check(stream.mix_rate==22050 and not stream.stereo,cue+" mobile PCM")
        var data: PackedByteArray=stream.data
        check(data.size()>100 and data.size()%2==0,cue+" valid length")
        total+=data.size()
        var peak:=0
        for i in range(0,data.size(),2):
            var sample:=int(data[i])|(int(data[i+1])<<8)
            if sample>=32768: sample-=65536
            peak=maxi(peak,absi(sample))
        check(peak>150 and peak<=26000,cue+" signal and headroom")
        check(data[0]==0 and data[1]==0 and data[-1]==0 and data[-2]==0,cue+" click-free edges")
        check((stream.loop_mode==AudioStreamWAV.LOOP_FORWARD)==Bank.is_loop(cue),cue+" loop contract")
    check(total<4*1024*1024,"cache under 4 MiB")
    for role in Roles.ORDER+Arsenal.ORDER+Models.ROLES:
        check(Profiles.PROFILES.has(role),str(role)+" has profile")
        for event in ["move","impact","destroy"]:
            check(Bank.SPECS.has(Profiles.cue(role,event)),str(role)+" "+event)
    for role in Profiles.PROFILES:
        for event in ["move","attack","impact","special","destroy","capture","fire_missiles","reload","hit_explosive","damage_fire"]:
            var cue: String=Profiles.cue(role,event)
            check(cue.is_empty() or Bank.SPECS.has(cue),str(role)+" "+event)
    for role in ["ew","logistics","uav_recon","transport_heli","landing_ship","infantry_medic","infantry_logistic"]:
        check(Profiles.cue(role,"attack").is_empty(),role+" no invented weapon")
    check(Profiles.cue("line","attack")!=Profiles.cue("apc","attack"),"rifle vs mounted weapon")
    check(Profiles.cue("apc","attack")!=Profiles.cue("tank","attack"),"mounted weapon vs heavy cannon")
    var player:=Player.new()
    root.add_child(player)
    check(player._voices.size()==Player.MAX_VOICES,"bounded voice pool")
    player.play_receipt({"origin":Vector2i(-1,-1),"attacker_role":"tank","defender_role":"line","damage":2,"counter_damage":3})
    check(player._pending.size()==1,"hidden origin emits only generic visible impact")
    player.stop_all()
    check(player._pending.is_empty(),"stop clears queued cues")
    player.queue_free()
    print("SFX bank: %d cues, %d profiles, %d PCM bytes, failures=%d" % [Bank.SPECS.size(),Profiles.PROFILES.size(),total,failures])
    quit(1 if failures>0 else 0)
