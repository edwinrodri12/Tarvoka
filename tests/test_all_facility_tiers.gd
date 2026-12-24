extends SceneTree

const Session = preload("res://scripts/core/BattleSession.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Progress = preload("res://scripts/core/FacilityProgression.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Arsenal = preload("res://scripts/core/ModernArsenal.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Marker = preload("res://scripts/ui/SiteOverlayData.gd")
const Painter = preload("res://scripts/ui/SiteOverlayPainter.gd")
const Inspect = preload("res://scripts/ui/InspectionData.gd")
const Results = preload("res://scripts/ui/ResultsData.gd")
const Info = preload("res://scripts/ui/BuildingInfoPanel.gd")
const Board = preload("res://scripts/ui/BattleTerrain3D.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var available: Array = []
    for kind in Economy.MODERN_PRODUCERS:
        for level in range(3):
            for role in Progress.UNLOCKS[kind][level]:
                assert(role not in available and Roles.valid(role))
                assert(Economy.producer_for(role,true) == kind and Progress.minimum(role) == level)
                assert(Progress.benefit(kind,level).contains(Roles.label(role)))
                available.append(role)
    assert(available.size() == Roles.ORDER.size() + Arsenal.ORDER.size())
    for side in [0,1]:
        var start := Session.start(Roles.modern_armies(),Scenarios.terrain(3),side,true,false,true,true,false,"clear",false,true)
        start["economy"]["credits"][side] = 10000
        var kinds := {}
        for site in start["economy"]["sites"]:
            if site["owner"] == side:
                assert(_verify(start,site["pos"],site["kind"],available))
                kinds[site["kind"]] = true
        assert(kinds.size() == 7)
    print("PASS 7 facilities × 3 tiers × both sides, 36 roles, income, capture, queue and saves")
    if DisplayServer.get_name() == "headless":
        print("SKIP 3D meshes require a rendering device. Run with --rendering-method gl_compatibility under Xvfb.")
    else:
        print("PASS 42 visible and hidden models")
    quit(0)

func _verify(start: Dictionary, cell: Vector2i, kind: String, roles: Array) -> bool:
    var side: int = start["faction"]
    var state := start.duplicate(true)
    var legacy := start.duplicate(true)
    legacy["economy"].erase(Progress.ENABLED)
    assert(not Session.upgrade_facility(legacy,cell)["valid"])
    for level in range(3):
        var economy: Dictionary = state["economy"]
        assert(Progress.tier(Economy.site_at(economy,cell)) == level)
        if side == 0 and DisplayServer.get_name() != "headless":
            assert(_models(state,cell,level))
        if kind == "city":
            var income: int = [250,375,550][level]
            assert(Economy.income_for(economy,side) == income)
            var marker := Marker.snapshot_at(state,cell,side)
            assert(marker["income"] == income and marker["visual_level"] == level+1)
            assert(Painter.selected_caption(marker) == "+%d / turno" % income)
            assert(Inspect.inspect(state,"","",cell,cell,side)["body"].contains("+%d" % income))
            var panel := Info.new()
            root.add_child(panel)
            marker["valid"] = true
            panel.bind_site(marker,false)
            assert(panel.income_label.text.contains("+%d" % income))
            panel.free()
            var final := state.duplicate(true)
            final["winner"] = side
            assert(Results.report(final)["income"][side] == income)
            var hidden := Economy.site_at(Visibility.observed_state(state,1-side)["economy"],cell)
            assert(not hidden.has(Progress.TIER) and not hidden.has("produced_turn"))
            assert(Economy.income_for(economy,1-side) == 250)
            assert(not Economy.can_purchase_any(state,cell,roles))
        else:
            for role in roles:
                if Economy.producer_for(role,true) != kind:
                    continue
                assert(Economy.can_purchase(legacy,cell,role))
                var unlocked: bool = Progress.minimum(role) <= level
                assert(Economy.can_purchase(state,cell,role) == unlocked)
                assert(Economy.can_purchase_any(state,cell,[role]) == unlocked)
                var purchase := Session.purchase(state,cell,role)
                assert(purchase["valid"] == unlocked)
                if unlocked:
                    assert(not Session.upgrade_facility(purchase["state"],cell)["valid"])
        var result := Session.upgrade_facility(state,cell)
        if level == 2:
            assert(not result["valid"])
            break
        assert(result["valid"] and result["cost"] > 0)
        state = Codec.decode(Codec.encode(result["state"]))
        assert(state == result["state"])
        assert(state["economy"]["credits"][side] == economy["credits"][side]-result["cost"])
        assert(not Session.upgrade_facility(state,cell)["valid"])
        assert(not Economy.can_purchase_any(state,cell,roles))
        var before: int = state["economy"]["credits"][side]
        state = Session.end_turn(Session.end_turn(state)["state"])["state"]
        assert(state["economy"]["credits"][side] == before + Economy.income_for(state["economy"],side))
    if kind == "city":
        var other := Session.end_turn(state)["state"] as Dictionary
        for unit in other["units"]:
            if unit["faction"] != side and unit["role"] == "line":
                unit["pos"] = cell
        var partial: Dictionary = Session.end_turn(other)["state"]
        var contested := Economy.site_at(partial.economy,cell)
        assert(contested.owner==side and contested[Progress.TIER]=="III")
        assert(contested.capture.left==10 and Economy.income_for(partial.economy,side)==550)
        assert(Codec.decode(Codec.encode(partial))==partial)
        var claimed: Dictionary = Session.end_turn(Session.end_turn(partial).state).state
        var site := Economy.site_at(claimed["economy"],cell)
        assert(site["owner"] == 1-side and not site.has("produced_turn") and not site.has(Progress.TIER))
        assert(Economy.income_for(claimed["economy"],1-side) == 500)
        assert(Codec.decode(Codec.encode(claimed)) == claimed)
        var bad := state.duplicate(true)
        Economy.site_at(bad["economy"],cell).erase("produced_turn")
        assert(Codec.encode(bad).is_empty())
    return true

func _models(state: Dictionary, cell: Vector2i, level: int) -> bool:
    var before := state.duplicate(true)
    for visible in [true,false]:
        var parent := Node3D.new()
        var drawn := Board._make_sites(parent,state,{cell:{"seen":true,"visible":visible}})
        assert(drawn == 1)
        var model := parent.get_child(0)
        var visual: int = model.get_meta("visual_tier",model.get_meta("visual_level",-1))
        assert(visual == (level+1 if visible else 1))
        assert(model.get_meta("owner_public") == (0 if visible else -1))
        parent.free()
    assert(before == state)
    return true
