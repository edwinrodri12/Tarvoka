extends SceneTree

const Context = preload("res://scripts/ui/TileContextData.gd")
const Ribbon = preload("res://scripts/ui/TileContextCard.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Terrain = preload("res://scripts/core/TerrainTactics.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Weather = preload("res://scripts/core/Weather.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Hints = preload("res://scripts/core/TacticalHints.gd")
const SiteOverlay = preload("res://scripts/ui/SiteOverlayData.gd")
const SiteOverlays = SiteOverlay
const Inspect = preload("res://scripts/ui/InspectionData.gd")
const Dossier = preload("res://scripts/ui/UnitDossierData.gd")
const FullDetails = preload("res://scripts/ui/UnitDetailData.gd")
const Camps = preload("res://scripts/core/CampTactics.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var cells: Array = []
    for y in range(8):
        var row: Array = []
        for x in range(10):
            row.append("plain")
        cells.append(row)
    cells[2][3] = "road"
    cells[2][4] = "mountain"
    cells[2][5] = "forest"
    cells[2][6] = "water"
    var ally: Dictionary = Roles.make_unit("A",0,Vector2i(1,2),"line")
    var rival: Dictionary = Roles.make_unit("X",1,Vector2i(8,2),"line")
    var state: Dictionary = Session.start([ally,rival],cells,0,false,false,true,false)
    var pristine: Dictionary = state.duplicate(true)
    assert(Rules.valid_terrain(state["terrain"]))
    var road: Dictionary = Context.snapshot(state,Vector2i(3,2))
    assert(road["kind"] == "terrain")
    assert(road["movement"].contains("INF 1") and road["movement"].contains("VEH 0.5"))
    assert(road["defense"].contains("Cobertura terrestre +0"))
    var peak: Dictionary = Context.snapshot(state,Vector2i(4,2))
    assert(peak["movement"].contains("INF 3"))
    assert(peak["defense"].contains("Cobertura terrestre +2"))
    assert(peak["defense"].contains("ATQ +/-1"))
    var woods: Dictionary = Context.snapshot(state,Vector2i(5,2))
    assert(woods["movement"].contains("INF 2"))
    assert(woods["defense"].contains("Cobertura terrestre +1"))
    var water: Dictionary = Context.snapshot(state,Vector2i(6,2))
    assert(water["movement"].contains("INF —"))
    assert(water["movement"].contains("MAR 1"))
    var city: Dictionary = Context.snapshot(state,Vector2i(2,1))
    assert(city["kind"] == "building")
    assert(city["owner"] == "Aliado")
    assert(city["defense"].contains("Cobertura terrestre +1"))
    assert(not city["production"])
    assert(city["status"].contains("100 créditos"))
    var factory: Dictionary = Context.snapshot(state,Vector2i(0,3))
    assert(factory["kind"] == "building" and factory["production"])
    assert(factory["defense"].contains("Cobertura terrestre +0"))
    assert(factory["status"].contains("Producción disponible"))
    assert(state == pristine)
    assert(Context.snapshot(state,Vector2i(-1,-1))["kind"] == "none")

    # An explored enemy installation shows its architecture but not its
    # current live owner or resource availability outside visibility.
    var fog: Dictionary = pristine.duplicate(true)
    fog["fog_enabled"] = true
    fog["explored"] = {"0":[Vector2i(9,3)]}
    var unseen: Dictionary = Context.snapshot(fog,Vector2i(8,3))
    assert(unseen["kind"] == "unknown")
    assert(unseen["movement"] == "Movimiento: sin datos")
    var remembered: Dictionary = Context.snapshot(fog,Vector2i(9,3))
    assert(remembered["kind"] == "building")
    assert(remembered["owner"] == "Sin confirmar")
    assert(not remembered["production"])
    assert(remembered["status"].contains("sin confirmar"))
    assert(not remembered["status"].contains("disponible"))
    assert(Context.snapshot(fog,Vector2i(0,3),0)["owner"] == "Aliado")
    # Only confirmed current sight can disclose opponent ownership.
    fog["units"].append(Roles.make_unit("B",0,Vector2i(8,3),"line"))
    fog = Visibility.update_exploration(fog)
    var contact: Dictionary = Context.snapshot(fog,Vector2i(9,3))
    assert(contact["owner"] == "Rival")
    assert(not contact["production"])
    assert(pristine == state)

    # Actual battle widgets: structured cards replace redundant paragraphs
    # without disabling real production and capturer action callbacks.
    var main: Control = load("res://scenes/Main.tscn").instantiate()
    root.add_child(main)
    await process_frame
    main.board.ai_enabled = false
    main.board.autosave_enabled = false
    main.board.state = pristine.duplicate(true)
    main.board.selected_id = ""
    main.board.inspected_enemy_id = ""
    main.board.selected_factory_pos = Vector2i(-1,-1)
    main.board.inspected_cell = Vector2i(4,2)
    main._process(0.0)
    assert(main.compact_tile_context.visible and main.sidebar_tile_context.visible)
    assert(main.compact_tile_context.defense_label.text.contains("Cobertura terrestre +2"))
    assert(not main.compact_info_body.visible)
    assert(not main.inspection_detail.visible)
    assert(main.board.state == pristine)

    main.board.inspected_cell = Vector2i(0,3)
    main._process(0.0)
    assert(main.compact_tile_context.visible)
    assert(main.compact_site_actions.visible)
    assert(main.compact_site_actions.production_button.visible)
    assert(main.board.state == pristine)

    main.board.state = fog.duplicate(true)
    main.board.inspected_cell = Vector2i(9,3)
    main._process(0.0)
    assert(main.compact_tile_context.title_label.text.contains("Rival"))
    assert(not main.compact_site_actions.production_button.visible)

    main.board.state = pristine.duplicate(true)
    main.board.state["faction"] = 1
    main.board.inspected_cell = Vector2i(9,3)
    main._process(0.0)
    assert(main.compact_tile_context.title_label.text.contains("Aliado"))
    assert(main.compact_site_actions.production_button.visible)
    var before_action: Dictionary = main.board.state.duplicate(true)
    main._open_site_production(Vector2i(9,3))
    assert(main.command_menu.visible)
    assert(main.board.selected_factory_pos == Vector2i(9,3))
    assert(main.board.state == before_action)
    main.command_menu.hide()

    main.board.state = pristine.duplicate(true)
    main.board.inspected_cell = Vector2i(5,2)
    main.board.selected_id = "A"
    main._process(0.0)
    assert(not main.compact_tile_context.visible)
    assert(not main.sidebar_tile_context.visible)
    assert(main.board.state == pristine)

    main.queue_free()
    _check_local_cards()
    _check_camp_capability_cards()
    _check_terminal_tile_context(pristine)
    _check_closed_site_inspections(pristine)
    _check_tile_action_phase(pristine)
    _check_public_inspection_authority(pristine)
    _check_ribbon_redaction(pristine)
    print("PASS terrain/site UI: true domain costs, city-only cover, fog-safe ownership, hotseat actions and responsive cards")
    quit(0)

# Frozen pre-change card queries (9d0da00d); common text/terrain and unit
# helpers remain identical. No production caller uses these reference paths.
static func _legacy_inspection(state: Dictionary, friendly_id: String, enemy_id: String,
        selected_site: Vector2i, inspected_cell: Vector2i, viewer: int = 0) -> Dictionary:
    var empty: Dictionary = Inspect._card("none","","")
    if viewer not in [0,1] or not state.get("terrain") is Array or not Rules.valid_terrain(state["terrain"]):
        return empty
    for unit in state.get("units",[]):
        if unit is Dictionary and str(unit.get("id","")) == friendly_id and int(unit.get("faction",-1)) == viewer and int(unit.get("hp",0)) > 0 and not friendly_id.is_empty():
            return Inspect._own_unit(state,unit)
    if not enemy_id.is_empty():
        var result: Dictionary = Inspect._enemy_unit(state,enemy_id,viewer)
        if result["kind"] != "none":
            return result
    var cell: Vector2i = selected_site if Rules.inside(selected_site,state["terrain"]) else inspected_cell
    if not Rules.inside(cell,state["terrain"]):
        return empty
    var fogged: bool = Visibility.enabled(state)
    var revealed: Dictionary = Visibility.explored_cells(state,viewer) if fogged else {}
    var visible: Dictionary = Visibility.visible_cells(state,viewer) if fogged else {}
    if fogged and not revealed.has(cell):
        return Inspect._card("unknown","Área sin explorar","Envía un explorador para descubrir esta casilla.")
    var economy: Dictionary = state.get("economy",{})
    var site: Dictionary = Economy.site_at(economy,cell)
    if not site.is_empty():
        var owner_known: bool = not fogged or visible.has(cell) or int(site.get("owner",-1)) == viewer
        return Inspect._installation(state,site,cell,owner_known,viewer)
    return Inspect._land(Terrain.tile_at(state["terrain"],cell),cell)

static func _legacy_dossier(state: Dictionary, friendly_id: String, enemy_id: String,
        selected_site: Vector2i, selected_cell: Vector2i, viewer: int = 0) -> Dictionary:
    var base: Dictionary = _legacy_inspection(state,friendly_id,enemy_id,selected_site,selected_cell,viewer)
    var kind: String = str(base.get("kind","none"))
    if kind == "friendly":
        for unit in state.get("units",[]):
            if unit is Dictionary and str(unit.get("id","")) == friendly_id and int(unit.get("faction",-1)) == viewer and int(unit.get("hp",0)) > 0:
                return Dossier._unit_data(unit,state,true)
    if kind == "enemy":
        var observed: Dictionary = Visibility.observed_state(state,viewer)
        for unit in observed.get("units",[]):
            if unit is Dictionary and str(unit.get("id","")) == enemy_id and int(unit.get("faction",-1)) != viewer and int(unit.get("hp",0)) > 0:
                return Dossier._unit_data(unit,observed,false)
    if kind == "building":
        var cell: Vector2i = selected_site if Rules.inside(selected_site,state["terrain"]) else selected_cell
        var site: Dictionary = Economy.site_at(state.get("economy",{}),cell)
        if site.is_empty():
            return {}
        var overlay: Dictionary = {}
        for marker in SiteOverlay.snapshots(state,viewer):
            if marker is Dictionary and marker.get("pos") == cell:
                overlay = marker
                break
        var sight: Dictionary = Visibility.visible_cells(state,viewer) if Visibility.enabled(state) else {}
        var known_owner: bool = not Visibility.enabled(state) or sight.has(cell) or int(site.get("owner",-1)) == viewer
        var owner: int = int(site.get("owner",-1))
        var owner_label: String = "Sin confirmar"
        if known_owner:
            owner_label = "Neutral" if owner == -1 else ("Aliado" if owner == viewer else "Rival")
        var kind_name: String = str(site.get("kind",""))
        var economy: Dictionary = state.get("economy",{})
        var data := {
            "kind":"building","name":str(base.get("title","")),
            "owner":owner_label,"position":cell,"site_kind":kind_name,
            "stats":[],"note":str(base.get("body",""))
        }
        if known_owner and owner in [0,1]:
            data["faction"] = owner
        if kind_name == "city":
            var revenue: int = Economy.MODERN_CITY_INCOME if bool(economy.get("modern",false)) else Economy.CITY_INCOME
            var pending: bool = bool(overlay.get("capture_pending",false))
            data["stats"] = [
                {"name":"INGRESO","value":"+%d/turno" % revenue},
                {"name":"CAPTURA","value":"%d/%d puntos" % [Economy.CAPTURE_POINTS-overlay["capture_left"],Economy.CAPTURE_POINTS] if pending else "Infantería"}
            ]
            if pending:
                data["note"] = "%s. Mantén la posición con la misma unidad." % overlay["caption"]
        elif bool(overlay.get("capture_pending",false)):
            data["stats"] = [{"name":"CAPTURA","value":"%d/%d puntos" % [Economy.CAPTURE_POINTS-overlay["capture_left"],Economy.CAPTURE_POINTS]}]
            data["note"] = "%s. Podrás producir cuando completes la conquista." % overlay["caption"]
        elif known_owner and owner == viewer:
            var production_state: String = str(overlay.get("status","unknown"))
            var status_text := {
                "ready":"Lista","used":"Usada","wait":"Otro turno",
                "funds":"Sin créditos","blocked":"Bloqueada"
            }
            data["stats"] = [{"name":"PRODUCCIÓN","value":str(status_text.get(production_state,"No disponible"))}]
            data["note"] = str(overlay.get("caption","")) + " · Centro de mando > Producción."
        else:
            data["stats"] = [{"name":"PRODUCCIÓN","value":"Propietario"}]
        return data
    return {} # Unknown terrain is shown by the existing safe text presenter.

static func _legacy_context(state: Dictionary, cell: Vector2i, viewer: int = 0) -> Dictionary:
    var empty := {"kind":"none"}
    if viewer not in [0,1] or not state.get("terrain") is Array or not Rules.valid_terrain(state["terrain"]) or not Rules.inside(cell,state["terrain"]):
        return empty
    var fog: bool = Visibility.enabled(state)
    if fog and not Visibility.explored_cells(state,viewer).has(cell):
        return {
            "kind":"unknown","title":"ZONA SIN EXPLORAR",
            "location":"%d,%d" % [cell.x+1,cell.y+1],
            "movement":"Movimiento: sin datos","defense":"Cobertura: sin datos",
            "status":"El terreno permanece oculto. Envía una unidad exploradora.",
            "owner":"Sin confirmar","production":false,"capture_pending":false
        }
    var kind: String = Terrain.tile_at(state["terrain"],cell)
    var marker: Dictionary = {}
    # Source-of-truth redaction: unknown hostile owners cannot leak production
    # status, even when the terrain beneath the site has been explored before.
    for candidate in SiteOverlays.snapshots(state,viewer):
        if candidate is Dictionary and candidate.get("pos",null) == cell:
            marker = candidate
            break
    var climate: String = Weather.from_state(state)
    var movement: String = "INF %s  ·  VEH %s  ·  ORU %s  ·  AIR %s  ·  MAR %s" % [
        Context._cost(kind,Domains.GROUND,climate,Weather.FOOT),
        Context._cost(kind,Domains.GROUND,climate,Weather.WHEELED,true),
        Context._cost(kind,Domains.GROUND,climate,Weather.TRACKED,true),
        Context._cost(kind,Domains.AIR,climate,Weather.AIR),
        Context._cost(kind,Domains.NAVAL,climate,Weather.NAVAL)]
    var cover: int = int(Terrain.COVER.get(kind,0))
    if str(marker.get("kind","")) == "city":
        cover += Terrain.CITY_COVER
    var altitude: int = Terrain.height_of(kind)
    var defense: String = "Cobertura terrestre +%d  ·  Altura %d" % [cover,altitude]
    if altitude > 0:
        defense += "  ·  ATQ +/-1 por desnivel"
    var title: String = Hints.terrain_name(kind).to_upper()
    var status: String = "Clima %s · costes de entrada por casilla, carretera más rápida para motor." % Weather.label(climate)
    var owner := ""
    var production := false
    var capture_pending := false
    var category := "terrain"
    if not marker.is_empty():
        category = "building"
        title = str(Inspect.SITE_NAMES.get(str(marker.get("kind","")),"Instalación")).to_upper()
        var known: bool = bool(marker.get("owner_known",false))
        var side: int = int(marker.get("owner",-2))
        owner = "Sin confirmar"
        if known:
            owner = "Neutral" if side == -1 else ("Aliado" if side == viewer else "Rival")
        capture_pending = bool(marker.get("capture_pending",false))
        production = known and side == viewer and str(marker.get("kind","")) != "city"
        var site_type: String = str(marker.get("kind",""))
        if site_type == "city":
            status = "Ingresos: +%d créditos por turno del propietario." % int(marker.get("income",0))
        elif production:
            var producer_text: Dictionary = {
                "ready":"Producción disponible","used":"Ya produjo este turno",
                "wait":"Espera tu turno","funds":"Créditos insuficientes",
                "blocked":"Producción bloqueada"
            }
            status = str(producer_text.get(str(marker.get("status","")),"Sin producción disponible"))
        else:
            status = "Instalación militar. Propiedad %s." % owner.to_lower()
        if capture_pending:
            status += " %s." % marker["caption"]
    return {
        "kind":category,"title":title,
        "location":"%d,%d" % [cell.x+1,cell.y+1],
        "movement":movement,"defense":defense,
        "status":status,"owner":owner,
        "production":production,"capture_pending":capture_pending
    }

func _median(values:Array[float])->float:
    values.sort()
    return (values[values.size()/2-1]+values[values.size()/2])*0.5

# Frozen targeted projection path, distinct from the older all-site
# reference. Reuse only the unchanged text renderer to isolate LOS work.
static func _targeted_context_before(state: Dictionary,cell: Vector2i,viewer: int) -> Dictionary:
    if viewer not in [0,1] or not state.get("terrain") is Array or not Rules.valid_terrain(state["terrain"]) or not Rules.inside(cell,state["terrain"]):
        return {"kind":"none"}
    var explored: bool=not Visibility.enabled(state) or Visibility.explored_cells(state,viewer).has(cell)
    var marker: Dictionary=SiteOverlay.snapshot_at(state,cell,viewer) if explored else {}
    return Context._present(state,cell,viewer,explored,marker)

func _check_local_cards()->void:
    var comparisons:int=0
    var pairs:int=0
    var shared_checks:int=0
    var shared_pairs:int=0
    var invalid:=Vector2i(-1,-1)
    for dims in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        var map:Array=[]
        for y in range(dims.y):
            var row:Array=[]
            for x in range(dims.x):
                row.append("water" if y==0 else "plain")
            map.append(row)
        var economic:Dictionary=Economy.create(map,true)
        assert(economic["sites"].size()==16)
        var reserved:Dictionary={}
        var probes:Array=[]
        for site in economic["sites"]:
            reserved[site["pos"]]=true
            probes.append(site["pos"])
        probes.append(Vector2i(1,0))
        probes.append(invalid)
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
        var before:Array[float]=[]
        var after:Array[float]=[]
        var targeted_before:Array[float]=[]
        var shared_after:Array[float]=[]
        for side in [0,1]:
            var base:Dictionary=Session.start(army,map,side,true,true,true,true)
            var own:=Vector2i(0 if side==0 else dims.x-1,0)
            var remote:=Vector2i(dims.x-1 if side==0 else 0,0)
            for mode in range(4):
                var state:Dictionary=base.duplicate(true)
                if mode==1:
                    state["fog_enabled"]=false
                elif mode==2:
                    state["winner"]=1-side
                elif mode==3:
                    state["explored"][str(side)].append(remote)
                var frozen:Dictionary=state.duplicate(true)
                for cell in [own,remote]:
                    assert(Context.snapshot(state,cell,side)==_targeted_context_before(state,cell,side))
                    shared_checks+=1
                if mode==0:
                    # Ensure the benchmark actually covers an explored site
                    # (the old path's duplicate LOS), not just unknown tiles.
                    var explored: Dictionary=Visibility.explored_cells(state,side)
                    var measured_cells: Array[Vector2i]=[]
                    for cell in probes:
                        if cell is Vector2i and explored.has(cell) and not SiteOverlay.snapshot_at(state,cell,side).is_empty():
                            measured_cells.append(cell)
                            if measured_cells.size()==2:
                                break
                    assert(not measured_cells.is_empty())
                    measured_cells.append(Vector2i(1,0))
                    for repeat in range(2):
                        var old_elapsed:int=0
                        var new_elapsed:int=0
                        var prior:Array=[]
                        var current:Array=[]
                        for arm in ([0,1,1,0] if repeat==0 else [1,0,0,1]):
                            var started:int=Time.get_ticks_usec()
                            var output:Array=[]
                            for cell in measured_cells:
                                output.append(_targeted_context_before(state,cell,side) if arm==0 else Context.snapshot(state,cell,side))
                            if arm==0:
                                old_elapsed+=Time.get_ticks_usec()-started
                                prior=output
                            else:
                                new_elapsed+=Time.get_ticks_usec()-started
                                current=output
                        assert(prior==current)
                        targeted_before.append(old_elapsed/2.0)
                        shared_after.append(new_elapsed/2.0)
                        shared_pairs+=1
                for cell in probes:
                    var expected:Dictionary=_legacy_context(state,cell,side)
                    # The only intentional difference from the frozen reference
                    # is truthful read-only economy wording after a valid win.
                    if mode==2:
                        if bool(expected.get("production",false)):
                            expected["production"]=false
                            expected["status"]="Partida finalizada · instalación de producción (solo consulta)."
                        elif str(expected.get("status","")).begins_with("Ingresos:"):
                            expected["status"]=str(expected["status"]).replace("Ingresos:","Ingreso base:").replace("por turno del propietario.","por turno (partida finalizada).")
                    var actual:Dictionary=Context.snapshot(state,cell,side)
                    assert(actual==expected)
                    var text_ref:Dictionary=_legacy_inspection(state,"","",invalid,cell,side)
                    if mode==2 and text_ref.get("kind")=="unknown":
                        text_ref["body"]="Casilla no explorada durante la partida."
                    assert(Inspect.inspect(state,"","",invalid,cell,side)==text_ref)
                    var dossier_ref:Dictionary=_legacy_dossier(state,"","",invalid,cell,side)
                    # The reference uses the current inspection helper. Only
                    # closed building stats/notes intentionally depart from
                    # the earlier dossier; preserve exact active parity.
                    if mode==2 and dossier_ref.get("kind")=="building":
                        dossier_ref["note"]=text_ref["body"]
                        if dossier_ref["site_kind"]=="city":
                            var income: int=Economy.MODERN_CITY_INCOME if bool(state["economy"].get("modern",false)) else Economy.CITY_INCOME
                            dossier_ref["stats"]=[{"name":"INGRESO BASE","value":"+%d/turno"%income},{"name":"CAPTURA","value":"Cerrada"}]
                        else:
                            dossier_ref["stats"]=[{"name":"PRODUCCIÓN","value":"Cerrada"}]
                    assert(Dossier.inspect(state,"","",invalid,cell,side)==dossier_ref)
                    comparisons+=3
                if mode in [0,1]:
                    for repeat in range(4):
                        var old_ticks:int=0
                        var new_ticks:int=0
                        var reference:Array=[]
                        var candidate:Array=[]
                        for arm in ([0,1,1,0] if repeat%2==0 else [1,0,0,1]):
                            var started:int=Time.get_ticks_usec()
                            var result:Array=[]
                            for cell in [own,remote,Vector2i(1,0)]:
                                if arm==0:
                                    result.append(_legacy_context(state,cell,side))
                                    result.append(_legacy_dossier(state,"","",invalid,cell,side))
                                else:
                                    result.append(Context.snapshot(state,cell,side))
                                    result.append(Dossier.inspect(state,"","",invalid,cell,side))
                            if arm==0:
                                old_ticks+=Time.get_ticks_usec()-started
                                reference=result
                            else:
                                new_ticks+=Time.get_ticks_usec()-started
                                candidate=result
                        assert(reference==candidate)
                        before.append(old_ticks/2.0)
                        after.append(new_ticks/2.0)
                        pairs+=1
                assert(state==frozen)
        print("LOCAL_CARDS_AB "+JSON.stringify({"map":str(dims),"units":count,"pairs":before.size(),"reference_median_us":_median(before),"local_median_us":_median(after)}))
        print("TILE_SHARED_SIGHT_AB "+JSON.stringify({"map":str(dims),"units":count,"pairs":targeted_before.size(),"targeted_median_us":_median(targeted_before),"shared_median_us":_median(shared_after)}))
    assert(comparisons==1296 and pairs==48 and shared_checks==48 and shared_pairs==12)
    print("PASS tile shared sight: 48 exact targeted projections, 12 paired samples, final ownership preserved, immutable states")
    print("PASS local inspection cards: 1296 exact projections, 48 paired samples and immutable states")

# The capability card must not call a deployment order or assert that
# construction is ready merely because its scenario profile is present.
func _check_camp_capability_cards()->void:
    var terrain:Array=[]
    for y in range(8):
        var row:Array=[]
        row.resize(10)
        row.fill("plain")
        terrain.append(row)
    var rules:Dictionary={"construction":{"defensivo":{"cost":80,"hp":7},
        "reconocimiento":{"cost":70,"hp":5,"vision":2},
        "suministros":{"cost":90,"hp":6},"medico":{"cost":60,"hp":5}},
        "medical":{"medical_hp":2,"medical_cost":40}}
    var checks:int=0
    for side in [0,1]:
        var start:Dictionary=Session.start([
            Roles.make_unit("ENG",side,Vector2i(4,2),"engineer"),
            Roles.make_unit("LINE",side,Vector2i(4,3),"line"),
            Roles.make_unit("FOE",1-side,Vector2i(8,6),"engineer")
        ],terrain,side,true,false,true,true)
        var configured:Dictionary=Session.configure_camps(start,rules)
        assert(configured["valid"])
        for mode in range(7):
            var state:Dictionary=(start if mode==0 else configured["state"]).duplicate(true)
            match mode:
                2: state["economy"]["credits"][side]=0
                3: state["units"][0]["acted"]=true
                4: state["winner"]=side
                5: state[Camps.RULES_FIELD]["construction"]["defensivo"]["cost"]=0
                6: state.erase("economy")
            var frozen:Dictionary=state.duplicate(true)
            var features:PackedStringArray=FullDetails.inspect(state,"ENG",side)["features"]
            var expected:String="Campamento defensivo: construcción según turno y recursos" if mode in [1,2,3,4] else "Campamento defensivo: requiere reglas de escenario y economía"
            assert(features.has(expected) and features.has("Puede capturar instalaciones"))
            assert(not str(features).contains("pendiente"))
            assert(not str(FullDetails.inspect(state,"LINE",side)["features"]).contains("Campamento"))
            assert(FullDetails.inspect(state,"FOE",side).is_empty())
            assert(FullDetails.inspect(state,"ENG",1-side).is_empty())
            var quote:Dictionary=Camps.deployment_quote(state,"ENG","defensivo")
            assert(bool(quote["valid"])==(mode==1))
            assert(state==frozen)
            checks+=1
    assert(checks==14)
    print("PASS camp capability cards: 14 scenario and order states, both factions, no spending or enemy data")


# Explicit positive and negative receipts: completed matches never advertise
# future production or income, while active cards and fog remain unchanged.
func _check_terminal_tile_context(base: Dictionary) -> void:
    var checks: int = 0
    var hidden: int = 0
    for viewer in [0,1]:
        for winner in [0,1]:
            var state: Dictionary=base.duplicate(true)
            state["winner"]=winner
            var frozen: Dictionary=state.duplicate(true)
            for site in state["economy"]["sites"]:
                var cell: Vector2i=site["pos"]
                var card: Dictionary=Context.snapshot(state,cell,viewer)
                assert(card["kind"]=="building")
                assert(not card["production"] and not card["capture_pending"])
                if site["kind"]=="city":
                    assert(str(card["status"]).contains("Ingreso base:"))
                    assert(str(card["status"]).contains("partida finalizada"))
                elif site["owner"]==viewer:
                    assert(card["status"]=="Partida finalizada · instalación de producción (solo consulta).")
                else:
                    assert(not str(card["status"]).contains("producción (solo consulta)"))
                checks+=1
            assert(state==frozen)
            state["fog_enabled"]=true
            state["explored"]={"0":[],"1":[]}
            var fog_frozen: Dictionary=state.duplicate(true)
            for site in state["economy"]["sites"]:
                var cell: Vector2i=site["pos"]
                if Visibility.explored_cells(state,viewer).has(cell):
                    continue
                var card: Dictionary=Context.snapshot(state,cell,viewer)
                assert(card["kind"]=="unknown")
                assert(not card["production"] and not card["capture_pending"])
                hidden+=1
            assert(state==fog_frozen)
    assert(checks>0 and hidden>0)
    print("PASS terminal tile context: %d read-only site cards, %d hidden cards, immutable state"%[checks,hidden])


# Test actual output independently of the legacy helpers. A closed view
# must never suggest a future action, regardless of actual site owner.
func _check_closed_site_inspections(base: Dictionary) -> void:
    var sites: int=0
    var hidden: int=0
    var active: int=0
    var invalid:=Vector2i(-1,-1)
    for viewer in [0,1]:
        for mode in range(5):
            var state: Dictionary=base.duplicate(true)
            match mode:
                0: state["winner"]=0
                1: state["winner"]=1
                2: state["winner"]=2
                3: state["winner"]="-1"
                4: state["faction"]=false
            var review: bool=mode<2
            var closed: String="Cerrada" if review else "No disponible"
            var frozen: Dictionary=state.duplicate(true)
            for site in state["economy"]["sites"]:
                var cell: Vector2i=site["pos"]
                var card: Dictionary=Inspect.inspect(state,"","",invalid,cell,viewer)
                var dossier: Dictionary=Dossier.inspect(state,"","",invalid,cell,viewer)
                assert(card["kind"]=="building" and dossier["kind"]=="building")
                assert(dossier["name"]==card["title"] and dossier["note"]==card["body"])
                var expected_owner: String="Neutral" if site["owner"]==-1 else ("Aliado" if site["owner"]==viewer else "Rival")
                assert(dossier["owner"]==expected_owner)
                var text: String=card["body"]
                assert(not text.contains("al finalizar el turno") and not text.contains("Lista para producir"))
                assert(not text.contains("Produce unidades") and not text.contains("Centro de mando > Producción"))
                if site["kind"]=="city":
                    assert(text.contains("Ingreso base:") and text.contains("solo consulta"))
                    assert(dossier["stats"][0]["name"]=="INGRESO BASE")
                    assert(dossier["stats"][1]=={"name":"CAPTURA","value":closed})
                else:
                    assert(dossier["stats"]==[{"name":"PRODUCCIÓN","value":closed}])
                    assert(text.contains("Producción cerrada" if review else "Producción no disponible"))
                sites+=1
            assert(state==frozen)
            state["fog_enabled"]=true
            state["explored"]={"0":[],"1":[]}
            frozen=state.duplicate(true)
            for site in state["economy"]["sites"]:
                var cell: Vector2i=site["pos"]
                if Visibility.explored_cells(state,viewer).has(cell):
                    continue
                var card: Dictionary=Inspect.inspect(state,"","",invalid,cell,viewer)
                assert(card["kind"]=="unknown")
                assert(card["body"]==("Casilla no explorada durante la partida." if review else "Casilla no explorada · acciones no disponibles."))
                assert(Dossier.inspect(state,"","",invalid,cell,viewer).is_empty())
                hidden+=1
            assert(state==frozen)
        for site in base["economy"]["sites"]:
            var cell: Vector2i=site["pos"]
            var card: Dictionary=Inspect.inspect(base,"","",invalid,cell,viewer)
            var dossier: Dictionary=Dossier.inspect(base,"","",invalid,cell,viewer)
            assert(card["kind"]=="building" and dossier["kind"]=="building")
            if site["kind"]=="city":
                assert(card["body"].contains("Captura de 20 puntos") and card["body"].contains("suma 10 por turno"))
                assert(dossier["stats"][0]["name"]=="INGRESO")
            active+=1
    assert(sites==base["economy"]["sites"].size()*10 and active==base["economy"]["sites"].size()*2 and hidden>0)
    print("PASS closed site inspections: %d closed cards, %d hidden cells, %d active recoveries, immutable states"%[sites,hidden,active])

# The fact ribbon is read-only, but must never advertise a production
# opportunity or active income for a malformed battle phase.
func _check_tile_action_phase(base: Dictionary) -> void:
    var closed: int=0
    var recovered: int=0
    for side in [0,1]:
        for fog in [false,true]:
            var state: Dictionary=base.duplicate(true)
            state["faction"]=side
            state["fog_enabled"]=fog
            var own:=Vector2i(0 if side==0 else 9,3)
            var city:=Vector2i(2,1)
            # Establish prior exploration explicitly, without moving units.
            state["explored"]={"0":[own,city],"1":[own,city]}
            var live: Dictionary=Context.snapshot(state,own,side)
            assert(live["kind"]=="building" and live["production"])
            for patch in [{"faction":null},{"faction":"0"},{"faction":false},{"faction":2},
                    {"winner":null},{"winner":"-1"},{"winner":2},
                    {"units":null},{"units":{}},{"units":false}]:
                var bad: Dictionary=state.duplicate(true)
                bad.merge(patch,true)
                # An unknown cell remains unknown; known public sites retain
                # their ownership and base income without an action promise.
                var frozen: Dictionary=bad.duplicate(true)
                var factory: Dictionary=Context.snapshot(bad,own,side)
                var urban: Dictionary=Context.snapshot(bad,city,side)
                assert(factory["kind"]=="building" and factory["owner"]=="Aliado")
                assert(not factory["production"] and not factory["capture_pending"])
                assert(factory["status"]=="Instalación de producción · acciones no disponibles.")
                assert(urban["kind"]=="building" and not urban["production"] and not urban["capture_pending"])
                assert(urban["status"].contains("Ingreso base:") and urban["status"].contains("solo consulta"))
                assert(not urban["status"].contains("del propietario"))
                assert(SiteOverlay.snapshot_at(bad,own,side)["action_phase"]=="unavailable")
                assert(bad==frozen)
                closed+=2
                assert(Context.snapshot(state,own,side)==live)
                recovered+=1
    assert(closed==80 and recovered==40)
    print("PASS tile context action phase: 80 closed site cards, 40 active recoveries, public income and immutable state")

# Independent assertions, not a rewritten legacy reference: public ownership
# must survive malformed values, fog, and terminal review without coercion.
func _check_public_inspection_authority(base: Dictionary) -> void:
    var invalid:=Vector2i(-1,-1)
    var denied: int=0
    var hidden: int=0
    var malformed_kinds: int=0
    var closed: int=0
    for side in [0,1]:
        var own:=Vector2i(0 if side==0 else 9,3)
        var rival:=Vector2i(9 if side==0 else 0,3)
        for fog in [false,true]:
            for winner in [-1,side]:
                var state: Dictionary=base.duplicate(true)
                state["faction"]=side
                state["winner"]=winner
                state["fog_enabled"]=fog
                state["explored"]={"0":[own,rival],"1":[own,rival]}
                for cell in [own,rival]:
                    for index in range(7):
                        var bad: Dictionary=state.duplicate(true)
                        var site: Dictionary=Economy.site_at(bad["economy"],cell)
                        if index==6:
                            site.erase("owner")
                        else:
                            site["owner"]=[null,str(side),float(side),bool(side),2,-3][index]
                        var frozen: Dictionary=bad.duplicate(true)
                        var public: Dictionary={}
                        var card: Dictionary=Inspect.inspect_with_site(bad,"","",invalid,cell,side,public)
                        var dossier: Dictionary=Dossier.inspect(bad,"","",invalid,cell,side)
                        assert(card["kind"]=="building" and card["title"].ends_with("sin confirmar"))
                        assert(public["marker"]["owner"]==-2 and not public["marker"]["owner_known"])
                        assert(dossier["owner"]=="Sin confirmar" and dossier["name"]==card["title"])
                        assert(not card["body"].contains("Lista para producir") and not dossier["note"].contains("Centro de mando"))
                        assert(bad==frozen)
                        denied+=1
                for kind in [null,true,"not_a_site"]:
                    var bad: Dictionary=state.duplicate(true)
                    Economy.site_at(bad["economy"],own)["kind"]=kind
                    var frozen: Dictionary=bad.duplicate(true)
                    assert(Inspect.inspect(bad,"","",invalid,own,side)["kind"]=="terrain")
                    assert(Dossier.inspect(bad,"","",invalid,own,side).is_empty())
                    assert(bad==frozen)
                    malformed_kinds+=1
                if fog:
                    var bad: Dictionary=state.duplicate(true)
                    bad["explored"]={"0":[],"1":[]}
                    assert(not Visibility.explored_cells(bad,side).has(rival))
                    Economy.site_at(bad["economy"],rival)["owner"]=str(side)
                    var frozen: Dictionary=bad.duplicate(true)
                    assert(Inspect.inspect(bad,"","",invalid,rival,side)["kind"]=="unknown")
                    assert(Dossier.inspect(bad,"","",invalid,rival,side).is_empty())
                    assert(bad==frozen)
                    hidden+=1
        for roster in [null,false,{}]:
            var bad: Dictionary=base.duplicate(true)
            bad["faction"]=side
            bad["units"]=roster
            bad["fog_enabled"]=false
            var frozen: Dictionary=bad.duplicate(true)
            var card: Dictionary=Inspect.inspect(bad,"","",invalid,own,side)
            var dossier: Dictionary=Dossier.inspect(bad,"","",invalid,own,side)
            assert(card["body"].contains("Producción no disponible"))
            assert(dossier["stats"]==[{"name":"PRODUCCIÓN","value":"No disponible"}])
            assert(bad==frozen)
            closed+=1
    assert(denied==112 and hidden==4 and malformed_kinds==24 and closed==6)
    print("PASS public inspection authority: 112 malformed owners, 24 invalid site categories, 4 hidden sites, 6 closed rosters, immutable state")

# Bind the actual compact and sidebar widgets, not just model dictionaries.
# Unknown tiles must overwrite old private labels even when a stale producer
# accidentally leaves those fields in the projection.
func _check_ribbon_redaction(base: Dictionary) -> void:
    var host:=Control.new()
    root.add_child(host)
    var redactions:int=0
    var invalid:int=0
    var recoveries:int=0
    for compact in [false,true]:
        var card: Control=Ribbon.new()
        card.compact=compact
        host.add_child(card)
        for side in [0,1]:
            var state:Dictionary=base.duplicate(true)
            state["faction"]=side
            state["fog_enabled"]=false
            var own:=Vector2i(0 if side==0 else 9,3)
            var valid:Dictionary=Context.snapshot(state,own,side)
            assert(valid["kind"]=="building" and valid["owner"]=="Aliado")
            var frozen:Dictionary=state.duplicate(true)
            var unknown:Dictionary={"kind":"unknown","location":"9,7"}
            for patch in [{"title":"PRIVATE_TITLE"},{"owner":"Rival"},{"movement":"PRIVATE_MOV"},{"defense":"PRIVATE_DEF"},{"status":"PRIVATE_PRODUCTION"},{"production":true,"capture_pending":true}]:
                card.bind_context(valid)
                assert(card.visible and card.title_label.text.contains("Aliado") and card.mobility_label.visible)
                var stale:Dictionary=unknown.duplicate(true)
                stale.merge(patch,true)
                var original:Dictionary=stale.duplicate(true)
                card.bind_context(stale)
                assert(card.visible and card.title_label.text=="ZONA SIN EXPLORAR  ·  9,7")
                assert(card.status_label.text=="El terreno permanece oculto. Envía una unidad exploradora.")
                assert(not card.mobility_label.visible and not card.defense_label.visible)
                assert(card.mobility_label.text.is_empty() and card.defense_label.text.is_empty() and stale==original)
                redactions+=1
            for patch in [{"kind":true},{"location":null},{"location":""},{"title":[]},{"movement":false},{"defense":{}},{"status":1},{"owner":0},{"owner":"PRIVATE"}]:
                card.bind_context(valid)
                var bad:Dictionary=valid.duplicate(true)
                bad.merge(patch,true)
                var original:Dictionary=bad.duplicate(true)
                card.bind_context(bad)
                assert(not card.visible and card.title_label.text.is_empty() and card.mobility_label.text.is_empty() and card.defense_label.text.is_empty() and card.status_label.text.is_empty())
                assert(bad==original)
                invalid+=1
                card.bind_context(valid)
                assert(card.visible and card.title_label.visible and card.mobility_label.visible and card.defense_label.visible and card.status_label.visible)
                assert(card.title_label.text.contains("Aliado") and card.status_label.text==valid["status"])
                recoveries+=1
            assert(state==frozen)
    assert(redactions==24 and invalid==36 and recoveries==36)
    host.queue_free()
    print("PASS tile ribbon public redaction: 24 hidden projections, 36 malformed cards cleared, 36 legal recoveries, immutable states")
