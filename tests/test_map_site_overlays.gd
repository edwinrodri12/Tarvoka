extends SceneTree

const Roles = preload("res://scripts/core/UnitRoles.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const SiteData = preload("res://scripts/ui/SiteOverlayData.gd")
const SitePaint = preload("res://scripts/ui/SiteOverlayPainter.gd")
const SiteInteraction = preload("res://scripts/ui/SiteInteractionData.gd")
const SiteCard = preload("res://scripts/ui/BuildingInfoPanel.gd")
const SiteBar = preload("res://scripts/ui/SiteActionBar.gd")
const Dossier = preload("res://scripts/ui/UnitDossierData.gd")
const Inspector = preload("res://scripts/ui/InspectionData.gd")
const Board = preload("res://scripts/ui/TouchBoard.gd")
const Iso = preload("res://scripts/ui/IsoProjection.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")

func _initialize() -> void:
    call_deferred("_run")

static func _at(markers: Array, position: Vector2i) -> Dictionary:
    for marker in markers:
        if marker is Dictionary and marker.get("pos") == position:
            return marker
    return {}

func _run() -> void:
    var terrain: Array = Scenarios.terrain(0)
    var state: Dictionary = Session.start(Roles.experimental_armies(),terrain,0,false,false,true)
    var original: Dictionary = state.duplicate(true)
    var factory := Vector2i(0,3)
    var city := Vector2i(3,4)
    var rival_city := Vector2i(7,1)
    var sites: Array = SiteData.snapshots(state)
    assert(sites.size() == state["economy"]["sites"].size())
    assert(_at(sites,factory)["status"] == "ready")
    assert(_at(sites,factory)["owner"] == 0)
    assert(SitePaint.status_symbol(_at(sites,factory)) == "+")
    assert(_at(sites,city)["kind"] == "city")
    assert(int(_at(sites,city)["income"]) == Economy.CITY_INCOME)
    assert(SitePaint.selected_caption(_at(sites,city)).contains("+100"))
    assert(SitePaint.owner_tint(-1) != SitePaint.owner_tint(-2))
    assert(state == original)
    var taken: Dictionary = state.duplicate(true)
    var used_factory: Dictionary = Economy.site_at(taken["economy"],factory)
    used_factory["produced_turn"] = int(taken["economy"]["turn"])
    assert(_at(SiteData.snapshots(taken),factory)["status"] == "used")
    assert(SitePaint.status_symbol(_at(SiteData.snapshots(taken),factory)) == "-")
    var poor: Dictionary = state.duplicate(true)
    poor["economy"]["credits"][0] = 0
    assert(_at(SiteData.snapshots(poor),factory)["status"] == "funds")
    var occupied: Dictionary = state.duplicate(true)
    occupied["units"].append(Roles.make_unit("K",0,factory,"line"))
    assert(_at(SiteData.snapshots(occupied),factory)["status"] == "blocked")
    var alternate: Dictionary = state.duplicate(true)
    alternate["faction"] = 1
    assert(_at(SiteData.snapshots(alternate),factory)["status"] == "wait")

    var capture_state: Dictionary = Session.start([
        Roles.make_unit("A",0,city,"line"),
        Roles.make_unit("X",1,Vector2i(8,5),"line")
    ],terrain,0,false,false,true)
    var before: Dictionary = capture_state.duplicate(true)
    var marker: Dictionary = _at(SiteData.snapshots(capture_state),city)
    assert(marker["status"] == "capture" and marker["capture_pending"])
    assert(SitePaint.status_symbol(marker) == "!")
    assert(SitePaint.selected_caption(marker).contains("Captura"))
    var city_data: Dictionary = Dossier.inspect(capture_state,"","",Vector2i(-1,-1),city)
    assert(str(city_data["stats"][1]["value"]) == "Al fin de turno")
    assert(capture_state == before)
    # Capture by points (Edwin, 21-dic): half per phase, owned after two.
    var halfway: Dictionary = Session.end_turn(capture_state)
    assert(halfway["valid"] and Economy.site_at(halfway["state"]["economy"],city)["owner"] == -1)
    var captured: Dictionary = Session.end_turn(Session.end_turn(halfway["state"])["state"])
    assert(captured["valid"])
    assert(Economy.site_at(captured["state"]["economy"],city)["owner"] == 0)
    assert(not bool(_at(SiteData.snapshots(captured["state"]),city)["capture_pending"]))
    var enemy_factory := Vector2i(9,3)
    var factory_capture: Dictionary = Session.start([
        Roles.make_unit("A",0,enemy_factory,"line"),
        Roles.make_unit("X",1,Vector2i(8,5),"line")
    ],terrain,0,false,false,true)
    var factory_marker: Dictionary = _at(SiteData.snapshots(factory_capture),enemy_factory)
    assert(factory_marker["capture_pending"] and factory_marker["status"] == "capture")
    var dossier: Dictionary = Dossier.inspect(factory_capture,"","",Vector2i(-1,-1),enemy_factory)
    assert(str(dossier["stats"][0]["value"]) == "Al fin de turno")
    var completed: Dictionary = Session.end_turn(Session.end_turn(Session.end_turn(factory_capture)["state"])["state"])
    assert(completed["valid"])
    assert(int(Economy.site_at(completed["state"]["economy"],enemy_factory)["owner"]) == 0)

    # Enemy production state and ownership must not be leaked from a
    # previously explored (but now unobserved) city or enemy factory.
    var fogged: Dictionary = Session.start([
        Roles.make_unit("A",0,Vector2i(1,2),"line"),
        Roles.make_unit("X",1,Vector2i(8,5),"line")
    ],terrain,0,true,false,true)
    var dark: Dictionary = fogged.duplicate(true)
    assert(_at(SiteData.snapshots(fogged),rival_city).is_empty())
    fogged["explored"]["0"].append(rival_city)
    var remembered: Dictionary = _at(SiteData.snapshots(fogged),rival_city)
    assert(remembered["kind"] == "city")
    assert(remembered["owner"] == -2)
    assert(not remembered["owner_known"])
    assert(remembered["status"] == "city")
    assert(not str(remembered).contains("Rival"))
    # The current owner does not matter unless a scouting unit observes it.
    var remote: Dictionary = fogged.duplicate(true)
    var rival_site: Dictionary = Economy.site_at(remote["economy"],rival_city)
    rival_site["owner"] = -1
    assert(_at(SiteData.snapshots(remote),rival_city) == remembered)
    assert(fogged["units"] == dark["units"])

    var board = Board.new()
    board.ai_enabled = false
    board.size = Vector2(880,640)
    root.add_child(board)
    board.new_game(0,false,false,false,true,true)
    var match_snapshot: Dictionary = board.state.duplicate(true)
    var baseline: Array = board.site_overlay_snapshots()
    assert(not baseline.is_empty())
    var site_change: Dictionary = board.state.duplicate(true)
    var site_modified: Dictionary = Economy.site_at(site_change["economy"],factory)
    site_modified["produced_turn"] = int(site_change["economy"]["turn"])
    board.state = site_change
    assert(_at(board.site_overlay_snapshots(),factory)["status"] == "used")
    assert(board.state == site_change)
    board.state = match_snapshot
    board.inspected_cell = city
    board.queue_redraw()
    await process_frame
    assert(board.site_overlay_snapshots().size() == baseline.size())
    board.set_isometric(true)
    board.queue_redraw()
    await process_frame
    assert(board.state == match_snapshot)
    assert(board.screen_cell(Iso.center(city,board.size,board.iso_zoom,board.iso_pan,board.map_dimensions())) == city)
    # Markers always follow tile hitboxes, never become clickable fake units.
    board.queue_free()
    _check_targeted_projection()
    _check_factory_inspection_text()
    _check_capture_index()
    _check_marker_presentation_phase()
    _check_typed_site_authority()
    _check_capturer_ready_flags()
    _check_shared_site_widget_authority()
    _check_painter_authority()
    _check_painter_valid_parity()
    print("PASS map site overlays: owner visibility, city income, end-turn capture, true factory status, classic and iso render")
    quit(0)

# Existing public all-site projection is the comparison oracle. Targeted
# lookup must preserve first PUBLIC match even on duplicate malformed sites,
# with no retained references to state or changes in fog and factory status.
func _check_targeted_projection()->void:
    var comparisons:int=0
    var pairs:int=0
    var duplicate_checks:int=0
    for dims in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        var terrain:Array=[]
        for y in range(dims.y):
            var row:Array=[]
            for x in range(dims.x):
                row.append("water" if y==0 else "plain")
            terrain.append(row)
        var economic:Dictionary=Economy.create(terrain,true)
        assert(economic["sites"].size()==16)
        var reserved:Dictionary={}
        for site in economic["sites"]:
            reserved[site["pos"]]=true
        var count:int=48 if dims.x==10 else (128 if dims.x==24 else 248)
        var army:Array=[]
        for y in range(1,dims.y):
            for x in range(dims.x):
                var cell:=Vector2i(x,y)
                if reserved.has(cell) or army.size()>=count:
                    continue
                var unit:Dictionary=Roles.make_unit("U%d"%army.size(),army.size()%2,cell,"line")
                unit["vision"]=1
                army.append(unit)
        assert(army.size()==count)
        var previous:Array[float]=[]
        var targeted:Array[float]=[]
        for side in [0,1]:
            var base:Dictionary=Session.start(army,terrain,side,true,true,true,true)
            var sites:Array=base["economy"]["sites"]
            var probes:Array=[]
            for site in sites:
                probes.append(site["pos"])
            var empty:=Vector2i(1,0)
            assert(not reserved.has(empty))
            probes.append(empty)
            probes.append(Vector2i(-1,-1))
            var own:Vector2i=Vector2i.ZERO
            var remote:Vector2i=Vector2i.ZERO
            for site in sites:
                if site["kind"]=="factory":
                    if site["owner"]==side:
                        own=site["pos"]
                    else:
                        remote=site["pos"]
            for mode in range(4):
                var state:Dictionary=base.duplicate(true)
                if mode==1:
                    state["fog_enabled"]=false
                elif mode==2:
                    state["winner"]=1-side
                elif mode==3:
                    state["explored"][str(side)].append(remote)
                var frozen:Dictionary=state.duplicate(true)
                var full:Array=SiteData.snapshots(state,side)
                for cell in probes:
                    var expected:Dictionary=_at(full,cell)
                    var actual:Dictionary=SiteData.snapshot_at(state,cell,side)
                    assert(actual==expected)
                    actual["sentinel"]=true
                    assert(SiteData.snapshot_at(state,cell,side)==expected)
                    comparisons+=1
                assert(state==frozen)
                if mode in [0,1]:
                    for repeat in range(4):
                        var old_ticks:int=0
                        var new_ticks:int=0
                        for arm in ([0,1,1,0] if repeat%2==0 else [1,0,0,1]):
                            var started:int=Time.get_ticks_usec()
                            var found:Array=[]
                            for cell in [own,remote,empty]:
                                found.append(_at(SiteData.snapshots(state,side),cell) if arm==0 else SiteData.snapshot_at(state,cell,side))
                            if arm==0:
                                old_ticks+=Time.get_ticks_usec()-started
                            else:
                                new_ticks+=Time.get_ticks_usec()-started
                            assert(found==[_at(full,own),_at(full,remote),{}])
                        previous.append(old_ticks/2.0)
                        targeted.append(new_ticks/2.0)
                        pairs+=1
            # Malformed duplicate sites: preserve first public match, even
            # when one hidden entry precedes a friendly entry at that cell.
            var duplicate:Dictionary=base.duplicate(true)
            var duplicate_site:Dictionary=Economy.site_at(duplicate["economy"],remote).duplicate(true)
            duplicate_site["owner"]=side
            duplicate["economy"]["sites"].append(duplicate_site)
            var frozen_duplicate:Dictionary=duplicate.duplicate(true)
            for mode in [false,true]:
                duplicate["fog_enabled"]=mode
                var expected:Dictionary=_at(SiteData.snapshots(duplicate,side),remote)
                assert(SiteData.snapshot_at(duplicate,remote,side)==expected)
                assert(not expected.is_empty())
                duplicate_checks+=1
            assert(duplicate==frozen_duplicate)
        previous.sort()
        targeted.sort()
        var n:int=previous.size()
        print("SITE_TARGET_AB "+JSON.stringify({"map":str(dims),"units":count,"pairs":n,"full_median_us":(previous[n/2-1]+previous[n/2])*0.5,"target_median_us":(targeted[n/2-1]+targeted[n/2])*0.5}))
    assert(comparisons==432 and pairs==48 and duplicate_checks==12)
    print("PASS targeted site projection: 432 exact markers, 12 duplicate cases, 48 paired samples and detached results")

# The textual fallback must agree with the actual map marker and never
# advertise production while blocked, broke, off-turn or terminal.
func _check_factory_inspection_text()->void:
    var checks:int=0
    var adversaries:int=0
    var terrain:Array=Scenarios.terrain(0)
    var invalid:=Vector2i(-1,-1)
    var texts:Array=["Lista para producir","Ya produjo este turno",
        "Esperando turno","Fondos insuficientes","Producción bloqueada",
        "Partida terminada · Producción cerrada"]
    var statuses:Array=["ready","used","wait","funds","blocked","wait"]
    for modern in [false,true]:
        for side in [0,1]:
            var own:=Vector2i(0 if side==0 else 9,3)
            var enemy:=Vector2i(9 if side==0 else 0,3)
            for fog in [false,true]:
                var base:Dictionary=Session.start([
                    Roles.make_unit("A",side,own+Vector2i(1 if side==0 else -1,0),"line"),
                    Roles.make_unit("X",1-side,enemy+Vector2i(-1 if side==0 else 1,0),"line")
                ],terrain,side,fog,false,true,modern)
                for mode in range(6):
                    var state:Dictionary=base.duplicate(true)
                    match mode:
                        1: Economy.site_at(state["economy"],own)["produced_turn"]=state["economy"]["turn"]
                        2: state["faction"]=1-side
                        3: state["economy"]["credits"][side]=0
                        4: state["units"].append(Roles.make_unit("BLOCK",side,own,"line"))
                        5: state["winner"]=side
                    var frozen:Dictionary=state.duplicate(true)
                    var marker:Dictionary=SiteData.snapshot_at(state,own,side)
                    assert(marker["status"]==statuses[mode])
                    assert(SiteData.owned_factory_status(state,own,side)==statuses[mode])
                    var card:Dictionary=Inspector.inspect(state,"","",invalid,own,side)
                    assert(card["kind"]=="building" and str(card["body"]).contains(texts[mode]))
                    assert(str(card["body"]).contains("elige unidad en Opciones")==(mode==0))
                    assert(SiteData.owned_factory_status(state,enemy,side)=="unknown")
                    assert(state==frozen)
                    checks+=1
                if fog:
                    base["explored"][str(side)].append(enemy)
                    assert(not Visibility.visible_cells(base,side).has(enemy))
                    var hidden:Dictionary=Inspector.inspect(base,"","",invalid,enemy,side)
                    assert(hidden["kind"]=="building" and str(hidden["title"]).contains("sin confirmar"))
                    var changed:Dictionary=base.duplicate(true)
                    changed["economy"]["credits"][1-side]=0
                    Economy.site_at(changed["economy"],enemy)["produced_turn"]=changed["economy"]["turn"]
                    assert(Inspector.inspect(changed,"","",invalid,enemy,side)==hidden)
                    assert(SiteData.owned_factory_status(changed,enemy,side)=="unknown")
                    adversaries+=1
    assert(checks==48 and adversaries==4)
    print("PASS factory inspection truth: 48 own status cards, 4 hidden production adversaries, no battle mutation")

# Independent oracle for the prior per-site scan. Test all public markers
# and targeted queries with capturers, non-capturers, dead units and both
# viewers. Closed/invalid phases must not advertise future actions.
func _check_capture_index() -> void:
    var checked: int = 0
    var closed: int = 0
    var witnessed: int = 0
    var malformed: int = 0
    for modern in [false,true]:
        for side in [0,1]:
            for fog in [false,true]:
                var terrain: Array = Scenarios.terrain(0)
                var state: Dictionary = Session.start([
                    Roles.make_unit("A",side,Vector2i(3,4),"line"),
                    Roles.make_unit("X",1-side,Vector2i(8,5),"line")
                ],terrain,side,fog,false,true,modern)
                var n: int = 0
                var occupied_cells: Dictionary = {}
                for unit in state["units"]:
                    occupied_cells[unit["pos"]] = true
                for site in state["economy"]["sites"]:
                    var position: Vector2i = site["pos"]
                    if site["owner"]==side or occupied_cells.has(position) or terrain[position.y][position.x]=="water":
                        continue
                    var unit: Dictionary = Roles.make_unit("P%d"%n,side,position,"line" if n%3!=1 else "tank")
                    occupied_cells[position] = true
                    if n%3==2:
                        unit["hp"]=0
                    state["units"].append(unit)
                    n+=1
                state=Visibility.update_exploration(state)
                var frozen: Dictionary=state.duplicate(true)
                var markers: Array=SiteData.snapshots(state,side)
                for marker in markers:
                    var cell: Vector2i=marker["pos"]
                    var site: Dictionary=Economy.site_at(state["economy"],cell)
                    var expected: bool=false
                    if site["owner"]!=side:
                        for unit in state["units"]:
                            if unit is Dictionary and int(unit.get("hp",0))>0 and int(unit.get("faction",-1))==side and unit.get("pos")==cell and Economy.can_capture(unit):
                                expected=true
                                break
                    assert(marker["capture_pending"]==expected)
                    assert((marker["status"]=="capture")==expected)
                    assert(SiteData.snapshot_at(state,cell,side)==marker)
                    if expected:
                        witnessed+=1
                    checked+=1
                assert(state==frozen)
                for invalid in [0,1,2,"-1",false]:
                    var ended: Dictionary=state.duplicate(true)
                    ended["winner"]=invalid
                    var before: Dictionary=ended.duplicate(true)
                    for marker in SiteData.snapshots(ended,side):
                        assert(not marker["capture_pending"])
                        assert(marker["status"] in ["city","wait"])
                        assert(marker["caption"].is_empty())
                        assert(SiteData.snapshot_at(ended,marker["pos"],side)==marker)
                    assert(ended==before)
                    closed+=1
                for invalid_faction in [-1,2,"0",false]:
                    var invalid_state: Dictionary = state.duplicate(true)
                    invalid_state["faction"]=invalid_faction
                    var original: Dictionary=invalid_state.duplicate(true)
                    for marker in SiteData.snapshots(invalid_state,side):
                        assert(not marker["capture_pending"] and marker["status"] in ["city","wait"])
                        assert(SiteData.snapshot_at(invalid_state,marker["pos"],side)==marker)
                    assert(invalid_state==original)
                    malformed+=1
    var malformed_containers: int = 0
    for invalid in [null,[],false,"sites",7]:
        var bad: Dictionary = {"economy":invalid}
        var original: Dictionary = bad.duplicate(true)
        assert(SiteData.snapshots(bad).is_empty())
        assert(SiteData.snapshot_at(bad,Vector2i.ZERO).is_empty())
        assert(SiteData.owned_factory_status(bad,Vector2i.ZERO,0)=="unknown")
        assert(bad==original)
        bad={"economy":{"sites":invalid}}
        if invalid is Array:
            continue
        original=bad.duplicate(true)
        assert(SiteData.snapshots(bad).is_empty())
        assert(SiteData.snapshot_at(bad,Vector2i.ZERO).is_empty())
        assert(SiteData.owned_factory_status(bad,Vector2i.ZERO,0)=="unknown")
        assert(bad==original)
        malformed_containers+=1
    assert(checked>0 and witnessed>0 and closed==40 and malformed==32 and malformed_containers==4)
    print("PASS site capture index: %d exact public markers, %d capture witnesses, 40 closed phases, 32 invalid factions, 9 malformed containers, no mutation"%[checked,witnessed])

# Ownership flags survive review; actionable badges and future income
# captions do not. Both map renderers use the same pure symbol helper.
func _check_marker_presentation_phase() -> void:
    var count: int = 0
    for side in [0,1]:
        var own := Vector2i(0 if side==0 else 9,3)
        var city := Vector2i(3,4)
        for fog in [false,true]:
            var state: Dictionary = Session.start([
                Roles.make_unit("A",side,city,"line"),
                Roles.make_unit("X",1-side,Vector2i(5,6),"line")
            ],Scenarios.terrain(0),side,fog,false,true)
            for winner in [-1,0,1,2,"-1",false]:
                var copy: Dictionary = state.duplicate(true)
                copy["winner"] = winner
                var frozen: Dictionary = copy.duplicate(true)
                var phase: String = "active" if winner is int and winner==-1 else ("review" if winner is int and winner in [0,1] else "unavailable")
                for cell in [own,city]:
                    var marker: Dictionary=SiteData.snapshot_at(copy,cell,side)
                    assert(not marker.is_empty() and marker["action_phase"]==phase)
                    assert(marker["owner_known"])
                    var symbol: String=SitePaint.status_symbol(marker)
                    var caption: String=SitePaint.selected_caption(marker)
                    if phase=="active":
                        assert(not symbol.is_empty())
                    else:
                        assert(symbol.is_empty())
                        assert(caption==("Solo revisión" if phase=="review" else "Acciones no disponibles"))
                    assert(marker==_at(SiteData.snapshots(copy,side),cell))
                    count+=1
                assert(copy==frozen)
    # A stale status and capture flag cannot override an explicit closed phase.
    for phase in ["review","unavailable","invalid"]:
        for kind in ["city","factory"]:
            var marker: Dictionary={"kind":kind,"status":"ready","capture_pending":true,"action_phase":phase,"income":100}
            assert(SitePaint.status_symbol(marker).is_empty())
            assert(not SitePaint.selected_caption(marker).contains("turno"))
            count+=1
    assert(count==54)
    var invalid_rosters: int=0
    var selected_rosters: int=0
    for side in [0,1]:
        var own := Vector2i(0 if side==0 else 9,3)
        var city := Vector2i(3,4)
        for fog in [false,true]:
            var base: Dictionary=Session.start([
                Roles.make_unit("A",side,city,"line"),
                Roles.make_unit("X",1-side,Vector2i(5,6),"line")
            ],Scenarios.terrain(0),side,fog,false,true)
            for invalid in [null,{},false,"army"]:
                for winner in [-1,side]:
                    var bad: Dictionary=base.duplicate(true)
                    bad["units"]=invalid
                    bad["winner"]=winner
                    var frozen: Dictionary=bad.duplicate(true)
                    var phase: String="unavailable" if winner==-1 else "review"
                    assert(SiteData.action_phase(bad)==phase)
                    for cell in [own,city]:
                        var marker: Dictionary=SiteData.snapshot_at(bad,cell,side)
                        assert(not marker.is_empty() and marker["action_phase"]==phase)
                        assert(not marker["capture_pending"] and SitePaint.status_symbol(marker).is_empty())
                        assert(SitePaint.selected_caption(marker)==("Solo revisión" if phase=="review" else "Acciones no disponibles"))
                        assert(marker==_at(SiteData.snapshots(bad,side),cell))
                        var selected: Dictionary=SiteInteraction.describe(bad,cell,side)
                        assert(selected["valid"] and selected["action_phase"]==phase)
                        assert(selected["owner"]==marker["owner"] and selected["status"]==marker["status"])
                        assert(not selected["production"] and not selected["capture_pending"])
                        assert(selected["capturers"].is_empty() and selected["capturer_count"]==0)
                        if cell==city:
                            assert(str(selected["detail"]).contains("Ingreso base:"))
                            assert(not str(selected["detail"]).contains("al iniciar turno"))
                        invalid_rosters+=1
                        selected_rosters+=1
                    assert(bad==frozen)
    assert(invalid_rosters==64 and selected_rosters==64)
    print("PASS site marker presentation phase: 48 public markers, 6 contradictory glyphs denied, 64 malformed-roster markers, ownership preserved")
    print("PASS shared selected site phase: 64 malformed-roster projections, read-only income and no action authority")

# A malformed owner cannot masquerade as allied and bypass unexplored
# fog. Keep known map locations but never disclose a fabricated owner.
func _check_typed_site_authority() -> void:
    var owner_cases: int=0
    var capture_cases: int=0
    var production_cases: int=0
    var geometry_cases: int=0
    for side in [0,1]:
        var own := Vector2i(0 if side==0 else 9,3)
        var rival := Vector2i(9 if side==0 else 0,3)
        var city := Vector2i(3,4)
        var state: Dictionary=Session.start([
            Roles.make_unit("A",side,own+Vector2i(1 if side==0 else -1,0),"line"),
            Roles.make_unit("X",1-side,rival+Vector2i(-1 if side==0 else 1,0),"line")
        ],Scenarios.terrain(0),side,true,false,true)
        assert(not Visibility.visible_cells(state,side).has(rival))
        assert(not Visibility.explored_cells(state,side).has(rival))
        for invalid in [str(side),float(side),bool(side),null,2,-3]:
            var bad: Dictionary=state.duplicate(true)
            Economy.site_at(bad["economy"],rival)["owner"]=invalid
            var frozen: Dictionary=bad.duplicate(true)
            assert(SiteData.snapshot_at(bad,rival,side).is_empty())
            assert(_at(SiteData.snapshots(bad,side),rival).is_empty())
            assert(SiteInteraction.describe(bad,rival,side).is_empty())
            assert(SiteData.owned_factory_status(bad,rival,side)=="unknown")
            assert(bad==frozen)
            bad["explored"][str(side)].append(rival)
            frozen=bad.duplicate(true)
            var remembered: Dictionary=SiteData.snapshot_at(bad,rival,side)
            assert(remembered["owner"]==-2 and not remembered["owner_known"])
            assert(not remembered["capture_pending"] and remembered["status"]=="unknown")
            assert(remembered==_at(SiteData.snapshots(bad,side),rival))
            var remembered_info: Dictionary=SiteInteraction.describe(bad,rival,side)
            assert(remembered_info["owner"]==-2 and not remembered_info["owner_known"])
            assert(not remembered_info["friendly"] and not remembered_info["production"] and not remembered_info["capture_pending"])
            assert(bad==frozen)
            bad["fog_enabled"]=false
            bad["units"][0]["pos"]=rival
            frozen=bad.duplicate(true)
            var occupied: Dictionary=SiteData.snapshot_at(bad,rival,side)
            assert(occupied["owner"]==-2 and not occupied["owner_known"])
            assert(not occupied["capture_pending"] and occupied["status"]=="unknown")
            assert(occupied==_at(SiteData.snapshots(bad,side),rival))
            var occupied_info: Dictionary=SiteInteraction.describe(bad,rival,side)
            assert(occupied_info["owner"]==-2 and not occupied_info["owner_known"])
            assert(not occupied_info["friendly"] and not occupied_info["production"] and not occupied_info["capture_pending"])
            assert(bad==frozen)
            owner_cases+=3
        var capture: Dictionary=state.duplicate(true)
        capture["fog_enabled"]=false
        capture["units"][0]["pos"]=city
        assert(SiteData.snapshot_at(capture,city,side)["capture_pending"])
        var live: Dictionary=SiteInteraction.describe(capture,city,side)
        assert(live["capture_pending"] and live["capturer_count"]==1 and live["capturers"][0]["id"]=="A")
        for invalid in [["faction",str(side)],["faction",bool(side)],["faction",float(side)],["hp","10"],["hp",true],["hp",0],["hp",10001],["role",null],["id",null],["id",""],["id",17],["id","X".repeat(65)],["pos",Vector2i(-1,4)],["pos",Vector2i(10,4)]]:
            var bad: Dictionary=capture.duplicate(true)
            bad["units"][0][invalid[0]]=invalid[1]
            var frozen: Dictionary=bad.duplicate(true)
            var marker: Dictionary=SiteData.snapshot_at(bad,city,side)
            assert(not marker["capture_pending"] and marker["status"]=="city")
            assert(marker==_at(SiteData.snapshots(bad,side),city))
            var info: Dictionary=SiteInteraction.describe(bad,city,side)
            assert(not info["capture_pending"] and info["capturer_count"]==0 and info["capturers"].is_empty())
            assert(bad==frozen)
            capture_cases+=1
        var base: Dictionary=state.duplicate(true)
        base["fog_enabled"]=false
        assert(SiteData.owned_factory_status(base,own,side)=="ready")
        for invalid in [["credits",null],["credits",{}],["credits",["1","1"]],["credits",[-1,-1]],["turn","0"],["turn",true]]:
            var bad: Dictionary=base.duplicate(true)
            bad["economy"][invalid[0]]=invalid[1]
            var frozen: Dictionary=bad.duplicate(true)
            assert(SiteData.owned_factory_status(bad,own,side)=="blocked")
            var marker: Dictionary=SiteData.snapshot_at(bad,own,side)
            assert(marker["status"]=="blocked" and marker==_at(SiteData.snapshots(bad,side),own))
            assert(bad==frozen)
            production_cases+=1
        for invalid in [null,"0",false,100001]:
            var bad: Dictionary=base.duplicate(true)
            Economy.site_at(bad["economy"],own)["produced_turn"]=invalid
            var frozen: Dictionary=bad.duplicate(true)
            assert(SiteData.owned_factory_status(bad,own,side)=="blocked")
            assert(SiteData.snapshot_at(bad,own,side)["status"]=="blocked")
            assert(bad==frozen)
            production_cases+=1
        for cell in [Vector2i(-1,3),Vector2i(10,3),Vector2i(0,8)]:
            var bad: Dictionary=base.duplicate(true)
            bad["economy"]["sites"].append({"pos":cell,"kind":"factory","owner":side,"produced_turn":-1})
            var frozen: Dictionary=bad.duplicate(true)
            assert(SiteData.snapshot_at(bad,cell,side).is_empty())
            assert(_at(SiteData.snapshots(bad,side),cell).is_empty())
            assert(SiteData.owned_factory_status(bad,cell,side)=="unknown")
            assert(bad==frozen)
            geometry_cases+=1
    assert(owner_cases==36 and capture_cases==28 and production_cases==20 and geometry_cases==6)
    print("PASS typed site authority: 36 owner privacy projections, 28 invalid capturers, 20 invalid production states, 6 out-of-bounds markers")

# Readiness must not coerce corrupt flags or suppress a legal occupying
# capture. Exercise the shared projection under both fog modes and sides.
func _check_capturer_ready_flags() -> void:
    var invalid_cases: int=0
    var legal_cases: int=0
    var other_turn_cases: int=0
    var legacy_cases: int=0
    var city:=Vector2i(3,4)
    for side in [0,1]:
        for fog in [false,true]:
            for at_site in [false,true]:
                var position: Vector2i=city if at_site else Vector2i(3,3)
                var base: Dictionary=Session.start([
                    Roles.make_unit("A",side,position,"line"),
                    Roles.make_unit("X",1-side,Vector2i(8,5),"line")
                ],Scenarios.terrain(0),side,fog,false,true)
                var live: Dictionary=SiteInteraction.describe(base,city,side)
                assert(not base["units"][0].has("moved") and base["units"][0]["acted"]==false)
                assert(live.get("capturer_count")==1 and live["capturers"][0]["ready"])
                assert(live["capture_pending"]==at_site)
                for moved in [false,true]:
                    for acted in [false,true]:
                        var state: Dictionary=base.duplicate(true)
                        state["units"][0]["moved"]=moved
                        state["units"][0]["acted"]=acted
                        var frozen: Dictionary=state.duplicate(true)
                        var info: Dictionary=SiteInteraction.describe(state,city,side)
                        var row: Dictionary=info["capturers"][0]
                        assert(info["capturer_count"]==1 and row["at_site"]==at_site)
                        assert(row["ready"]==(not moved and not acted))
                        assert(info["capture_pending"]==at_site)
                        if moved or acted or at_site:
                            assert(not row["reachable_now"])
                        else:
                            assert(row["reachable_now"]==live["capturers"][0]["reachable_now"])
                        assert(state==frozen)
                        legal_cases+=1
                for field in ["moved","acted"]:
                    for index in range(9):
                        var state: Dictionary=base.duplicate(true)
                        if index==8:
                            state["units"][0].erase(field)
                        else:
                            state["units"][0][field]=[null,"","false",0,1,0.0,{},[]][index]
                        var frozen: Dictionary=state.duplicate(true)
                        var info: Dictionary=SiteInteraction.describe(state,city,side)
                        assert(info["capturer_count"]==1 and info["capturers"][0]["id"]=="A")
                        if index==8 and field=="moved":
                            assert(info["capturers"][0]["ready"] and info["capturers"][0]["reachable_now"]==live["capturers"][0]["reachable_now"])
                            legacy_cases+=1
                        else:
                            assert(not info["capturers"][0]["ready"] and not info["capturers"][0]["reachable_now"])
                            invalid_cases+=1
                        assert(info["capture_pending"]==at_site and state==frozen)
                var alternate: Dictionary=base.duplicate(true)
                alternate["faction"]=1-side
                var frozen: Dictionary=alternate.duplicate(true)
                var info: Dictionary=SiteInteraction.describe(alternate,city,side)
                assert(info["capturer_count"]==1 and not info["capturers"][0]["ready"] and not info["capturers"][0]["reachable_now"])
                assert(info["capture_pending"]==at_site and alternate==frozen)
                other_turn_cases+=1
    assert(invalid_cases==136 and legal_cases==32 and other_turn_cases==8 and legacy_cases==8)
    print("PASS capturer action flags: 136 malformed rows denied readiness, 32 legal states, 8 legacy omissions, 8 opposing turns, capture and state preserved")

# Integration: consume the shared projection in the actual native card
# and action bar, including a live-to-malformed-to-live transition.
func _check_shared_site_widget_authority() -> void:
    var host := Control.new()
    root.add_child(host)
    var card: Control=SiteCard.new()
    var bar: Control=SiteBar.new()
    host.add_child(card)
    host.add_child(bar)
    var requests: Array=[]
    card.production_requested.connect(func(pos: Vector2i): requests.append(["card",pos]))
    bar.production_requested.connect(func(pos: Vector2i): requests.append(["bar",pos]))
    bar.capturer_requested.connect(func(uid: String,pos: Vector2i): requests.append(["unit",uid,pos]))
    var projections: int=0
    var blocked: int=0
    var recovered: int=0
    for side in [0,1]:
        var own:=Vector2i(0 if side==0 else 9,3)
        var city:=Vector2i(3,4)
        for fog in [false,true]:
            var base: Dictionary=Session.start([
                Roles.make_unit("A",side,own+Vector2i(1 if side==0 else -1,0),"line"),
                Roles.make_unit("B",side,city,"line"),
                Roles.make_unit("X",1-side,Vector2i(5,6),"line")
            ],Scenarios.terrain(0),side,fog,false,true)
            var live: Dictionary=SiteInteraction.describe(base,own,side)
            assert(live["production"] and live["capturer_count"]==2)
            for invalid in [null,{},false,"army"]:
                for winner in [-1,side]:
                    var bad: Dictionary=base.duplicate(true)
                    bad["units"]=invalid
                    bad["winner"]=winner
                    var frozen: Dictionary=bad.duplicate(true)
                    for cell in [own,city]:
                        card.bind_site(live,true)
                        bar.bind_site(live)
                        assert(card.production_button.visible and bar.production_button.visible and bar.capturer_menu.visible)
                        var projection: Dictionary=SiteInteraction.describe(bad,cell,side)
                        card.bind_site(projection,true)
                        bar.bind_site(projection)
                        assert(card.visible and bar.visible)
                        assert(not card.production_button.visible and card.production_button.disabled)
                        assert(not bar.production_button.visible and bar.production_button.disabled)
                        assert(not bar.capturer_menu.visible and bar.capturer_menu.disabled)
                        assert(bar.capturer_menu.get_popup().item_count==0)
                        var before: int=requests.size()
                        card.production_button.pressed.emit()
                        bar.production_button.pressed.emit()
                        bar.capturer_menu.get_popup().id_pressed.emit(0)
                        assert(requests.size()==before)
                        projections+=1
                        blocked+=3
                    assert(bad==frozen)
            card.bind_site(live,true)
            bar.bind_site(live)
            var before: int=requests.size()
            card.production_button.pressed.emit()
            bar.production_button.pressed.emit()
            bar.capturer_menu.get_popup().id_pressed.emit(0)
            assert(requests.size()==before+3)
            assert(requests[before]==["card",own] and requests[before+1]==["bar",own])
            assert(requests[before+2]==["unit",str(live["capturers"][0]["id"]),own])
            recovered+=3
    assert(projections==64 and blocked==192 and recovered==12)
    host.queue_free()
    print("PASS shared site widget authority: 64 read-only binds, 192 stale callbacks denied, 12 recovered actions")

# A stale or contradictory marker cannot revive an action or a faction
# flag. Keep valid marker symbols and both render paths unchanged.
func _check_painter_authority() -> void:
    var phase_cases: int=0
    var owner_cases: int=0
    var status_cases: int=0
    var valid_cases: int=0
    var stale_labels: int=0
    var invalid_kinds: int=0
    for side in [0,1]:
        var own:=Vector2i(0 if side==0 else 9,3)
        var city:=Vector2i(3,4)
        var state: Dictionary=Session.start([
            Roles.make_unit("A",side,city,"line"),
            Roles.make_unit("X",1-side,Vector2i(5,6),"line")
        ],Scenarios.terrain(0),side,false,false,true)
        var factory: Dictionary=SiteData.snapshot_at(state,own,side)
        var capture: Dictionary=SiteData.snapshot_at(state,city,side)
        assert(SitePaint.marker_owner(factory)==side and SitePaint.status_symbol(factory)=="+")
        assert(SitePaint.status_symbol(capture)=="!")
        assert(SitePaint.selected_caption(capture).contains("Captura"))
        valid_cases+=2
        for source in [factory,capture]:
            var frozen: Dictionary=source.duplicate(true)
            for phase in [null,false,1,"ACTIVE","review","unavailable"]:
                var bad: Dictionary=source.duplicate(true)
                bad["action_phase"]=phase
                assert(SitePaint.status_symbol(bad).is_empty())
                var expected_caption: String="Solo revisión" if phase is String and phase=="review" else "Acciones no disponibles"
                assert(SitePaint.selected_caption(bad)==expected_caption)
                phase_cases+=1
            var missing: Dictionary=source.duplicate(true)
            missing.erase("action_phase")
            assert(SitePaint.status_symbol(missing).is_empty())
            assert(SitePaint.selected_caption(missing)=="Acciones no disponibles")
            phase_cases+=1
            assert(source==frozen)
        for invalid in [null,false,true,str(side),float(side),2,-3]:
            var bad: Dictionary=factory.duplicate(true)
            bad["owner"]=invalid
            assert(SitePaint.marker_owner(bad)==-2)
            assert(SitePaint.status_symbol(bad).is_empty())
            assert(SitePaint.selected_caption(bad)=="Instalación")
            owner_cases+=1
        for invalid in [null,false,1,"true"]:
            var bad: Dictionary=factory.duplicate(true)
            bad["owner_known"]=invalid
            assert(SitePaint.marker_owner(bad)==-2)
            assert(SitePaint.status_symbol(bad).is_empty())
            owner_cases+=1
        for invalid in [null,1,"true",true]:
            var bad: Dictionary=factory.duplicate(true)
            bad["capture_pending"]=invalid
            assert(SitePaint.status_symbol(bad).is_empty())
            status_cases+=1
        for invalid in [null,1,"ready","city","unknown"]:
            var bad: Dictionary=capture.duplicate(true)
            bad["status"]=invalid
            assert(SitePaint.status_symbol(bad).is_empty())
            assert(not SitePaint.selected_caption(bad).contains("Captura"))
            status_cases+=1
        var stale: Dictionary=capture.duplicate(true)
        stale["capture_pending"]=false
        assert(SitePaint.status_symbol(stale).is_empty())
        status_cases+=1
        var neutral: Dictionary=capture.duplicate(true)
        neutral["owner"]=-1
        neutral["owner_known"]=true
        neutral["status"]="city"
        neutral["capture_pending"]=false
        assert(SitePaint.marker_owner(neutral)==-1 and SitePaint.status_symbol(neutral)=="$")
        assert(SitePaint.selected_caption(neutral).contains("+100"))
        valid_cases+=1
        for pair in [["ready","Producción disponible"],["used","Ya produjo este turno"],["wait","Esperando turno"],["funds","Fondos insuficientes"],["blocked","Producción bloqueada"]]:
            var stale_label: Dictionary=factory.duplicate(true)
            stale_label["status"]=pair[0]
            for invalid in ["Captura al finalizar turno","",null]:
                stale_label["caption"]=invalid
                assert(SitePaint.selected_caption(stale_label)==pair[1])
                stale_labels+=1
        for source in [factory,capture]:
            for kind in [null,false,1,"","airport","unknown"]:
                var invalid_marker: Dictionary=source.duplicate(true)
                invalid_marker["kind"]=kind
                assert(SitePaint.status_symbol(invalid_marker).is_empty())
                assert(SitePaint.selected_caption(invalid_marker)=="Instalación")
                invalid_kinds+=1
    assert(phase_cases==28 and owner_cases==22 and status_cases==20 and valid_cases==6)
    assert(stale_labels==30 and invalid_kinds==24)
    print("PASS painter authority: 28 invalid phases, 22 invalid owners, 20 contradictory statuses, 6 valid controls")
    print("PASS painter canonical captions: 30 stale labels replaced, 24 invalid site categories denied")

# Explicit commercial HUD contract: every valid production category uses
# the established glyph, palette and caption, even after hardening.
func _check_painter_valid_parity() -> void:
    var valid_producers: int=0
    var public_cities: int=0
    var unknown_captures: int=0
    var invalid_income: int=0
    var tiers: int=0
    var pairs: Array=[
        ["ready","+","#6FE0A2","Producción disponible"],
        ["used","-","#82909B","Ya produjo este turno"],
        ["wait",".","#A2B4BE","Esperando turno"],
        ["funds","$","#E9A555","Fondos insuficientes"],
        ["blocked","x","#ED807A","Producción bloqueada"],
        ["capture","!","#FFD45E","Captura en curso · 20 puntos"]
    ]
    for side in [0,1]:
        for kind in Economy.MODERN_PRODUCERS:
            for pair in pairs:
                var marker: Dictionary={"action_phase":"active","kind":kind,"owner":side,"owner_known":true,"status":pair[0],"capture_pending":pair[0]=="capture"}
                var frozen: Dictionary=marker.duplicate(true)
                assert(SitePaint.marker_owner(marker)==side)
                assert(SitePaint.status_symbol(marker)==pair[1])
                assert(SitePaint.status_tint(marker)==Color(pair[2]))
                assert(SitePaint.selected_caption(marker)==pair[3])
                assert(marker==frozen)
                valid_producers+=1
        for kind in ["city"]+Economy.MODERN_PRODUCERS:
            var marker: Dictionary={"action_phase":"active","kind":kind,"owner":-1,"owner_known":true,"status":"capture","capture_pending":true}
            assert(SitePaint.status_symbol(marker)=="!")
            for invalid in [null,false,1,"true"]:
                var bad: Dictionary=marker.duplicate(true)
                bad["owner_known"]=invalid
                assert(SitePaint.marker_owner(bad)==-2)
                assert(SitePaint.status_symbol(bad).is_empty())
                assert(SitePaint.status_tint(bad)==Color("#B8C3CF"))
                assert(not SitePaint.selected_caption(bad).contains("Captura"))
                unknown_captures+=1
        for income in [Economy.CITY_INCOME,Economy.MODERN_CITY_INCOME]:
            for owner in [-2,-1,0,1]:
                var city: Dictionary={"action_phase":"active","kind":"city","owner":owner,"owner_known":owner!=-2,"status":"city","capture_pending":false,"income":income}
                assert(SitePaint.marker_owner(city)==owner)
                assert(SitePaint.status_symbol(city)=="$")
                assert(SitePaint.status_tint(city)==Color("#B8C3CF"))
                assert(SitePaint.selected_caption(city)=="+%d / turno"%income)
                public_cities+=1
        for invalid in [null,false,0,-1,100.0,250.0,"100",100001]:
            var city: Dictionary={"action_phase":"active","kind":"city","owner":side,"owner_known":true,"status":"city","capture_pending":false,"income":invalid}
            assert(SitePaint.status_symbol(city)=="$")
            assert(SitePaint.selected_caption(city)=="Ciudad")
            invalid_income+=1
        for pair in [[null,1],[false,1],["3",1],[3.0,1],[-1,1],[0,1],[1,1],[2,2],[3,3],[4,3]]:
            assert(SitePaint.visual_tier({"visual_level":pair[0]})==pair[1])
            tiers+=1
        assert(SitePaint.visual_tier({})==1)
        tiers+=1
    assert(valid_producers==72 and public_cities==16 and unknown_captures==56 and invalid_income==16 and tiers==22)
    print("PASS painter valid parity: 72 producer states, 16 public city labels, 56 unconfirmed captures denied, 16 invalid incomes, 22 visual tiers")
