extends SceneTree

const Session = preload("res://scripts/core/BattleSession.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Review = preload("res://scripts/ui/BattleReviewVisibility.gd")
const Mini = preload("res://scripts/ui/BattleMinimap.gd")
const Radar = preload("res://scripts/ui/ObjectivesRadarData.gd")
const Sites = preload("res://scripts/ui/SiteOverlayData.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const AI = preload("res://scripts/core/BasicAI.gd")
const Hints = preload("res://scripts/core/TacticalHints.gd")
const Results = preload("res://scripts/ui/ResultsData.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const ReviewVisibility = preload("res://scripts/ui/BattleReviewVisibility.gd")
const Identity = preload("res://scripts/ui/FactionIdentity.gd")
const Winter = preload("res://scripts/ui/WinterBattleBiome.gd")
const Weather = preload("res://scripts/core/Weather.gd")
const TacticalAlerts = preload("res://scripts/ui/TacticalAlertsData.gd")
const CampOverlay = preload("res://scripts/ui/CampMapOverlay.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const CommandArt = preload("res://scripts/ui/CommandCityArtV14.gd")

func _unit(id: String,side: int,pos: Vector2i,hp: int,attack: int) -> Dictionary:
    return {"id":id,"faction":side,"pos":pos,"hp":hp,"attack":attack,
        "defense":0,"cover":0,"move_points":3,"vision":1,"acted":false}

func _assert_review(state: Dictionary, winner: int) -> void:
    assert(state["winner"] == winner and Review.finished(state))
    assert(Visibility.enabled(state) and not Review.fog_active(state))
    var snapshot: Dictionary = state.duplicate(true)
    var encoded: String = Codec.encode(state)
    assert(not encoded.is_empty())
    var observed_before: Dictionary = Visibility.observed_state(state,0)
    for viewer in [0,1]:
        var data: Dictionary = Mini.safe_snapshot(state,viewer,true)
        for tile in data["tiles"]:
            assert(tile["visible"] and tile["explored"] and tile["kind"] != "unknown")
        var living := 0
        for unit in state["units"]:
            if int(unit["hp"]) > 0:
                living += 1
        assert(data["units"].size() == living)
        assert(data["alerts"].is_empty())
        if state.has("economy"):
            var sites: Array = Sites.snapshots(state,viewer)
            assert(sites.size() == state["economy"]["sites"].size())
            for item in sites:
                assert(item["owner_known"] and not item["capture_pending"])
                assert(item["status"] in ["city","wait"])
        if state.has("control"):
            assert(data["nodes"].size() == state["control"]["nodes"].size())
    assert(Results.report(state)["valid"])
    assert(not AI.step(state)["valid"])
    assert(Hints.for_unit(state,"A")["moves"].is_empty())
    assert(not Session.end_turn(state)["valid"])
    assert(Visibility.observed_state(state,0) == observed_before)
    assert(state == snapshot and Codec.encode(state) == encoded)
    assert(Codec.decode(encoded) == state)

func _initialize() -> void:
    var terrain: Array = Scenarios.terrain(0)
    # Elimination of the last player unit. A distant survivor was never seen.
    var units: Array = [_unit("A",0,Vector2i(1,2),1,1),
        _unit("X",1,Vector2i(2,2),10,8),_unit("Y",1,Vector2i(8,6),10,3)]
    var active: Dictionary = Session.start(units,terrain,1,true,false,true)
    assert(Review.fog_active(active))
    assert(not Visibility.is_unit_visible(active,0,"Y"))
    var mini: Dictionary = Mini.safe_snapshot(active,0,true)
    assert(mini["units"].size() == 2)
    assert(mini["tiles"].any(func(tile): return tile["kind"] == "unknown"))
    assert(Sites.snapshots(active,0).size() < active["economy"]["sites"].size())
    var kill: Dictionary = Session.attack(active,"X","A")
    assert(kill.get("valid",false))
    _assert_review(kill["state"],1)
    # Relay victory for either side with both armies still alive. Use a
    # legal pre-score state, then the real turn transition decides winner.
    for side in [0,1]:
        var relay_units: Array = [_unit("A",0,Vector2i(1,2),10,3),
            _unit("X",1,Vector2i(8,6),10,3)]
        var relay: Dictionary = Session.start(relay_units,terrain,side,true,true,true)
        relay["control"]["scores"][side] = relay["control"]["target"]-1
        relay["control"]["nodes"][0]["owner"] = side
        assert(Review.fog_active(relay))
        var ended: Dictionary = Session.end_turn(relay)
        assert(ended.get("valid",false))
        _assert_review(ended["state"],side)
        assert(Results.report(ended["state"])["relay_victory"])
    # Reopening an earlier active save never retains terminal visibility.
    assert(Review.fog_active(active))
    assert(Mini.safe_snapshot(active,0,true) == mini)
    assert(not Review.finished({"winner":2}))
    _check_shared_sight()
    _check_objectives_review()
    print("PASS postgame fog review: elimination, both relay winners, active privacy, immutable saves and no postgame orders")
    quit(0)

# Frozen pre-change projection functions (main 58efe42a), with unchanged
# shared helper calls qualified explicitly. Never used by production.
static func _legacy_minimap(state: Dictionary, viewer: int = 0,
        vs_ai: bool = false) -> Dictionary:
    var dims: Vector2i = Mini.dimensions(state)
    var result: Dictionary = {"size":dims,"tiles":[],"units":[],"sites":[],"nodes":[],"alerts":[],"weather":Weather.from_state(state),
        "biome":Winter.from_state(state),
        # Public cosmetic identities are independent of engine side IDs.
        "side_colors":[Identity.color_for(state,0),Identity.color_for(state,1)]}
    if dims.x <= 0 or dims.y <= 0:
        return result
    var fog: bool = ReviewVisibility.fog_active(state)
    var visible: Dictionary = Visibility.visible_cells(state,viewer) if fog else {}
    var explored: Dictionary = Visibility.explored_cells(state,viewer) if fog else {}
    for y in range(dims.y):
        for x in range(dims.x):
            var cell := Vector2i(x,y)
            var is_known: bool = not fog or explored.has(cell)
            var is_visible: bool = not fog or visible.has(cell)
            result["tiles"].append({
                "pos":cell,
                "kind":str(state["terrain"][y][x]) if is_known else "unknown",
                "visible":is_visible,"explored":is_known
            })
    for unit in state.get("units",[]):
        if int(unit.get("hp",0)) <= 0:
            continue
        var cell: Vector2i = unit["pos"]
        var faction: int = int(unit.get("faction",-1))
        if faction != viewer and fog and not visible.has(cell):
            continue
        result["units"].append({"pos":cell,"faction":faction,"own":faction==viewer})
    if state.has("economy"):
        for site in state["economy"]["sites"]:
            var cell: Vector2i = site["pos"]
            if fog and not explored.has(cell):
                continue
            var owner: int = int(site["owner"]) if not fog or visible.has(cell) or int(site["owner"]) == viewer else -1
            result["sites"].append({"pos":cell,"owner":owner})
    if state.has("control"):
        for node in state["control"]["nodes"]:
            var cell: Vector2i = node["pos"]
            if fog and not explored.has(cell):
                continue
            var owner: int = int(node["owner"]) if not fog or visible.has(cell) else -1
            result["nodes"].append({"pos":cell,"owner":owner})
    # The alert feed uses only friendly units and sight-approved site markers.
    # This snapshot is cached alongside terrain, never on camera panning.
    if state.has("camps"):
        result["camps"]=CampOverlay.snapshots(state,viewer,visible)
    result["alerts"] = TacticalAlerts.build(state,viewer,vs_ai).get("markers",[])
    return result

static func _legacy_sites(state: Dictionary, viewer: int = 0) -> Array:
    var result: Array = []
    if viewer not in [0,1] or not state.has("economy"):
        return result
    var economy: Dictionary = state["economy"]
    var fog: bool = ReviewVisibility.fog_active(state)
    var visible: Dictionary = Visibility.visible_cells(state,viewer) if fog else {}
    var explored: Dictionary = Visibility.explored_cells(state,viewer) if fog else {}
    var modern: bool = bool(economy.get("modern",false))
    var grid_size: Vector2i = Rules.map_size(state.get("terrain",[]))
    var revenue: int = Economy.MODERN_CITY_INCOME if modern else Economy.CITY_INCOME
    # Independent reference for the explicit presentation field. Preserve
    # the per-site scan and exact whole-dictionary parity; do not copy
    # the candidate's phase or ignore keys to make the oracle pass.
    var winner: Variant = state.get("winner",-1)
    var turn_side: Variant = state.get("faction",-1)
    var phase: String = "unavailable"
    if winner is int:
        if winner in [0,1]:
            phase = "review"
        elif winner==-1 and turn_side is int and turn_side in [0,1] and state.get("units") is Array:
            phase = "active"
    for site in economy.get("sites",[]):
        if not site is Dictionary or not site.get("pos") is Vector2i:
            continue
        var cell: Vector2i = site["pos"]
        var real_owner: int = int(site.get("owner",-1))
        if fog and not explored.has(cell) and real_owner != viewer:
            continue
        var owner_known: bool = not fog or visible.has(cell) or real_owner == viewer
        var public_owner: int = real_owner if owner_known else -2
        var kind: String = str(site.get("kind",""))
        var item: Dictionary = {
            "pos":cell, "kind":kind, "owner":public_owner, "action_phase":phase,
            "owner_known":owner_known,"income":revenue if kind == "city" else 0,
            "status":"city" if kind == "city" else "unknown",
            "caption":"", "capture_pending":false,
            "visual_command_city":CommandArt.is_visual_command_city(kind,cell,grid_size),
            "visual_infantry_barracks":kind=="factory",
            "visual_level":clampi(int(site.get("visual_level",1)),1,3)
        }
        if phase!="active":
            item["status"] = "city" if kind == "city" else "wait"
            result.append(item)
            continue
        # Fixtures have full-health line infantry and no completed turns.
        # Keep exact numeric and presentation checks independent of the UI.
        if owner_known and real_owner != viewer:
            # Infantry captures both cities AND military production sites.
            for unit in state.get("units",[]):
                if unit is Dictionary and int(unit.get("hp",0)) > 0 and int(unit.get("faction",-1)) == viewer and unit.get("pos") == cell and Economy.can_capture(unit):
                    item["capture_pending"] = true
                    item["capture_cell"] = cell
                    item["capture_left"] = 20
                    item["capture_strength"] = 10
                    item["caption"] = "Captura 0/20 · Faltan 2 turnos"
                    item["status"] = "capture"
                    break
        elif kind != "city" and real_owner == viewer:
            item["status"] = Sites._own_factory_status(state,site,viewer,modern)
            match str(item["status"]):
                "ready":
                    item["caption"] = "Producción disponible"
                "used":
                    item["caption"] = "Ya produjo este turno"
                "wait":
                    item["caption"] = "Esperando turno"
                "funds":
                    item["caption"] = "Fondos insuficientes"
                "blocked":
                    item["caption"] = "Producción bloqueada"
                _:
                    item["caption"] = "Instalación propia"
        result.append(item)
    return result

func _percentile(samples:Array[float],p:float)->float:
    var sorted:Array[float]=samples.duplicate()
    sorted.sort()
    if p==0.5 and sorted.size()%2==0:
        return (sorted[sorted.size()/2-1]+sorted[sorted.size()/2])*0.5
    return sorted[clampi(ceili(float(sorted.size())*p)-1,0,sorted.size()-1)]

func _fixture(dims:Vector2i,count:int)->Dictionary:
    var map:Array=[]
    for y in range(dims.y):
        var row:Array=[]
        for x in range(dims.x):
            row.append("forest" if (x*7+y*13)%11==0 else "plain")
        map.append(row)
    var army:Array=[]
    for side in [0,1]:
        for n in range(count/2):
            var half_width:int=dims.x/2
            var cell:=Vector2i(n%half_width+(half_width if side==1 else 0),n/half_width)
            if side==1:
                cell.y=dims.y-1-cell.y
            map[cell.y][cell.x]="plain"
            var unit:Dictionary=Roles.make_unit("%d_%d"%[side,n],side,cell,"line")
            unit["vision"]=1+n%3
            army.append(unit)
    var state:Dictionary=Session.start(army,map,0,true,true,true,true)
    assert(state.has("economy") and state.has("control"))
    for side in [0,1]:
        var history:Array=state["explored"][str(side)]
        # Include historical but not current sight in a deterministic way.
        for y in range(dims.y):
            var cell:=Vector2i((y*3+side)%dims.x,y)
            if not history.has(cell):
                history.append(cell)
    return state

func _check_shared_sight()->void:
    var projections:int=0
    var pairs:int=0
    for dims in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        var dense:int=48 if dims.x==10 else (128 if dims.x==24 else 256)
        for count in [12,dense]:
            var state:Dictionary=_fixture(dims,count)
            var before_samples:Array[float]=[]
            var after_samples:Array[float]=[]
            for variant in range(3):
                var sample:Dictionary=state.duplicate(true)
                if variant==1:
                    sample["fog_enabled"]=false
                elif variant==2:
                    sample["winner"]=1
                var frozen:Dictionary=sample.duplicate(true)
                for viewer in [0,1]:
                    var old_sites:Array=_legacy_sites(sample,viewer)
                    assert(Sites.snapshots(sample,viewer)==old_sites)
                    for vs_ai in [false,true]:
                        var old:Dictionary=_legacy_minimap(sample,viewer,vs_ai)
                        assert(Mini.safe_snapshot(sample,viewer,vs_ai)==old)
                        projections+=1
                    if variant==0:
                        for repeat in range(4):
                            var before_ticks:int=0
                            var after_ticks:int=0
                            for arm in ([0,1,1,0] if repeat%2==0 else [1,0,0,1]):
                                var started:int=Time.get_ticks_usec()
                                if arm==0:
                                    var baseline:Dictionary=_legacy_minimap(sample,viewer,false)
                                    var sites:Array=_legacy_sites(sample,viewer)
                                    before_ticks+=Time.get_ticks_usec()-started
                                    assert(baseline["size"]==dims and sites==old_sites)
                                else:
                                    var actual:Dictionary=Mini.safe_snapshot(sample,viewer,false)
                                    var sites:Array=Sites.snapshots(sample,viewer)
                                    after_ticks+=Time.get_ticks_usec()-started
                                    assert(actual["size"]==dims and sites==old_sites)
                            before_samples.append(before_ticks/2.0)
                            after_samples.append(after_ticks/2.0)
                            pairs+=1
                assert(sample==frozen)
            print("UI_SIGHT_AB "+JSON.stringify({"map":str(dims),"units":count,"pairs":before_samples.size(),"reference_median_us":_percentile(before_samples,0.5),"shared_median_us":_percentile(after_samples,0.5),"reference_p95_us":_percentile(before_samples,0.95),"shared_p95_us":_percentile(after_samples,0.95)}))
    assert(projections==72 and pairs==48)
    print("PASS UI shared sight: 72 exact minimap projections, 36 site projections, 48 paired samples, active and terminal privacy")

# Public relay coordinates do not imply current owner visibility. Terminal
# review may reveal owners, but malformed winners and active save restore
# must never unlock that presentation boundary.
func _check_objectives_review()->void:
    var checks:int=0
    var restores:int=0
    var hidden_checks:int=0
    for dims in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        var terrain:Array=[]
        for y in range(dims.y):
            var row:Array=[]
            for x in range(dims.x):
                row.append("plain")
            terrain.append(row)
        var army:Array=[Roles.make_unit("A",0,Vector2i(0,0),"line"),
            Roles.make_unit("X",1,dims-Vector2i.ONE,"line")]
        for unit in army:
            unit["vision"]=1
        for side in [0,1]:
            var active:Dictionary=Session.start(army,terrain,side,true,true,true)
            assert(active.has("control") and active.has("economy"))
            active["control"]["scores"][side]=active["control"]["target"]-1
            active["control"]["nodes"][0]["owner"]=side
            var snapshot:Dictionary=active.duplicate(true)
            var encoded:String=Codec.encode(active)
            assert(not encoded.is_empty())
            var result:Dictionary=Session.end_turn(active)
            assert(result["valid"] and result["state"]["winner"]==side)
            var terminal:Dictionary=result["state"]
            var terminal_snapshot:Dictionary=terminal.duplicate(true)
            var terminal_encoded:String=Codec.encode(terminal)
            assert(not terminal_encoded.is_empty())
            for viewer in [0,1]:
                var baseline:Dictionary=Radar.build(active,viewer)
                var visible:Dictionary=Visibility.visible_cells(active,viewer)
                assert(baseline["valid"] and baseline["relays"].size()==active["control"]["nodes"].size())
                var hidden:int=0
                for i in range(baseline["relays"].size()):
                    var node:Dictionary=active["control"]["nodes"][i]
                    var relay:Dictionary=baseline["relays"][i]
                    assert(relay["pos"]==node["pos"])
                    assert(relay["owner"]==(node["owner"] if visible.has(node["pos"]) else -2))
                    if not visible.has(node["pos"]):
                        assert(relay["status"]=="Control sin confirmar")
                        hidden+=1
                assert(hidden>0)
                checks+=1
                var altered:Dictionary=active.duplicate(true)
                for node in altered["control"]["nodes"]:
                    if not visible.has(node["pos"]):
                        node["owner"]=(int(node["owner"])+2)%3-1
                assert(Radar.build(altered,viewer)["relays"]==baseline["relays"])
                hidden_checks+=1
                for invalid in [2,"1"]:
                    var malformed:Dictionary=active.duplicate(true)
                    malformed["winner"]=invalid
                    var malformed_snapshot:Dictionary=malformed.duplicate(true)
                    var masked:Dictionary=Radar.build(malformed,viewer)
                    assert(masked["relays"]==baseline["relays"])
                    assert(masked["details"]==baseline["details"])
                    assert(malformed==malformed_snapshot)
                    checks+=1
                var review:Dictionary=Radar.build(terminal,viewer)
                var mini:Dictionary=Mini.safe_snapshot(terminal,viewer)
                assert(review["relays"].size()==terminal["control"]["nodes"].size())
                assert(review["relays"].size()==mini["nodes"].size())
                assert(review["details"].begins_with("Victoria conseguida." if viewer==side else "Batalla terminada."))
                for i in range(review["relays"].size()):
                    var node:Dictionary=terminal["control"]["nodes"][i]
                    var relay:Dictionary=review["relays"][i]
                    assert(relay["pos"]==node["pos"] and relay["owner"]==node["owner"])
                    assert(relay["pos"]==mini["nodes"][i]["pos"] and relay["owner"]==mini["nodes"][i]["owner"])
                    assert(relay["status"]!="Control sin confirmar")
                checks+=1
                assert(Radar.build(Codec.decode(encoded),viewer)==baseline)
                assert(Radar.build(Codec.decode(terminal_encoded),viewer)==review)
                restores+=2
            assert(active==snapshot and terminal==terminal_snapshot)
            assert(Codec.encode(active)==encoded and Codec.encode(terminal)==terminal_encoded)
    assert(checks==48 and restores==24 and hidden_checks==12)
    print("PASS objectives terminal review: 48 views, 24 restored snapshots, 12 hidden ownership adversaries")
