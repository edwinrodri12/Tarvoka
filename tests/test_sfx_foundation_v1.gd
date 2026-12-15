extends SceneTree
const Bank=preload("res://scripts/audio/SfxBankV1.gd")
const Profiles=preload("res://scripts/audio/SfxProfilesV1.gd")
const Arsenal=preload("res://scripts/core/ModernArsenal.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Models=preload("res://scripts/ui/UnitModels3D.gd")
const Player=preload("res://scripts/audio/SfxPlayerV1.gd")
const Clock=preload("res://scripts/audio/SfxRigClockV1.gd")
const Salvo=preload("res://scripts/ui/G11SequentialSalvoV8.gd")
const Mixer=preload("res://scripts/audio/SfxMixerV1.gd")
const Lease=preload("res://scripts/audio/SfxNativeLeaseV1.gd")
var failures:=0

func check(ok: bool, message: String) -> void:
    if not ok:
        failures+=1
        push_error("SFX: "+message)

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var total:=0
    var export_wavs: bool="--export-sfx" in OS.get_cmdline_user_args()
    if export_wavs:
        check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://qa_sfx_wavs"))==OK,"WAV output directory")
    for key in Bank.SPECS:
        var cue:=str(key)
        var stream: AudioStreamWAV=Bank.clip(cue)
        check(stream!=null,cue+" exists")
        if stream==null: continue
        check(stream==Bank.clip(cue),cue+" cached")
        if export_wavs:
            check(stream.save_to_wav("res://qa_sfx_wavs/"+cue+".wav")==OK,cue+" actual WAV exported")
        check(stream.mix_rate==22050 and not stream.stereo,cue+" mobile PCM")
        var data: PackedByteArray=stream.data
        check(data.size()>100 and data.size()%2==0,cue+" valid length")
        total+=data.size()
        var peak:=0
        var energy: float=0.0
        var edge_energy: float=0.0
        var first:=0
        var previous:=0
        var max_jump:=0
        var edge_frames: int=int(0.055*stream.mix_rate)
        for i in range(0,data.size(),2):
            var sample:=int(data[i])|(int(data[i+1])<<8)
            if sample>=32768: sample-=65536
            peak=maxi(peak,absi(sample))
            var squared: float=float(sample)*float(sample)
            energy+=squared
            if i<edge_frames*2 or i>=data.size()-edge_frames*2:
                edge_energy+=squared
            if i==0:
                first=sample
            else:
                max_jump=maxi(max_jump,absi(sample-previous))
            previous=sample
        check(peak>150 and peak<=26000,cue+" signal and headroom")
        if Bank.is_loop(cue):
            var rms: float=sqrt(energy/(float(data.size())/2.0))
            var edge_rms: float=sqrt(edge_energy/float(edge_frames*2))
            check(edge_rms>0.15*rms,cue+" no periodic silent seam")
            check(absi(first-previous)<=max_jump,cue+" seam jump within natural texture")
        else:
            check(first==0 and previous==0,cue+" one-shot click-free edges")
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
    var clock:=Clock.new()
    clock.begin("mlrs","attack",1.05)
    check(clock.advance(Salvo.FIRST_SHOT-0.001).is_empty(),"G11 no sound before first visible launch")
    check(clock.advance(Salvo.FIRST_SHOT).size()==1,"G11 first launch exactly once")
    check(clock.advance(Salvo.FIRST_SHOT).is_empty(),"same frame not replayed")
    check(clock.advance(1.0).size()==Salvo.ROCKET_COUNT-1,"G11 catches all 12 native launch markers after frame skip")
    check(clock.advance(1.0).is_empty(),"completed clock cannot repeat")
    clock.begin("attack_heli","fire_missiles",0.9/0.42)
    check(clock.advance(0.17).is_empty() and clock.advance(0.18).size()==1 and clock.advance(0.36).size()==1,"two heli missiles on native normalized markers")
    clock.cancel()
    check(clock.advance(1.0).is_empty(),"cancelled animation silent")
    clock.begin("tank","move",1.0)
    check(clock.advance(1.0).is_empty(),"expired movement loop must not start after stalled frame")
    clock.begin("tank","move",1.0)
    var mid_move: Array[Dictionary]=clock.advance(0.5)
    check(mid_move.size()==1 and is_equal_approx(float(mid_move[0]["seconds"]),0.5),"late movement loop uses remaining duration")
    check(Clock.markers("attack_heli","hit_bullet").size()==3,"three visible V14 ricochet sparks")
    check(Clock.markers("uav_recon","destroy")[0]["at"]==0.78,"A01 ground contact")
    check(Clock.markers("logistics_mobile","destroy")[2]["at"]==0.80,"G16 D4 sparks stage")
    check(Clock.markers("apc","attack").is_empty(),"do not duplicate existing synchronized APC burst")
    for role in ["patrol","destroyer"]:
        var naval_clock:=Clock.new()
        naval_clock.begin(role,"attack",1.5)
        check(naval_clock.advance(0.0).is_empty(),"naval no report before visual flash "+role)
        check(naval_clock.advance(0.03).size()==1 and naval_clock.advance(1.0).is_empty(),"one native naval report "+role)
        naval_clock.begin(role,"sink",2.5)
        check(naval_clock.advance(0.23).is_empty() and naval_clock.advance(0.24).size()==1 and naval_clock.advance(1.0).is_empty(),"native naval sink marker once "+role)
        check(Clock.markers(role,"idle").is_empty() and Clock.markers(role,"aim").is_empty(),"radar/aim do not invent a shot "+role)
        naval_clock.begin(role,"move",1.5)
        check(naval_clock.advance(1.0).is_empty(),"expired naval engine loop not restarted "+role)
    check(Clock.markers("patrol","hit")[0]["at"]==0.0201,"patrol visible impact marker")
    check(Clock.markers("destroyer","hit_blast")[0]["cue"]=="explosion_heavy","destroyer explosion distinct from metal hit")
    for event in Clock.markers("bomber","attack"):
        check(event["cue"]!="bomb_release","A08 bay preview does not pretend a bomb was released")
    check(Clock.markers("fighter","attack")[0]["at"]==0.14,"fighter flash begins at native 0.14")
    check(Clock.markers("line","move").size()==4,"four provisional foot contacts")
    check(Clock.markers("infantry_medic","attack").is_empty(),"no invented medic attack")
    check(Clock.markers("infantry_logistic","attack").is_empty(),"no invented logistic attack")
    check(Clock.markers("uav_recon","attack").is_empty(),"recon drone is unarmed")
    check(Clock.markers("fpv","attack").is_empty(),"FPV preview has no invented gun")
    check(Clock.markers("logistics_mobile","resupply").size()==2,"two service markers")
    for role in Profiles.PROFILES:
        for action in ["move","attack","hit","destroy","work","repair","scan","jam","resupply"]:
            for event in Clock.markers(role,action):
                check(Bank.SPECS.has(event["cue"]),str(role)+" "+action+" known sound")
    var ground: Array[Dictionary]=Clock.markers("aa_mobile","attack_ground")
    var air: Array[Dictionary]=Clock.markers("aa_mobile","attack_air")
    check(ground.size()>0 and air.size()>ground.size(),"G13 separate native ground/air pulse patterns")
    for event in air+ground:
        check(float(event["at"])>0.08 and float(event["at"])<0.94,"G13 no sound outside visible pulse range")
    check(Clock.markers("aa_mobile","aim").is_empty(),"G13 aim has no firing sound")
    var config_path: String="user://tarvoka_sfx_contract_test.cfg"
    check(Mixer.save_config({"effects":35,"ambience":0},config_path),"persist both independent levels")
    check(Mixer.load_config(config_path)=={"effects":35,"ambience":0},"restore both levels")
    check(not Mixer.save_config({"effects":-5,"ambience":0},config_path),"reject malformed levels")
    var original_config: PackedByteArray=FileAccess.get_file_as_bytes(config_path)
    var blocked_path: String=ProjectSettings.globalize_path(config_path+".tmp")
    check(DirAccess.make_dir_absolute(blocked_path)==OK,"block temporary audio preference path")
    check(not Mixer.save_config({"effects":80,"ambience":65},config_path),"failed write reports failure")
    check(FileAccess.get_file_as_bytes(config_path)==original_config,"failed write preserves exact prior config")
    check(DirAccess.dir_exists_absolute(blocked_path),"never removes obstructing directory")
    check(DirAccess.remove_absolute(blocked_path)==OK,"unblock config")
    check(Mixer.save_config({"effects":80,"ambience":65},config_path),"replacement saves after retry")
    check(Mixer.load_config(config_path)=={"effects":80,"ambience":65},"read verified replacement")
    check(not FileAccess.file_exists(config_path+".tmp"),"no stale temporary config")
    DirAccess.remove_absolute(ProjectSettings.globalize_path(config_path))
    var player:=Player.new()
    root.add_child(player)
    check(player._voices.size()==Player.MAX_VOICES,"bounded voice pool")
    player.play_receipt({"origin":Vector2i(-1,-1),"attacker_role":"tank","defender_role":"line","damage":2,"counter_damage":3})
    check(player._pending.size()==1,"hidden origin emits only generic visible impact")
    player.stop_all()
    check(player._pending.is_empty(),"stop clears queued cues")
    player.play_receipt({"origin":Vector2i(1,1),"attacker_role":"fpv","defender_role":"tank","damage":2,"consumed":true})
    check(player._pending.size()==1 and player._pending[0]["cue"]=="explosion_light","consumable detonation even when target survives")
    player.stop_all()
    check(Bank.WEAPON_LAYERS.size()==18,"18 original layered V3 designs")
    check(Bank.MATERIAL_LAYERS.size()==8,"eight layered V3.1 material effects")
    for cue in Bank.MATERIAL_LAYERS:
        check(Bank.SPECS.has(cue) and not Bank.is_loop(cue) and not Bank.WEAPON_LAYERS.has(cue),"distinct material design "+str(cue))
    for cue in Bank.WEAPON_LAYERS:
        check(Bank.SPECS.has(cue) and not Bank.is_loop(cue),"layered impulse schema "+str(cue))
    var slots: Array[Dictionary]=[{"playing":true,"priority":3,"serial":1},{"playing":true,"priority":1,"serial":4},{"playing":true,"priority":1,"serial":2}]
    check(Player.choose_voice(slots,0)==-1,"footstep never interrupts gunfire or explosion")
    check(Player.choose_voice(slots,1)==2,"burst reuses oldest equal-priority voice")
    check(Player.choose_voice(slots,3)==2,"explosion prefers lower priority")
    slots[1]["playing"]=false
    check(Player.choose_voice(slots,0)==1,"free voice always preferred")
    check(Player.cue_priority("explosion_heavy")>Player.cue_priority("rocket_pulse"),"destruction priority above burst")
    check(Player.cue_priority("rocket_pulse")==Player.cue_priority("rifle_single") and Player.cue_priority("autocannon_pulse")==Player.cue_priority("autocannon"),"all native weapon pulses share weapon priority")
    check(Player.cue_priority("thunder")<Player.cue_priority("rifle"),"ambient thunder cannot displace gunfire")
    for i in range(Player.MAX_PENDING):
        player.enqueue("step_grass",float(i)+1.0)
    player.enqueue("sinking_hull",0.2)
    check(player._pending.size()==Player.MAX_PENDING and player._pending.back()["cue"]=="sinking_hull","full queue reserves destruction by evicting lower priority")
    check(float(player._pending[Player.MAX_PENDING-2]["delay"])==float(Player.MAX_PENDING-1),"latest low-priority event displaced first")
    player.stop_all()
    for i in range(Player.MAX_PENDING):
        player.enqueue("explosion_heavy",1.0)
    player.enqueue("step_grass",0.1)
    check(player._pending.size()==Player.MAX_PENDING and player._pending.back()["cue"]=="explosion_heavy","low priority cannot displace destruction")
    player.stop_all()
    player.enqueue("unknown_cue",0.1)
    player.enqueue("rifle",INF)
    player.enqueue("rifle",0.1,NAN)
    check(player._pending.is_empty(),"invalid cue or non-finite scheduling rejected")
    player.enqueue("rifle",-0.1)
    check(player._pending.size()==1 and float(player._pending[0]["delay"])==0.0,"negative delay clamped to immediate next tick")
    player.stop_all()
    var requests: Array[String]=[]
    player.cue_requested.connect(func(cue: String):requests.append(cue))
    player.enqueue("rifle",0.2)
    player.enqueue("impact_metal",0.2)
    player.enqueue("body_fall",0.2)
    player._process(0.3)
    check(requests==["rifle","impact_metal","body_fall"],"equal-time markers preserve insertion order")
    player.stop_all()
    requests.clear()
    var cancel_on_request: Callable=func(_cue: String):player.stop_all()
    player.cue_requested.connect(cancel_on_request,CONNECT_ONE_SHOT)
    player.enqueue("rifle",0.1)
    player.enqueue("impact_metal",0.2)
    player._process(0.3)
    check(requests==["rifle"] and player._pending.is_empty(),"stop during dispatch cancels already extracted due batch")
    requests.clear()
    player.cue_requested.connect(cancel_on_request,CONNECT_ONE_SHOT)
    player.play_receipt({"origin":Vector2i(1,1),"attacker_role":"tank","defender_role":"line","damage":2})
    check(requests==["tank_cannon"] and player._pending.is_empty(),"stop during immediate shot prevents stale delayed hit")
    requests.clear()
    player.cue_requested.connect(cancel_on_request,CONNECT_ONE_SHOT)
    player.play_move("line","clear")
    check(requests==["step_grass"] and player._pending.is_empty(),"stop during first footstep prevents stale contact")
    requests.clear()
    player.play_cue("rifle",NAN)
    player.play_cue("rifle",-12.0,INF)
    check(requests.is_empty(),"invalid immediate cue values never reach diagnostics or mixer")
    player.play_receipt({"origin":Vector2i(1,1),"attacker_role":"mlrs","defender_role":"tank","damage":2,"counter_damage":0},true,0.38)
    check(requests.is_empty(),"claimed native weapon does not emit generic launch")
    check(player._pending.size()==1 and player._pending[0]["cue"]=="explosion_light" and is_equal_approx(float(player._pending[0]["delay"]),0.38),"native launch preserves public target hit after first launch")
    player.set_weather("clear",true)
    check(player._pending.size()==1,"headless weather does not erase pending events")
    player._process(0.4)
    check(requests==["explosion_light"],"claimed target hit still dispatched")
    player.stop_all()
    requests.clear()
    player.play_move("line","rain","road")
    check(requests==["step_urban"] and player._pending.size()==1,"road footsteps and second contact")
    player.stop_all()
    requests.clear()
    player.play_move("line","rain","forest")
    check(requests==["step_mud"],"wet off-road footsteps")
    player.stop_all()
    requests.clear()
    player.play_move("line","snow","road")
    check(requests==["step_snow"],"snow overrides surface")
    player.stop_all()
    check(Profiles.cue("mlrs","move")=="engine_tracked" and Profiles.cue("mobile_aa","move")=="engine_wheeled","movement follows actual 3D chassis")
    check(Player.ambience_for("clear","coastal")=="waves","coastal ambient waves")
    check(Player.ambience_for("clear","winter")=="snow_wind","visual winter without changing climate rules")
    check(Player.ambience_for("clear","desert")=="desert_air" and Player.ambience_for("clear","canyon")=="wind","distinct dry biome winds")
    check(Player.ambience_for("rain","coastal")=="rain" and Player.ambience_for("snow","desert")=="snow_wind","weather precedence")
    check(Player.ambience_for("clear","temperate")=="forest_air" and Player.ambience_for("clear","urban")=="urban_air","quiet forest and urban beds")
    check(Player.ambience_for("clear","unknown")=="","unknown biome has no invented ambience")
    for biome in ["temperate","winter","coastal","canyon","desert","urban"]:
        var ambient: String=Player.ambience_for("clear",biome)
        check(Bank.is_loop(ambient) and Player.ambience_gain(ambient)>-60.0,"public biome has a valid loop "+biome)
        check(Player.ambience_for("rain",biome)=="rain" and Player.ambience_for("snow",biome)=="snow_wind","weather overrides "+biome)
    check(Player.movement_cue("line","clear","plain","desert")=="step_sand","sand contact")
    check(Player.movement_cue("line","clear","mountain","temperate")=="step_gravel","rock contact")
    check(Player.movement_cue("line","clear","plain","winter")=="step_snow","winter visual ground")
    check(Player.movement_cue("line","rain","plain","desert")=="step_mud","precipitation precedence")
    check(Player.movement_cue("line","clear","road","desert")=="step_urban","road precedence")
    check(Player.movement_cue("line","clear","forest","urban")=="step_grass","forest tile remains soft in city")
    check(Player.movement_cue("tank","snow","mountain","winter")=="engine_tracked","no surface remap for chassis")
    for cue in ["rain","thunder","snow_wind","waves","wind","forest_air","urban_air","desert_air"]:
        check(Player.is_ambient_cue(cue),"ambient preference owns "+cue)
    for cue in ["fire_loop","engine_tracked","step_sand","step_gravel","explosion_heavy"]:
        check(not Player.is_ambient_cue(cue),"unit-linked effect stays on SFX bus "+cue)
    player.set_weather("rain",true,"urban")
    player._thunder_clock=3.0
    player.set_weather("rain",true,"desert")
    check(player._thunder_clock==3.0,"same rain keeps cadence despite biome change")
    player.set_weather("clear",true,"desert")
    check(player._thunder_clock==12.0 and player._weather_mode=="clear","leaving rain resets thunder clock")
    player.set_weather("clear",false)
    var idle_epoch: int=player.scope_epoch()
    player.set_weather("clear",false)
    check(player.scope_epoch()==idle_epoch,"inactive frames do not invalidate scope repeatedly")
    player.set_weather("clear",true)
    requests.clear()
    var counter: Dictionary={"origin":Vector2i(1,1),"attacker_role":"patrol","defender_role":"tank","damage":2,"counter_damage":5,"counter_destroyed":true}
    player.play_receipt(counter)
    player._process(1.0)
    check(requests==["mounted_mg","impact_metal","tank_cannon","explosion_heavy","sinking_hull"],"unclaimed counter casualty preserves material-specific wreck")
    player.stop_all()
    requests.clear()
    counter["counter_destroyed"]=false
    player.play_receipt(counter)
    player._process(1.0)
    check(requests==["mounted_mg","impact_metal","tank_cannon","explosion_heavy"],"surviving attacker has no wreck tail")
    player.stop_all()
    requests.clear()
    counter["counter_destroyed"]=true
    counter["consumed"]=true
    player.play_receipt(counter)
    player._process(1.0)
    check(not requests.has("sinking_hull"),"consumable is not a counter casualty")
    player.stop_all()
    check(Profiles.cue("line","destroy")=="body_fall","infantry fall not generic explosion")
    check(Profiles.cue("landing_ship","destroy")=="sinking_hull","naval sinking distinct")
    check(Profiles.cue("bomber","destroy")=="airframe_crash","airframe crash distinct")
    check(AudioServer.get_bus_index(Mixer.SFX)>=0 and AudioServer.get_bus_index(Mixer.AMBIENCE)>=0,"separate sound buses")
    # A signal listener can cancel or replace a native action while the
    # mixer is returning its voice handle. Never resurrect the old lease.
    var owner:=Control.new()
    root.add_child(owner)
    var lease:=Lease.new()
    check(lease.bind(player,owner),"native lease binds visible owner")
    requests.clear()
    player.cue_requested.connect(func(_name: String):lease.cancel(),CONNECT_ONE_SHOT)
    lease.loop("fire_loop",-30.0,1.0)
    lease.once_at(1.0,0.5,"airframe_crash",-14.0)
    check(requests==["fire_loop"] and lease._loop.is_empty() and not lease.live(),"cancel in loop dispatch cannot resurrect lease")
    check(lease.bind(player,owner),"native lease rebinds")
    requests.clear()
    player.cue_requested.connect(func(_name: String):lease.bind(player,owner),CONNECT_ONE_SHOT)
    lease.loop("engine_wheeled",-20.0,1.0)
    check(lease.live() and lease._loop.is_empty(),"rebind in dispatch keeps replacement lease clean")
    lease.cancel()
    owner.free()
    player.queue_free()
    print("SFX bank: %d cues, %d profiles, %d PCM bytes, failures=%d" % [Bank.SPECS.size(),Profiles.PROFILES.size(),total,failures])
    quit(1 if failures>0 else 0)
