extends Control
class_name TarvokaTouchBoard
const Language = preload("res://scripts/lang/Language.gd")

# Campaign scene listeners are opt-in; normal skirmishes are unaffected.
signal tactical_action_committed(facts: Dictionary)
signal tactical_phase_completed(completed_side: int)

const Flash = preload("res://scripts/ui/CommanderFlash.gd")
const ActionShow = preload("res://scripts/ui/CampaignActionShow.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Conquest = preload("res://scripts/core/ConquestOpening.gd")
const Commands = preload("res://scripts/core/MatchCommands.gd")
const Opening = preload("res://scripts/core/OpeningBalance.gd")
const BasicAI = preload("res://scripts/core/BasicAI.gd")
const Thinking = preload("res://scripts/core/AIThinking.gd")
const Orders = preload("res://scripts/lan/LanOrders.gd")
const BattleCodec = preload("res://scripts/core/SaveCodec.gd")
const SaveStore = preload("res://scripts/core/SaveStore.gd")
const TacticalHints = preload("res://scripts/core/TacticalHints.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Arsenal = preload("res://scripts/core/ModernArsenal.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const ReviewVisibility = preload("res://scripts/ui/BattleReviewVisibility.gd")
const VisualStyle = preload("res://scripts/ui/VisualStyle.gd")
const Winter = preload("res://scripts/ui/WinterBattleBiome.gd")
const Weather = preload("res://scripts/core/Weather.gd")
const WeatherPainter = preload("res://scripts/ui/WeatherPainter.gd")
const BattleVFX = preload("res://scripts/ui/BattleVFX.gd")
const SfxPlayer = preload("res://scripts/audio/SfxPlayerV1.gd")
const SfxMixer = preload("res://scripts/audio/SfxMixerV1.gd")
var _sfx: Node
# One audio owner for the live board and its optional 3D presentation.
var _sfx_3d_owner: WeakRef
var _sfx_3d_receipts: Array[Dictionary]=[]
var _sfx_flush_scheduled:=false
const Identity = preload("res://scripts/ui/FactionIdentity.gd")
const SiteOverlayData = preload("res://scripts/ui/SiteOverlayData.gd")
const TacticalAlerts = preload("res://scripts/ui/TacticalAlertsData.gd")
const AlertPainter = preload("res://scripts/ui/TacticalAlertPainter.gd")
const ThreatData = preload("res://scripts/ui/ThreatAwarenessData.gd")
const ThreatPainter = preload("res://scripts/ui/ThreatAwarenessPainter.gd")
const ComparisonPainter = preload("res://scripts/ui/DestinationComparisonPainter.gd")
const SiteOverlayPainter = preload("res://scripts/ui/SiteOverlayPainter.gd")
const CampOverlay = preload("res://scripts/ui/CampMapOverlay.gd")
const CommandArt = preload("res://scripts/ui/CommandCityArtV14.gd")
const IsoProjection = preload("res://scripts/ui/IsoProjection.gd")
const RouteMotion = preload("res://scripts/ui/BattleRouteMotion.gd")
const IsoRenderer = preload("res://scripts/ui/IsoRenderer.gd")
const VisualBudget = preload("res://scripts/ui/VisualBudget.gd")
const WIDTH := 10
const HEIGHT := 8
var state: Dictionary = {}
var current_scenario_id := 0
var symmetric_setup := false
var specialized_roster := false
var modern_roster := false
var round_limit := 0 # Rounds of the next match; 0 is no limit.
var computer_level := "" # Of the next match, as Difficulty stores it.
var ai_enabled := true # Faction 1 is computer-controlled; disable for local two-player tests.
# Presentation only. Initial/load recovery stays synchronous for compatibility.
var ai_detailed := false
# The computer thinks on another thread and the screen goes on. Main turns it
# on for the player; without it a whole turn is resolved within the call.
var ai_background := false
var _thinking: Thinking = null
var _dropped_thinking: Array[Thinking] = [] # Finishing the order they had begun.
var _ai_quiet := false # Opening or loaded match: resolved without showing it.
# Somebody on another phone commands the rival side (scripts/lan). While
# they play, the board waits and shows their orders like the computer's.
var remote: Node = null
var _ai_running := false
var _ai_actions_left := 0
var _ai_counts: Dictionary = {}
var _ai_delay := 0.0
var _power_pause := 0.0 # What a leader did is seen before the next order.
var _ai_last_action_observable := false
var _ai_last_action_attack := false
var _ai_start_credits := 0
var _ai_report_credits := false
const AI_PRESENTATION_INTERVAL := 0.60
var autosave_enabled := false # Enabled by Main after board initializes; tests opt in explicitly.
var autosave_path := "user://tarvoka_autosave_v1.json"
var autosave_warning := ""
# A failed New Game save must not turn the old battle into the new
# battle's recovery point on the next ordinary autosave.
var _autosave_reset_pending := false
var campaign_locked := false
var campaign_markers: Array[Vector2i] = []
var selected_id := "":
    set(value):
        if value != selected_id:
            landing_id = "" # A landing belongs to the transport in hand.
        selected_id = value
var inspected_enemy_id := "" # Only currently visible enemy, never saved.
var require_order_confirmation := false # Main enables safer two-stage taps; legacy test boards remain immediate.
var pending_order: Dictionary = {}
var selected_factory_pos := Vector2i(-1,-1)
var inspected_cell := Vector2i(-1,-1) # UI-only terrain/building inspection; not saved.
var _site_overlay_key := -1
var _site_overlay_snapshot: Array = []
var _alert_marker_cache_key := -1
var _alert_marker_snapshot: Array = []
var threat_preview_enabled := false
var _threat_preview_key := -1
var _threat_preview_snapshot: Dictionary = {}
# Completely transient UI state: never written into Session or save data.
var compare_mode := false
var compare_candidates: Array[Vector2i] = []
var _compare_signature := -1
var _compare_state_ref:Dictionary={}
var message := "Selecciona una unidad."
var last_enemy_turn_report := ""
var last_economy_report := ""
var touch_origin := Vector2.ZERO
var touch_active := false
var touch_finger_index := -1
var touch_cancelled := false
# Every physical finger has its own position. Multitouch gestures consume
# all their releases so they never accidentally select or attack.
var _touch_points: Dictionary = {}
var _pinch_distance := 0.0
var _pinch_midpoint := Vector2.ZERO
# Display-only camera, never serialized into BattleSession.
var view_zoom := 1.0
var view_pan := Vector2.ZERO
var iso_enabled := false
var battery_saver := false
# The 3D ground of a mission lies over all of it: nothing is drawn underneath.
var covered := false:
    set(value):
        if covered != value:
            covered = value
            queue_redraw()
var ambient_redraw_count := 0 # Test diagnostics, no save changes.
var iso_zoom := 1.0
var iso_pan := Vector2.ZERO
var motion_effects: Array[Dictionary] = []
var unit_headings: Dictionary = {}
# Largest presentation step per frame (20 FPS floor for effect timing).
const MAX_EFFECT_STEP := 0.05
var art_phase := 0.0
var _ambient_accum := 0.0
# Presentation-only transition: no influence on weather rules or saves.
var weather_visual_previous := "clear"
var weather_visual_current := "clear"
var weather_blend := 1.0
const WEATHER_TRANSITION_SECONDS := 1.4
const TAP_DRAG_LIMIT := 18.0
const COMBAT_EFFECT_SECONDS := 0.55
const HitTiming = preload("res://scripts/ui/HitTiming.gd")
const ActionTimeline = preload("res://scripts/ui/ActionTimeline.gd")
# An observed enemy attack stays on screen until its impact, the damage and
# the answer have been seen; moves keep the shorter cadence.
const AI_ATTACK_INTERVAL := 1.20
# Numbers each presented exchange, so a view shows every one exactly once.
static var _effect_serial := 0
# Visual-only state. Never exported to save files or read by game rules.
var combat_effects: Array[Dictionary] = []
var mend_effects: Array[Dictionary] = []
# The turn of the rival is resolved at once, but seen as in the story: one
# order after another, each with its sound when its moment comes. So it is in
# the first chapter and in the Academy, and in a skirmish, where every turn
# comes whole from the thread that thinks it.
var quick_show := false
var _timeline: ActionTimeline
# How many turns have been told: whoever draws the battle knows by it that the
# next picture begins where the last one ended.
var told_turns := 0
# The longest one of them takes; and all those between two of the player.
const TOLD_SECONDS := 6.0
const TOLD_IN_ALL := 12.0
const TOLD_FASTEST := 0.35 # Beyond this, nobody could follow it.
# Nothing is told to an empty seat. A player who ends the turn from a menu
# takes a moment to be back at the map: it waits for that, and not longer.
const BACK_AT_THE_MAP := 1.5
var _away := 0.0
var _told_left := 0.0
var _told_from: Dictionary = {} # The battle when that turn began.
var _cards: Array[Dictionary] = [] # Leaders whose power is still to be told.
var _watch: Array = [] # [battle, viewer, tiles in sight], for "_watched".

func _ready() -> void:
    mouse_filter = Control.MOUSE_FILTER_STOP
    _sfx=SfxPlayer.new()
    add_child(_sfx)
    new_game()

func new_game(scenario_id: int = 0, symmetric: bool = false, fog_mode: bool = false, relay_mode: bool = false, specialized: bool = false, economy_mode: bool = false, modern: bool = false, first_faction: int = 0, map_seed: int = 0, map_dimensions: Vector2i = Vector2i(10,8), chosen_factions: Dictionary = {}, weather: String = "clear", dynamic_weather: bool = false,
        visual_biome: String = Winter.TEMPERATE, conquest: bool = false, evolution: bool = false, basic_intel: bool = false, signal_target: int = Session.Relays.DEFAULT_TARGET, format: String = "", nations: Array = [], without: Array = [], sky_seed: int = 0) -> void:
    var conquest_start: Dictionary = {}
    # Several commands per side: only in Conquest, without relays.
    if not format.is_empty() and (not conquest or relay_mode):
        return
    if conquest:
        if not Conquest.available(scenario_id,map_dimensions) or (Scenarios.uses_seed(scenario_id) and not Scenarios.valid_seed(map_seed)):
            return
        var field: Array = Scenarios.selected_terrain(scenario_id,map_dimensions,map_seed,
            visual_biome if Winter.valid(visual_biome) else Winter.TEMPERATE)
        conquest_start = Conquest.deploy(scenario_id,field,Conquest.town_seed(scenario_id,map_seed),without) if format.is_empty() else Conquest.deploy_format(format,field,not ai_enabled,Conquest.town_seed(scenario_id,map_seed),without)
        if conquest_start["economy"].is_empty():
            return
        if not format.is_empty() and not nations.is_empty():
            var data: Dictionary = conquest_start["economy"][Identity.Commands.FIELD]
            data[Identity.Commands.NATIONS] = Identity.roster(Identity.resolved(chosen_factions),Commands.edges(conquest_start["economy"]),nations).duplicate()
        if evolution and Economy.is_district_economy(conquest_start["economy"]):
            Session.Progression.enable(conquest_start["economy"])
    _reset_ai_presentation()
    campaign_locked = false
    campaign_markers.clear()
    symmetric_setup = conquest or symmetric
    specialized_roster = conquest or specialized or modern
    modern_roster = conquest or modern
    var enemy_hp: int = 10 if symmetric else 8
    var enemy_attack: int = 5 if symmetric else 4
    if not Rules.supported_size(map_dimensions):
        map_dimensions = Vector2i(10,8)
    view_zoom = 1.0
    view_pan = Vector2.ZERO
    iso_zoom = 1.0
    iso_pan = Vector2.ZERO
    _reset_battle_interaction()
    motion_effects.clear()
    unit_headings.clear()
    var is_seeded: bool = Scenarios.uses_seed(scenario_id) and Scenarios.valid_seed(map_seed)
    current_scenario_id = scenario_id if is_seeded else (scenario_id if scenario_id >= 0 and scenario_id < Scenarios.LABELS.size() else 0)
    var chosen_biome: String = visual_biome if Winter.valid(visual_biome) else Winter.TEMPERATE
    var terrain: Array = Scenarios.selected_terrain(current_scenario_id,map_dimensions,map_seed,chosen_biome)
    var units: Array = [
        {"id":"A","faction":0,"hp":10,"pos":Vector2i(1,2),"move_points":3,"attack":5,"defense":0,"cover":0,"acted":false},
        {"id":"B","faction":0,"hp":10,"pos":Vector2i(1,5),"move_points":3,"attack":5,"defense":0,"cover":0,"acted":false},
        {"id":"X","faction":1,"hp":enemy_hp,"pos":Vector2i(8,2),"move_points":3,"attack":enemy_attack,"defense":0,"cover":0,"acted":false},
        {"id":"Y","faction":1,"hp":enemy_hp,"pos":Vector2i(8,5),"move_points":3,"attack":enemy_attack,"defense":0,"cover":0,"acted":false}
    ]
    if specialized_roster:
        units = Roles.experimental_armies(symmetric)
    if modern_roster:
        # Nobody starts with a machine whose base is not in this match.
        units = Roles.modern_armies(symmetric).filter(func(unit): return Conquest.Economy.producer_for(unit["role"],true) not in without)
    if conquest:
        units = conquest_start["units"]
    if fog_mode and not specialized_roster:
        # Classic recon scouts are mirrored: mobility 4, sight 5.
        units.append({"id":"S","faction":0,"hp":6,"pos":Vector2i(1,3),"move_points":4,"attack":2,"defense":0,"cover":0,"vision":5,"acted":false})
        units.append({"id":"Z","faction":1,"hp":6,"pos":Vector2i(8,3),"move_points":4,"attack":2,"defense":0,"cover":0,"vision":5,"acted":false})
    if map_dimensions != Vector2i(10,8) and not conquest:
        for unit in units:
            var old: Vector2i = unit["pos"]
            unit["pos"] = Vector2i(Scenarios.scale_x(old.x,map_dimensions),
                Scenarios.scale_y(old.y,map_dimensions))
    var opener: int = first_faction if first_faction in [0,1] else 0
    # Where a relay or a city cannot stand in its usual cell.
    var moved: Dictionary = {}
    if conquest and relay_mode:
        moved = Scenarios.moved_posts(terrain,(conquest_start["economy"]["sites"]+units).map(func(piece): return piece["pos"]))
    elif current_scenario_id == Scenarios.WORLD_SCENARIO_ID and not conquest:
        moved = Scenarios.moved_posts(terrain)
    state = Session.start(units, terrain, opener, fog_mode, relay_mode, conquest or economy_mode, modern_roster, true, weather, dynamic_weather, evolution and not conquest, signal_target, moved)
    if dynamic_weather and sky_seed > 0:
        state["weather_cycle"] = Weather.random_cycle(sky_seed,Weather.from_state(state),chosen_biome)
    # Medium and large maps: each side's installations stand together.
    var rebuilt := false
    if not conquest and state.get("economy",{}).get("modern",false):
        if current_scenario_id in [Scenarios.WORLD_SCENARIO_ID,Scenarios.GEOGRAPHIC_SCENARIO_ID]:
            Conquest.Layout.settle_shipyards(state["terrain"],state["economy"])
            rebuilt = true
        if not without.is_empty():
            state["economy"]["sites"] = state["economy"]["sites"].filter(func(site): return site["kind"] not in without)
            rebuilt = true
        rebuilt = Conquest.Layout.gather(state["terrain"],state["economy"],state["units"]) or rebuilt
    if rebuilt and fog_mode:
        state.erase("contacts")
        state.erase("explored")
        Visibility.update_exploration_owned(state)
    if conquest:
        # Initial sight comes from the conquest districts, never legacy bases.
        Session.adopt_economy(state,conquest_start["economy"])
    if evolution:
        Opening.compensate(state)
    if basic_intel:
        state.enemy_intel="basic"
    if computer_level != "":
        state["ai_level"] = computer_level
    if round_limit > 0 and state.has("economy") and not Session.Commands.everyone_alone(state["economy"]):
        state["round_limit"] = round_limit
    # Persistent decorative setting: separate from snow weather penalties.
    # Omitted from normal/legacy matches to preserve v1 save payloads.
    if Winter.valid(visual_biome) and visual_biome != Winter.TEMPERATE:
        state[Winter.FIELD] = visual_biome
    weather_visual_current = Weather.from_state(state)
    weather_visual_previous = weather_visual_current
    weather_blend = 1.0
    if Identity.is_valid(chosen_factions):
        # Two engine sides. In evolution matches the chosen commander also selects the power.
        state[Identity.STATE_FIELD] = chosen_factions.duplicate(true)
    state = Session.open_camps(state)
    inspected_cell = Vector2i(-1,-1)
    if is_seeded:
        state["map_seed"] = map_seed
        if current_scenario_id==Scenarios.GEOGRAPHIC_SCENARIO_ID:
            state[Scenarios.GEOGRAPHY_FIELD] = Scenarios.GEOGRAPHY_VERSION
        elif current_scenario_id==Scenarios.WORLD_SCENARIO_ID:
            state[Scenarios.GEOGRAPHY_FIELD] = Scenarios.WORLD_VERSION
    selected_factory_pos = Vector2i(-1,-1)
    selected_id = ""
    inspected_enemy_id = ""
    pending_order.clear()
    _clear_destination_comparison()
    message = "Apertura equilibrada: %d órdenes disponibles para quien comienza." % Opening.remaining(state)
    if evolution and Opening.reply_signal(state) > 0:
        message += " Quien responde empieza con %d de señal." % Opening.reply_signal(state)
    last_enemy_turn_report = ""
    last_economy_report = ""
    combat_effects.clear()
    mend_effects.clear()
    if is_instance_valid(_sfx):
        _sfx.stop_all()
    # When the user selects Red to open a single-player battle, complete
    # precisely one real AI turn BEFORE saving the starting human state.
    # Local two-player games leave Red's opening completely manual.
    if _computer_on_duty() and int(state.get("winner",-1)) == -1:
        _play_ai_turn()
    _write_autosave(false)
    queue_redraw()

func set_battery_saver(enabled: bool) -> void:
    battery_saver = enabled
    _ambient_accum = 0.0
    queue_redraw()

func set_isometric(enabled: bool) -> void:
    iso_enabled = enabled
    _ambient_accum = 0.0
    touch_active = false
    touch_finger_index = -1
    touch_cancelled = false
    _touch_points.clear()
    _pinch_distance = 0.0
    _pinch_midpoint = Vector2.ZERO
    queue_redraw()

func change_iso_zoom(direction: int) -> void:
    if not iso_enabled or direction == 0:
        return
    iso_zoom = clampf(iso_zoom * (1.2 if direction > 0 else 1.0/1.2),
        IsoProjection.MIN_ZOOM, IsoProjection.MAX_ZOOM)
    queue_redraw()

func reset_iso_camera() -> void:
    iso_zoom = 1.0
    iso_pan = Vector2.ZERO
    queue_redraw()

func focus_iso_cell(cell: Vector2i) -> bool:
    if not iso_enabled or not Rules.inside(cell,state.get("terrain",[])):
        return false
    iso_pan = size*0.5 - IsoProjection.center(cell,size,iso_zoom,Vector2.ZERO,map_dimensions())
    queue_redraw()
    return true

func screen_cell(point: Vector2) -> Vector2i:
    if iso_enabled:
        return IsoProjection.screen_to_cell(point,size,iso_zoom,iso_pan,map_dimensions())
    var tile: float = _cell_size()
    if tile <= 0.0:
        return Vector2i(-1,-1)
    var relative: Vector2 = point - _board_origin()
    var dimensions: Vector2i = map_dimensions()
    if relative.x < 0.0 or relative.y < 0.0 or relative.x >= dimensions.x*tile or relative.y >= dimensions.y*tile:
        return Vector2i(-1,-1)
    return Vector2i(int(relative.x/tile),int(relative.y/tile))

func map_dimensions() -> Vector2i:
    return Rules.map_size(state.get("terrain",[])) if state.get("terrain") is Array else Vector2i(WIDTH,HEIGHT)

func change_view_zoom(direction: int) -> void:
    if iso_enabled:
        change_iso_zoom(direction)
        return
    if direction == 0:
        return
    view_zoom = clampf(view_zoom * (1.3 if direction > 0 else (1.0/1.3)),1.0,4.0)
    queue_redraw()

func reset_view_camera() -> void:
    if iso_enabled:
        reset_iso_camera()
        return
    view_zoom = 1.0
    view_pan = Vector2.ZERO
    queue_redraw()

func focus_view_cell(cell: Vector2i) -> bool:
    if iso_enabled:
        return focus_iso_cell(cell)
    var dims: Vector2i = map_dimensions()
    if cell.x < 0 or cell.y < 0 or cell.x >= dims.x or cell.y >= dims.y:
        return false
    var tile: float = _cell_size()
    view_pan = size*0.5 - ((size-Vector2(dims)*tile)*0.5 + (Vector2(cell)+Vector2(0.5,0.5))*tile)
    queue_redraw()
    return true

# Fit small tactical maps fully after resizing a device. Keeping the whole
# 10x8 map on screen matters more than centering the player's left-side units.
# Large maps continue using frame_player_force for readable unit zoom.
func frame_small_map() -> bool:
    var dimensions: Vector2i = map_dimensions()
    if size.x < 10.0 or size.y < 10.0 or dimensions.x > 12 or dimensions.y > 10:
        return false
    if iso_enabled:
        iso_zoom = 1.0
        iso_pan = Vector2.ZERO
    else:
        view_zoom = 1.0
        view_pan = Vector2.ZERO
    queue_redraw()
    return true

# Only the camera changes. Frame the player's visible army near the
# middle of the screen instead of opening a 40x30 map as tiny tiles.
# This is called on first layout, loading a match and changing projection,
# not from _process (so user panning/zooming is never overridden).
func frame_player_force() -> bool:
    if size.x < 10.0 or size.y < 10.0 or not state.has("units"):
        return false
    var viewer: int = presentation_viewer()
    var count := 0
    var location := Vector2.ZERO
    for unit in state["units"]:
        if not unit is Dictionary or int(unit.get("faction",-1)) != viewer or int(unit.get("hp",0)) <= 0:
            continue
        if not unit.get("pos",null) is Vector2i:
            continue
        location += Vector2(unit["pos"])
        count += 1
    if count == 0:
        return false
    var dimensions: Vector2i = map_dimensions()
    if dimensions.x <= 0 or dimensions.y <= 0:
        return false
    location /= float(count)
    var cell := Vector2i(clampi(roundi(location.x),0,dimensions.x-1),
        clampi(roundi(location.y),0,dimensions.y-1))
    if iso_enabled:
        iso_zoom = 2.6 if dimensions.x >= 40 else (2.05 if dimensions.x >= 24 else 1.0)
        iso_zoom = clampf(iso_zoom,IsoProjection.MIN_ZOOM,IsoProjection.MAX_ZOOM)
        iso_pan = size * 0.5 - IsoProjection.center(cell,size,iso_zoom,Vector2.ZERO,dimensions)
    else:
        view_zoom = 2.15 if dimensions.x >= 40 else (1.65 if dimensions.x >= 24 else 1.0)
        var tile: float = _cell_size()
        view_pan = size * 0.5 - ((size - Vector2(dimensions)*tile)*0.5 +
            (Vector2(cell)+Vector2(0.5,0.5))*tile)
    queue_redraw()
    return true

func _cell_size() -> float:
    var dims: Vector2i = map_dimensions()
    if dims.x <= 0 or dims.y <= 0:
        return 0.0
    return minf(size.x / float(dims.x), size.y / float(dims.y)) * view_zoom

func _board_origin() -> Vector2:
    var tile: float = _cell_size()
    return (size - Vector2(map_dimensions()) * tile) * 0.5 + view_pan

# Completely opaque unknown cells prevent even subtle color-based terrain
# leaks; previously explored cells retain a dim, recognizable map surface.
static func fog_cover_color(has_explored: bool) -> Color:
    return Color(0.025, 0.035, 0.05, 0.73) if has_explored else Color(0.015, 0.025, 0.04, 1.0)

func site_overlay_snapshots() -> Array:
    if not state.has("economy"):
        return []
    # Derive only when battle data or sight changes, never on every idle frame.
    # UI-only selection is passed to painters, not stored in the snapshot.
    var key: int = hash([state.get("units",[]),state.get("economy",{}),state.get("faction",-1),
        state.get("winner",-1),state.get("fog_enabled",false),state.get("explored",{})])
    if key != _site_overlay_key:
        _site_overlay_key = key
        _site_overlay_snapshot = SiteOverlayData.snapshots(state,0)
    return _site_overlay_snapshot

# Reuse the same authoritative, redacted alert feed for both map renderers.
# No rule or save operation ever consumes these visualization-only markers.
func alert_marker_snapshots() -> Array:
    var viewer: int = 0 if ai_enabled else int(state.get("faction",0))
    var key: int = hash([state,ai_enabled,viewer])
    if key != _alert_marker_cache_key:
        _alert_marker_cache_key = key
        _alert_marker_snapshot = TacticalAlerts.build(
            state,viewer,ai_enabled).get("markers",[])
    return _alert_marker_snapshot

func threat_preview() -> Dictionary:
    if not threat_preview_enabled:
        return {"valid":false,"cells":{}}
    var viewer: int = 0 if ai_enabled else int(state.get("faction",0))
    var key: int = hash([state,selected_id,ai_enabled,viewer])
    if key != _threat_preview_key:
        _threat_preview_key = key
        _threat_preview_snapshot = ThreatData.preview(state,selected_id,viewer,ai_enabled)
    return _threat_preview_snapshot

func _clear_destination_comparison()->void:
    compare_mode=false
    compare_candidates.clear()
    _compare_state_ref={}
    _compare_signature=-1

func _compare_key() -> int:
    return hash([state,selected_id,ai_enabled])

func _comparison_context_available()->bool:
    var side:int=int(state.get("faction",-1))
    return not campaign_locked and not _ai_running and not selected_id.is_empty() and pending_order.is_empty() and int(state.get("winner",-1))==-1 and side in [0,1] and (not ai_enabled or side==0)

func can_compare_destinations()->bool:
    return _comparison_context_available() and not TacticalHints.for_unit(state,selected_id).get("moves",{}).is_empty()

func comparison_state_replaced()->bool:
    return compare_mode and not is_same(state,_compare_state_ref)

func comparison_cells() -> Array[Vector2i]:
    if not compare_mode:
        return []
    if comparison_state_replaced() or not _comparison_context_available() or _compare_key()!=_compare_signature:
        _clear_destination_comparison()
        return []
    return compare_candidates.duplicate()

func toggle_destination_comparison() -> bool:
    if compare_mode:
        _clear_destination_comparison()
        message = "Comparación de destinos cerrada."
        queue_redraw()
        return false
    if not _comparison_context_available():
        message = "Selecciona primero una unidad disponible y cancela cualquier orden pendiente."
        return false
    if not can_compare_destinations():
        message = "Esta unidad no tiene movimientos disponibles para comparar."
        return false
    compare_mode = true
    compare_candidates.clear()
    _compare_signature = _compare_key()
    _compare_state_ref=state
    message = "COMPARAR: toca hasta tres casillas azules. Tócalas otra vez para quitarlas."
    queue_redraw()
    return true

func toggle_compared_cell(cell: Vector2i) -> bool:
    comparison_cells() # Reject a stale saved game, unit selection or turn.
    if not compare_mode or not Rules.inside(cell,state.get("terrain",[])):
        return false
    if not TacticalHints.for_unit(state,selected_id).get("moves",{}).has(cell):
        message = "Solo puedes comparar destinos azules legales para la unidad seleccionada."
        return false
    if cell in compare_candidates:
        compare_candidates.erase(cell)
    elif compare_candidates.size() < 3:
        compare_candidates.append(cell)
    else:
        message = "Máximo tres destinos. Quita uno para comparar otro."
        queue_redraw()
        return false
    message = "Comparación: %d/3 destinos marcados. Elige una opción en el panel para preparar el movimiento." % compare_candidates.size()
    queue_redraw()
    return true

func stage_compared_destination(cell: Vector2i) -> bool:
    var chosen: Array[Vector2i] = comparison_cells()
    if not compare_mode or not pending_order.is_empty() or not (cell in chosen):
        return false
    if not TacticalHints.for_unit(state,selected_id).get("moves",{}).has(cell):
        return false
    # Mandatory two-stage safety even on a board without Main. The ordinary
    # confirm handler still revalidates the order before any movement occurs.
    pending_order = {"unit_id":selected_id,"cell":cell,"kind":"move","target_id":""}
    _clear_destination_comparison()
    message = "Destino (%d,%d) preparado. Debes pulsar Confirmar movimiento." % [cell.x+1,cell.y+1]
    queue_redraw()
    return true

# Single-player keeps the human side during enemy animation; local play
# exposes only the active human faction's battlefield information.
func presentation_viewer(snapshot: Dictionary = {}) -> int:
    var current: Dictionary = state if snapshot.is_empty() else snapshot
    return 0 if ai_enabled else clampi(int(current.get("faction",0)),0,1)

func _draw() -> void:
    if covered:
        return
    if iso_enabled:
        IsoRenderer.draw_board(self,state,selected_id,selected_factory_pos,
            pending_order,combat_effects,iso_zoom,iso_pan,motion_effects,art_phase,unit_headings,battery_saver,
            inspected_enemy_id,site_overlay_snapshots(),inspected_cell,threat_preview(),
            comparison_cells(),weather_visual_previous,weather_blend,presentation_viewer())
        _draw_campaign_markers()
        AlertPainter.draw_iso(self,alert_marker_snapshots(),size,
            iso_zoom,iso_pan,map_dimensions(),battery_saver)
        return
    var tile := _cell_size()
    var origin := _board_origin()
    var font := ThemeDB.fallback_font
    var fog: bool = ReviewVisibility.fog_active(state)
    var viewer: int = presentation_viewer()
    var sight: Dictionary = Visibility.sight_snapshot(state,viewer) if fog else {}
    var visible: Dictionary = sight.get("visible",{})
    var explored: Dictionary = sight.get("explored",{})
    var dimensions: Vector2i = map_dimensions()
    var visual_biome: String = Winter.from_state(state)
    for y in range(dimensions.y):
        for x in range(dimensions.x):
            var pos := origin + Vector2(x, y) * tile
            var terrain_type := str(state.get("terrain", [])[y][x])
            var terrain_color: Color = Weather.blended_tint(
                VisualStyle.terrain_color(terrain_type,x,y,visual_biome),
                weather_visual_previous,Weather.from_state(state),weather_blend)
            draw_rect(Rect2(pos, Vector2.ONE * tile), terrain_color)
            # Subtle tile relief reads as depth without changing top-down touch geometry.
            draw_line(pos + Vector2(1, 1), pos + Vector2(tile - 1, 1), terrain_color.lightened(0.25), maxf(1.0, tile * 0.024))
            draw_line(pos + Vector2(1, tile - 1), pos + Vector2(tile - 1, tile - 1), terrain_color.darkened(0.35), maxf(1.0, tile * 0.024))
            draw_rect(Rect2(pos, Vector2.ONE * tile), Color(0.48, 0.55, 0.53, 0.60), false, 1.0)
            # Simple self-contained symbols, no borrowed art or sprite assets.
            if visual_biome != Winter.TEMPERATE:
                Winter.draw_biome_classic(self,terrain_type,pos,tile,visual_biome)
            elif terrain_type == "forest":
                draw_circle(pos + tile * Vector2(0.29, 0.31), tile * 0.09, Color(0.25, 0.53, 0.27))
                draw_circle(pos + tile * Vector2(0.65, 0.27), tile * 0.11, Color(0.20, 0.45, 0.22))
            elif terrain_type == "road":
                draw_line(pos + tile * Vector2(0.12, 0.51), pos + tile * Vector2(0.88, 0.51), Color(0.71, 0.65, 0.47, 0.70), maxf(1.0, tile * 0.035))
            elif terrain_type == "mountain":
                var triangle := PackedVector2Array([
                    pos + tile * Vector2(0.18, 0.77),
                    pos + tile * Vector2(0.52, 0.23),
                    pos + tile * Vector2(0.85, 0.77)
                ])
                draw_colored_polygon(triangle, Color(0.53, 0.58, 0.65, 0.70))
            elif terrain_type == "water":
                draw_line(pos + tile * Vector2(0.19, 0.40), pos + tile * Vector2(0.79, 0.40), Color(0.38, 0.66, 0.86, 0.80), maxf(1.0, tile * 0.025))
                draw_line(pos + tile * Vector2(0.12, 0.62), pos + tile * Vector2(0.72, 0.62), Color(0.38, 0.66, 0.86, 0.65), maxf(1.0, tile * 0.025))
            # Render precipitation on terrain before fog, so neither
            # unknown locations nor unseen enemy positions gain new detail.
            WeatherPainter.draw_classic(self,Vector2i(x,y),pos,tile,
                Weather.from_state(state),battery_saver)
            if fog:
                var spot := Vector2i(x, y)
                if not visible.has(spot):
                    # Previously seen terrain remains dim; unknown areas are dark.
                    var shade: Color = fog_cover_color(explored.has(spot))
                    draw_rect(Rect2(pos, Vector2.ONE * tile), shade)
    # Mission markers are objectives, not selectable enemy units. Under fog,
    # unknown objectives are concealed, while already explored objectives
    # remain marked without revealing their CURRENT owner until visible.
    if state.has("control"):
        for node in state["control"]["nodes"]:
            var objective_cell: Vector2i = node["pos"]
            if fog and not explored.has(objective_cell):
                continue
            var known_owner: int = int(node["owner"]) if not fog or visible.has(objective_cell) else -1
            var signal_color := Color(0.95, 0.76, 0.30)
            if known_owner == 0:
                signal_color = Color(0.30, 0.68, 1.0)
            elif known_owner == 1:
                signal_color = Color(1.0, 0.45, 0.36)
            var signal_center: Vector2 = origin + (Vector2(objective_cell) + Vector2(0.5, 0.5)) * tile
            var marker: PackedVector2Array = PackedVector2Array([
                signal_center + Vector2(0, -tile * 0.30),
                signal_center + Vector2(tile * 0.30, 0),
                signal_center + Vector2(0, tile * 0.30),
                signal_center + Vector2(-tile * 0.30, 0)
            ])
            marker.append(marker[0])
            draw_polyline(marker, signal_color, maxf(2.0, tile * 0.055), true)
    # Decorative overlays reuse one fog-safe snapshot on classic and iso maps.
    # Enemy property changes outside sight remain visually unconfirmed.
    if state.has("economy"):
        for marker in site_overlay_snapshots():
            var city_cell: Vector2i = marker["pos"]
            var city_tint: Color = SiteOverlayPainter.owner_tint(int(marker.get("seat",marker["owner"])),state)
            var top_left := origin + Vector2(city_cell) * tile
            var center := top_left + Vector2.ONE * (tile * 0.5)
            var is_town: bool = str(marker["kind"]) == "city"
            var half: float = tile * (0.30 if is_town else 0.35)
            draw_rect(Rect2(center-Vector2.ONE*half,Vector2.ONE*(half*2)),Color(0.03,0.07,0.10,0.82))
            draw_rect(Rect2(center-Vector2.ONE*half,Vector2.ONE*(half*2)),city_tint,false,maxf(2.0,tile*0.065))
            if bool(marker.get("visual_command_city",false)):
                CommandArt.draw_classic(self,center,tile,city_tint)
            if tile >= 20.0:
                var markers := {"city":"C","factory":"F","armor_plant":"B","artillery_depot":"A","drone_center":"D","airbase":"H","shipyard":"P"}
                var symbol: String = str(markers.get(str(marker["kind"]),"?"))
                draw_string(font,center+Vector2(-tile*0.14,tile*0.12),symbol,HORIZONTAL_ALIGNMENT_LEFT,-1,int(max(11.0,tile*0.27)),city_tint)
            var selected: bool = city_cell == selected_factory_pos or city_cell == inspected_cell
            SiteOverlayPainter.draw_classic(self,marker,top_left,tile,selected,state)
            if selected:
                draw_rect(Rect2(top_left,Vector2.ONE*tile),Color("#FFE451"),false,maxf(2.0,tile*0.045))
    # Legal destinations in green, adjacent attack targets in red.
    # Reuse the exact movement/combat rules instead of drawing guessed ranges.
    # A training-only board can narrow its offered actions without changing rules.
    var hints: Dictionary = legal_action_hints()
    var inspection: Dictionary = enemy_inspection_hints()
    # Blue and amber footprints show POSSIBLE enemy movement and fire after
    # a legal future move or from its present cell. No actions are created.
    for cell in inspection.get("moves",{}):
        var cell_pos: Vector2 = origin + Vector2(cell) * tile
        draw_rect(Rect2(cell_pos,Vector2.ONE*tile),Color(0.23,0.62,0.98,0.26))
    for cell in inspection.get("attacks",{}):
        var cell_pos: Vector2 = origin + Vector2(cell) * tile
        draw_rect(Rect2(cell_pos,Vector2.ONE*tile),Color(1.0,0.63,0.17,0.19))
        draw_rect(Rect2(cell_pos,Vector2.ONE*tile),Color(1.0,0.67,0.20,0.78),false,maxf(1.0,tile*0.035))
    for destination in hints["moves"]:
        var movement_cell: Vector2i = destination
        var movement_pos: Vector2 = origin + Vector2(movement_cell) * tile
        draw_rect(Rect2(movement_pos, Vector2.ONE * tile), VisualStyle.movement_fill())
        if tile >= 25.0:
            draw_string(font, movement_pos + Vector2(3.0, max(12.0, tile * 0.25)),
                str(hints["moves"][destination]), HORIZONTAL_ALIGNMENT_LEFT, -1,
                int(max(10.0, tile * 0.20)), Color.WHITE)
    # Combined amber threat reach (legal move endpoint + weapon range).
    # Red targets remain attacks executable NOW from the current position.
    # The player must still move first, then issue a separate attack order.
    var weapon_area: Dictionary = selected_weapon_coverage()
    for covered_cell in weapon_area:
        var covered_pos: Vector2 = origin + Vector2(covered_cell) * tile
        draw_rect(Rect2(covered_pos, Vector2.ONE * tile), VisualStyle.weapon_coverage_fill())
        draw_rect(Rect2(covered_pos, Vector2.ONE * tile), VisualStyle.weapon_coverage_outline(), false, maxf(1.0, tile * 0.027))
    for destination in hints["attacks"]:
        var attack_cell: Vector2i = destination
        var attack_pos: Vector2 = origin + Vector2(attack_cell) * tile
        draw_rect(Rect2(attack_pos, Vector2.ONE * tile), VisualStyle.attack_fill())
        draw_rect(Rect2(attack_pos, Vector2.ONE * tile), Color(1.0, 0.32, 0.24), false, 2.0)
    # Show possible incoming attack coverage separately from legal action
    # previews. Green bars are actual defensive terrain bonuses for the
    # selected unit; an unmarked cell is not guaranteed to be safe.
    ThreatPainter.draw_classic(self,threat_preview(),origin,tile,size)
    ComparisonPainter.draw_classic(self,comparison_cells(),origin,tile,size)
    # Surface units are always painted first, aircraft last. Independent
    # air/surface glyph positions make stacks readable on a small phone.
    var draw_units: Array = state.get("units", []).duplicate()
    draw_units.sort_custom(func(a,b):
        if Domains.layer(a) != Domains.layer(b):
            return Domains.layer(a) == "surface"
        return str(a["id"]) < str(b["id"])
    )
    for unit in draw_units:
        if int(unit.get("hp",0)) <= 0:
            continue
        var cell: Vector2i = unit["pos"]
        if fog and not Visibility.sees(state,viewer,visible,unit):
            continue
        var airborne: bool = Domains.domain(unit) == Domains.AIR
        var seaborne: bool = Domains.domain(unit) == Domains.NAVAL
        var visual_cell := Vector2(cell)
        for effect in motion_effects:
            if effect["id"] == unit["id"] and effect["to"] == cell:
                visual_cell = RouteMotion.sample(effect)["position"]
                break
        var center := origin + (visual_cell + Vector2(0.5,0.5)) * tile
        if airborne:
            center += Vector2(tile * 0.24, -tile * 0.22)
        var is_player := int(unit["faction"]) == 0
        var color: Color = Identity.color_for(state,Identity.seat_of(state,unit,0 if is_player else 1))
        var face: Color = color.darkened(0.45) if unit.get("acted", false) else (color.darkened(0.18) if unit.get("moved", false) else color)
        # Circle vs square still indicates faction. Smaller airborne symbols
        # have an independent light ring and wing cross, not a borrowed asset.
        var radius: float = tile * (0.19 if airborne else 0.34)
        if is_player:
            draw_circle(center, radius, face)
        else:
            var half := tile * (0.18 if airborne else 0.32)
            draw_rect(Rect2(center - Vector2.ONE * half, Vector2.ONE * (half * 2.0)), face)
        if airborne:
            draw_arc(center, tile * 0.23, 0, TAU, 24, Color(0.88,0.96,1.0), maxf(1.0,tile*0.028))
            draw_line(center+Vector2(-tile*0.10,0),center+Vector2(tile*0.10,0),Color.WHITE,maxf(1.0,tile*0.023))
        elif seaborne:
            draw_arc(center, tile * 0.40, 0, TAU, 24, Color(0.52,0.94,0.98), maxf(1.0,tile*0.032))
        if (str(unit["id"]) in ["S", "Z"] and not unit.has("role") or str(unit.get("role", "")) == "scout") and not airborne:
            draw_arc(center, tile * 0.40, 0, TAU, 24, Color(0.60, 0.94, 0.88), 2.0)
        if str(unit["id"]) == selected_id:
            draw_arc(center, tile * (0.28 if airborne else 0.44), 0, TAU, 32, Color.YELLOW, 3.0)
        elif str(unit["id"]) == inspected_enemy_id and bool(inspection.get("valid",false)):
            draw_arc(center,tile*(0.30 if airborne else 0.46),0,TAU,32,Color(1.0,0.75,0.27),maxf(2.0,tile*0.055))
        draw_string(font, center + Vector2(-tile * 0.11, tile * 0.10), str(unit["id"]), HORIZONTAL_ALIGNMENT_LEFT, -1, int(max(10.0, tile * (0.20 if airborne else 0.30))), Color.WHITE)
        # A second visual marker identifies the tactical role independently
        # of faction color and unit ID; no borrowed game sprites.
        if Roles.valid(str(unit.get("role", ""))) and tile >= 36.0:
            var role_pos := center + Vector2(tile * 0.19, -tile * 0.14)
            draw_string(font, role_pos, Roles.symbol(str(unit["role"])), HORIZONTAL_ALIGNMENT_LEFT, -1, int(max(11.0, tile * 0.19)), Color(1.0, 0.94, 0.65))
        # Own-unit warnings only: do not reveal hidden enemy supplies through fog.
        # Red means empty and amber means critically low. M=ammo, F=fuel.
        if int(unit["faction"]) == viewer and unit.has("ammo") and tile >= 36.0:
            var supply_role: String = str(unit.get("role", ""))
            var ammo_max: int = Logistics.ammo_capacity(supply_role)
            var fuel_max: int = Logistics.fuel_capacity(supply_role)
            var warnings: Array = []
            if ammo_max > 0 and int(unit["ammo"]) <= maxi(1, int(ammo_max / 4)):
                warnings.append(["M", int(unit["ammo"]) == 0])
            if fuel_max > 0 and int(unit["fuel"]) <= maxi(2, int(fuel_max / 4)):
                warnings.append(["F", int(unit["fuel"]) == 0])
            for i in range(warnings.size()):
                var empty: bool = bool(warnings[i][1])
                var marker_color := Color(1.0, 0.28, 0.27) if empty else Color(1.0, 0.71, 0.24)
                var tag_pos := origin + Vector2(cell) * tile + Vector2(tile * (0.03 + i * 0.23), tile * 0.03)
                draw_rect(Rect2(tag_pos, Vector2(tile * 0.20, tile * 0.21)), Color(0.06, 0.08, 0.1, 0.92))
                draw_string(font, tag_pos + Vector2(tile * 0.035, tile * 0.16), str(warnings[i][0]),
                    HORIZONTAL_ALIGNMENT_LEFT, -1, int(maxf(9.0, tile * 0.16)), marker_color)
        # Numeric health avoids a misleading percentage: this prototype has no
        # persistent per-unit maximum-HP field yet. Hide on very small tiles.
        if tile >= 39.0:
            var unit_pos := origin + Vector2(cell) * tile
            var badge_pos := Vector2(tile * 0.50, tile * 0.07) if airborne else Vector2(tile * 0.04, tile * 0.76)
            var badge_rect := Rect2(unit_pos + badge_pos, Vector2(tile * 0.47, tile * 0.22))
            draw_rect(badge_rect, Color(0.03, 0.07, 0.09, 0.89))
            var health_tint := Color(1.0, 0.75, 0.46) if int(unit["hp"]) <= 3 else Color.WHITE
            draw_string(font, badge_rect.position + Vector2(tile * 0.04, tile * 0.17),
                Language.say("PV %d" % int(unit["hp"])), HORIZONTAL_ALIGNMENT_LEFT, -1,
                int(max(10.0, tile * 0.16)), health_tint)
    CampOverlay.draw_classic(self,CampOverlay.snapshots(state,viewer,visible),state,origin,tile)
    # Visual attention indicators are drawn after troops, above the tile,
    # with no new touch hitboxes or tactical commands.
    AlertPainter.draw_classic(self,alert_marker_snapshots(),tile,origin,battery_saver)
    # Draw transient impact flashes over the battlefield, never as units.
    _draw_combat_effects(tile, origin)
    # A question mark is deliberately NOT a unit: no HP, target preview,
    # hitbox or legal attack is created from historical sightings.
    if fog:
        var stale_contacts: Dictionary = Visibility.last_known_contacts(state, viewer)
        for enemy_id in stale_contacts:
            var old_cell: Vector2i = stale_contacts[enemy_id]
            var ghost_center: Vector2 = origin + (Vector2(old_cell) + Vector2(0.5, 0.5)) * tile
            draw_arc(ghost_center, tile * 0.26, 0, TAU, 20, Color(0.95, 0.73, 0.38, 0.80), 2.0)
            draw_string(font, ghost_center + Vector2(-tile * 0.09, tile * 0.11),
                "?", HORIZONTAL_ALIGNMENT_LEFT, -1, int(max(12.0, tile * 0.31)), Color(1.0, 0.86, 0.55))
    if pending_order.has("cell"):
        var preview_cell: Vector2i = pending_order["cell"]
        var preview_pos: Vector2 = origin + Vector2(preview_cell) * tile
        var preview_kind:String=str(pending_order.get("kind",""))
        var preview_attack: bool = preview_kind in ["attack","attack_camp"]
        var preview_label:String="CONF. CAMP" if preview_kind=="deploy_camp" else "CONF. ATQ C" if preview_kind=="attack_camp" else "CONF. ATQ" if preview_attack else "CONF. MOV"
        var preview_color := Color("#FF746C") if preview_attack else Color("#FFE451")
        draw_rect(Rect2(preview_pos, Vector2.ONE * tile), preview_color, false, maxf(2.0,tile*0.06))
        if tile >= 32.0:
            draw_string(font,preview_pos+Vector2(tile*0.05,tile*0.21),
                Language.say(preview_label),
                HORIZONTAL_ALIGNMENT_LEFT,-1,clampi(int(tile*0.14),10,18),preview_color)
    # Put expected damage above the enemy tile, after units are drawn so it stays readable.
    for destination in hints["attacks"]:
        if tile >= 33.0:
            var target_pos: Vector2 = origin + Vector2(destination) * tile
            var dmg: int = int(hints["attacks"][destination]["damage"])
            draw_string(font, target_pos + Vector2(tile * 0.52, tile * 0.89),
                "-%d" % dmg, HORIZONTAL_ALIGNMENT_LEFT, -1,
                int(max(11.0, tile * 0.22)), Color(1.0, 0.88, 0.60))
    _draw_campaign_markers()

# Overlay objective markers on the existing classic and isometric battlefield.
# Markers are never fake units or attack targets.
func _draw_campaign_markers() -> void:
    if campaign_markers.is_empty() or not state.has("terrain"):
        return
    var fog: bool = ReviewVisibility.fog_active(state)
    var known: Dictionary = Visibility.explored_cells(state, 0) if fog else {}
    var font: Font = ThemeDB.fallback_font
    for i in range(campaign_markers.size()):
        var cell: Vector2i = campaign_markers[i]
        if not Rules.inside(cell,state["terrain"]) or (fog and not known.has(cell)):
            continue
        var held := false
        for unit in state.get("units",[]):
            if unit is Dictionary and int(unit.get("hp",0)) > 0 and int(unit.get("faction",-1)) == 0 and unit.get("pos") == cell:
                held = true
                break
        var tint := Color("#5BE1A4") if held else Color("#F7C55B")
        if iso_enabled:
            var polygon: PackedVector2Array = IsoProjection.diamond(cell,size,iso_zoom,iso_pan,map_dimensions())
            polygon.append(polygon[0])
            draw_polyline(polygon,tint,3.0,true)
            var center: Vector2 = IsoProjection.center(cell,size,iso_zoom,iso_pan,map_dimensions())
            draw_string(font,center+Vector2(4,-6),str(i+1),HORIZONTAL_ALIGNMENT_LEFT,-1,17,tint)
        else:
            var tile: float = _cell_size()
            var point: Vector2 = _board_origin() + Vector2(cell)*tile
            draw_rect(Rect2(point+Vector2.ONE*2,Vector2.ONE*(tile-4)),tint,false,3.0)
            draw_string(font,point+Vector2(tile*0.60,tile*0.30),str(i+1),HORIZONTAL_ALIGNMENT_LEFT,-1,17,tint)

func _process(delta: float) -> void:
    var dt: float = maxf(0.0, delta)
    var needs_redraw := false
    var current_weather: String = Weather.from_state(state)
    if is_instance_valid(_sfx):
        _sfx.prewarm_enabled=not battery_saver
        _sfx.set_weather(current_weather,(is_visible_in_tree() or _sfx_live_3d()) and not state.is_empty(),Winter.from_state(state))
    if current_weather != weather_visual_current:
        weather_visual_previous = weather_visual_current
        weather_visual_current = current_weather
        weather_blend = 0.0 if not battery_saver else 1.0
        needs_redraw = true
    if weather_blend < 1.0:
        weather_blend = minf(1.0, weather_blend + dt / WEATHER_TRANSITION_SECONDS)
        needs_redraw = true
    if iso_enabled and not covered:
        art_phase = fmod(art_phase + minf(dt,0.12), TAU*10.0)
        _ambient_accum += dt
        var cadence: float = VisualBudget.ambient_interval(map_dimensions(),battery_saver)
        if _ambient_accum >= cadence:
            _ambient_accum = fmod(_ambient_accum,cadence)
            ambient_redraw_count += 1
            needs_redraw = true
    # R2: presentation clock only. A long frame (scene rebuild, GC, thermal
    # stall) must not swallow a route or shot before the player sees it.
    var fx_dt: float = minf(dt, MAX_EFFECT_STEP)
    if not combat_effects.is_empty():
        for effect in combat_effects:
            effect["elapsed"] = float(effect["elapsed"]) + fx_dt
            _sound_due(effect)
        for i in range(combat_effects.size()-1,-1,-1):
            if float(combat_effects[i]["elapsed"]) >= COMBAT_EFFECT_SECONDS:
                combat_effects.remove_at(i)
        needs_redraw = true
    for i in range(mend_effects.size()-1,-1,-1):
        mend_effects[i]["elapsed"] += fx_dt
        _sound_due(mend_effects[i])
        if mend_effects[i]["elapsed"] >= COMBAT_EFFECT_SECONDS:
            mend_effects.remove_at(i)
    if not motion_effects.is_empty():
        for effect in motion_effects:
            effect["elapsed"] = float(effect["elapsed"]) + fx_dt
            _sound_due(effect)
        for i in range(motion_effects.size()-1,-1,-1):
            if float(motion_effects[i]["elapsed"]) >= float(motion_effects[i].get("duration",0.32)):
                motion_effects.remove_at(i)
        needs_redraw = true
    if not _dropped_thinking.is_empty():
        _forget_thinking(false)
    _told_left = maxf(0.0,_told_left-fx_dt)
    for i in range(_cards.size()-1,-1,-1):
        _cards[i]["elapsed"] += fx_dt
        if _cards[i]["elapsed"] >= 0.0:
            var card: Dictionary = _cards.pop_at(i)
            Flash.present(self,card["key"],card["name"],card["summary"],battery_saver,card["brief"])
    _away = 0.0 if _sfx_live_3d() else _away+dt
    if _ai_running and _ai_unseen():
        # One command at a time: who is on duty can be read meanwhile, and what
        # each one does is seen before the next one begins.
        if _thinking.turn_ready() and not telling() and (_ai_quiet or not quick_show or _away == 0.0 or _away > BACK_AT_THE_MAP):
            _resolve_unseen_turn()
            needs_redraw = true
    elif _ai_running and (ai_detailed or remote != null) and not telling():
        _ai_delay -= dt
        if _ai_delay <= 0.0 and (_thinking == null or _thinking.ready()) and (remote == null or remote.has_step() or int(state.get("winner",-1)) != -1):
            if remote != null:
                _ai_actions_left = 1
            if not _advance_ai_action():
                _complete_ai_turn()
                if not _ai_running:
                    _finish_presented_ai_turn()
            else:
                # Hidden orders receive no artificial presentation pause.
                # Keep one bounded action per frame to avoid long CPU stalls.
                _ai_delay = 0.0
                if _ai_last_action_observable:
                    _ai_delay = AI_ATTACK_INTERVAL if _ai_last_action_attack else AI_PRESENTATION_INTERVAL
                _ai_delay = maxf(_ai_delay,_power_pause)
                _power_pause = 0.0
            needs_redraw = true
    if needs_redraw:
        queue_redraw()

func _sfx_live_3d() -> bool:
    if _sfx_3d_owner==null or not SfxPlayer.tree_accepts_audio(self):
        return false
    var owner: Variant=_sfx_3d_owner.get_ref()
    return owner is Control and SfxPlayer.tree_accepts_audio(owner) and owner.is_visible_in_tree()

func _discard_sfx_3d_scope() -> void:
    _sfx_3d_receipts.clear()
    if is_instance_valid(_sfx):
        _sfx.stop_all()

func _detach_sfx_3d_owner() -> void:
    var owner: Variant=_sfx_3d_owner.get_ref() if _sfx_3d_owner!=null else null
    if is_instance_valid(owner):
        if owner.visibility_changed.is_connected(_on_sfx_3d_owner_visibility):
            owner.visibility_changed.disconnect(_on_sfx_3d_owner_visibility)
        if owner.tree_exiting.is_connected(_on_sfx_3d_owner_exit):
            owner.tree_exiting.disconnect(_on_sfx_3d_owner_exit)
    _sfx_3d_owner=null

func _on_sfx_3d_owner_visibility() -> void:
    # A hide/show pair can occur before the deferred receipt flush.
    # Retain the registered view but invalidate the old audio scope now.
    if not _sfx_live_3d():
        _discard_sfx_3d_scope()

func _on_sfx_3d_owner_exit() -> void:
    _detach_sfx_3d_owner()
    _discard_sfx_3d_scope()

func set_sfx_3d_owner(owner: Control) -> void:
    if not SfxPlayer.tree_accepts_audio(self) or not SfxPlayer.tree_accepts_audio(owner):
        return
    if _sfx_3d_owner!=null and _sfx_3d_owner.get_ref()==owner:
        return
    _detach_sfx_3d_owner()
    _discard_sfx_3d_scope()
    _sfx_3d_owner=weakref(owner)
    owner.visibility_changed.connect(_on_sfx_3d_owner_visibility)
    owner.tree_exiting.connect(_on_sfx_3d_owner_exit)
    if is_instance_valid(_sfx) and not state.is_empty() and (is_visible_in_tree() or _sfx_live_3d()):
        _sfx.set_weather(Weather.from_state(state),true,Winter.from_state(state))

func release_sfx_3d_owner(owner: Control) -> void:
    if _sfx_3d_owner==null or _sfx_3d_owner.get_ref()!=owner:
        return
    _detach_sfx_3d_owner()
    _discard_sfx_3d_scope()

func _exit_tree() -> void:
    if _thinking != null:
        _reset_ai_presentation()
    _forget_thinking(true)
    _detach_sfx_3d_owner()

func _route_sfx_receipt(receipt: Dictionary, told: bool = false) -> void:
    if not SfxPlayer.tree_accepts_audio(self):
        return
    if _ai_running and not ai_detailed and not told:
        return
    if not is_instance_valid(_sfx) or SfxMixer.bus_muted(SfxMixer.SFX):
        return
    if _sfx_live_3d():
        # Only same-turn confirmed, already public receipts can be claimed.
        # Stamp the mixer scope so a pause/resume before deferred delivery
        # cannot resurrect events from the old view or local-player turn.
        var epoch: int=_sfx.scope_epoch()
        var generation: int=SfxMixer.mute_generation(SfxMixer.SFX)
        var owner: Variant=_sfx_3d_owner.get_ref()
        if _sfx_3d_receipts.size()>=24:
            _flush_sfx_receipts()
        if not _sfx_live_3d() or _sfx_3d_owner.get_ref()!=owner or _sfx.scope_epoch()!=epoch or SfxMixer.bus_muted(SfxMixer.SFX) or SfxMixer.mute_generation(SfxMixer.SFX)!=generation:
            return
        var public_receipt: Dictionary=receipt.duplicate()
        public_receipt["sfx_epoch"]=epoch
        public_receipt["sfx_generation"]=generation
        _sfx_3d_receipts.append(public_receipt)
        if not _sfx_flush_scheduled:
            _sfx_flush_scheduled=true
            _flush_sfx_receipts.call_deferred()
    elif is_visible_in_tree():
        _play_sfx_receipt(receipt)

func _sfx_receipt_current(receipt: Dictionary) -> bool:
    return is_instance_valid(_sfx) and int(receipt.get("sfx_epoch",-1))==_sfx.scope_epoch() and not SfxMixer.bus_muted(SfxMixer.SFX) and int(receipt.get("sfx_generation",-1))==SfxMixer.mute_generation(SfxMixer.SFX)

func claim_native_sfx(owner: Control, unit_id: String, kind: String, role: String, payload_impact: bool=false) -> Node:
    if not _sfx_live_3d() or _sfx_3d_owner.get_ref()!=owner or not is_instance_valid(_sfx):
        return null
    if role not in ["mlrs","mobile_aa","patrol","fighter","bomber","corvette","landing_ship","missile_boat","submarine","usv","ucav","frigate","transport_heli","loitering"] or kind not in ["move","attack"] or unit_id.is_empty():
        return null
    if (payload_impact and (role!="bomber" or kind!="attack")) or (role=="bomber" and kind=="attack" and not payload_impact) or (role in ["landing_ship","usv","frigate","transport_heli","loitering"] and kind=="attack"):
        return null
    for i in range(_sfx_3d_receipts.size()-1,-1,-1):
        var receipt: Dictionary=_sfx_3d_receipts[i]
        if not _sfx_receipt_current(receipt):
            continue
        if receipt.get("id")==unit_id and receipt.get("kind")==kind and receipt.get("role")==role and not bool(receipt.get("native",false)):
            receipt["native"]=true
            receipt["payload_impact"]=payload_impact
            return _sfx
    return null

# A counter-launch belongs to the defender, not the primary attacker.
# Only an exact same-epoch public exchange with confirmed reverse HP loss
# may suppress the existing generic counter report. M02 and M06
# claim their separate accepted visual counter actions.
func claim_native_counter_sfx(owner: Control, unit_id: String, role: String) -> Node:
    if not _sfx_live_3d() or _sfx_3d_owner.get_ref()!=owner or not is_instance_valid(_sfx):
        return null
    if unit_id.is_empty() or role not in ["missile_boat","submarine","ucav"]:
        return null
    for i in range(_sfx_3d_receipts.size()-1,-1,-1):
        var receipt: Dictionary=_sfx_3d_receipts[i]
        if not _sfx_receipt_current(receipt) or receipt.get("kind")!="attack":
            continue
        var effect: Dictionary=receipt["effect"]
        var origin: Vector2i=effect.get("origin",Vector2i(-1,-1))
        var target: Vector2i=effect.get("target",Vector2i(-1,-1))
        if origin.x<0 or origin.y<0 or target.x<0 or target.y<0 or origin==target or str(receipt.get("id","")).is_empty() or receipt.get("id")==unit_id:
            continue
        if bool(effect.get("structure",false)) or bool(effect.get("destroyed",false)) or bool(effect.get("consumed",false)) or int(effect.get("counter_damage",0))<=0:
            continue
        if str(effect.get("attacker_role","")).is_empty() or receipt.get("role")!=effect.get("attacker_role"):
            continue
        if receipt.get("target_id")==unit_id and effect.get("defender_role")==role and not bool(receipt.get("native_counter_attack",false)):
            receipt["native_counter_attack"]=true
            return _sfx
    return null

# Native surviving hits own only their exact public participant's impact.
# A08's primary payload remains separate; counter reactions are independent.
func claim_native_hit(owner: Control, unit_id: String, role: String) -> Dictionary:
    if not _sfx_live_3d() or _sfx_3d_owner.get_ref()!=owner or not is_instance_valid(_sfx):
        return {}
    if unit_id.is_empty() or role not in ["corvette","landing_ship","patrol","fighter","bomber","missile_boat","submarine","usv","ucav","frigate","transport_heli","loitering"]:
        return {}
    for i in range(_sfx_3d_receipts.size()-1,-1,-1):
        var receipt: Dictionary=_sfx_3d_receipts[i]
        if not _sfx_receipt_current(receipt):
            continue
        if receipt.get("kind")!="attack":
            continue
        var effect: Dictionary=receipt["effect"]
        if bool(effect.get("structure",false)):
            continue
        if receipt.get("target_id")==unit_id and effect.get("defender_role")==role and not bool(effect.get("destroyed",false)) and int(effect.get("damage",0))>0 and not bool(receipt.get("native_target",false)) and not bool(receipt.get("payload_impact",false)) and effect.get("attacker_role")!="bomber":
            receipt["native_target"]=true
            return {"audio":_sfx,"cue":SfxPlayer.public_impact_cue(effect)}
        var origin: Vector2i=effect.get("origin",Vector2i(-1,-1))
        if origin.x>=0 and receipt.get("id")==unit_id and receipt.get("role")==role and effect.get("attacker_role")==role and int(effect.get("counter_damage",0))>0 and not bool(effect.get("counter_destroyed",false)) and not bool(effect.get("consumed",false)) and not bool(receipt.get("native_counter_hit",false)):
            receipt["native_counter_hit"]=true
            return {"audio":_sfx,"cue":SfxPlayer.public_impact_cue({"origin":origin,"attacker_role":effect.get("defender_role",""),"defender_role":role})}
    return {}

# Destruction is separately owned by an accepted, public wreck controller.
# A primary or counter casualty must match its own public participant.
func claim_native_wreck(owner: Control, unit_id: String, role: String) -> Node:
    if not _sfx_live_3d() or _sfx_3d_owner.get_ref()!=owner or not is_instance_valid(_sfx):
        return null
    if unit_id.is_empty() or role not in ["corvette","landing_ship","patrol","fighter","bomber","missile_boat","submarine","usv","ucav","frigate","transport_heli","loitering"]:
        return null
    for i in range(_sfx_3d_receipts.size()-1,-1,-1):
        var receipt: Dictionary=_sfx_3d_receipts[i]
        if not _sfx_receipt_current(receipt):
            continue
        if receipt.get("kind")!="attack":
            continue
        var effect: Dictionary=receipt["effect"]
        if bool(effect.get("structure",false)):
            continue
        if receipt.get("target_id")==unit_id and effect.get("defender_role")==role and bool(effect.get("destroyed",false)) and int(effect.get("damage",0))>0 and not bool(receipt.get("native_wreck",false)):
            receipt["native_wreck"]=true
            return _sfx
        var origin: Vector2i=effect.get("origin",Vector2i(-1,-1))
        if origin.x>=0 and receipt.get("id")==unit_id and receipt.get("role")==role and effect.get("attacker_role")==role and bool(effect.get("counter_destroyed",false)) and int(effect.get("counter_damage",0))>0 and not bool(effect.get("consumed",false)) and not bool(receipt.get("native_counter_wreck",false)):
            receipt["native_counter_wreck"]=true
            return _sfx
    return null

func _play_sfx_receipt(receipt: Dictionary) -> void:
    if receipt.get("kind")=="move":
        if not bool(receipt.get("native",false)):
            _sfx.play_move(str(receipt["role"]),str(receipt["weather"]),str(receipt.get("terrain","")),str(receipt.get("biome","temperate")))
    elif receipt.get("kind")=="attack":
        # Retain public target damage/counterfire; only the accepted native
        # launch replaces the generic weapon report.
        var native: bool=bool(receipt.get("native",false))
        var payload: bool=bool(receipt.get("payload_impact",false))
        var impact_delay: float=0.55 if payload else (0.40 if native and receipt.get("role") in ["missile_boat","submarine"] else (0.38 if native and receipt.get("role")=="mlrs" else (0.28 if native and receipt.get("role") in ["fighter","corvette"] else HitTiming.SHOT_TO_IMPACT)))
        if receipt["effect"].get("told",false):
            impact_delay = HitTiming.impact_at(str(receipt.get("role",""))) # As it is drawn: no driver plays it.
        _sfx.play_receipt(receipt["effect"],native,impact_delay,payload or bool(receipt.get("native_target",false)),bool(receipt.get("native_wreck",false)),bool(receipt.get("native_counter_wreck",false)),bool(receipt.get("native_counter_hit",false)),bool(receipt.get("native_counter_attack",false)))

func _play_public_action_sfx(cue: String) -> void:
    # Only call after an actual successful human action, not preview or rejection.
    if SfxPlayer.tree_accepts_audio(self) and is_instance_valid(_sfx) and (is_visible_in_tree() or _sfx_live_3d()):
        _sfx.play_cue(cue,-17.0)

func _flush_sfx_receipts() -> void:
    _sfx_flush_scheduled=false
    var batch: Array[Dictionary]=_sfx_3d_receipts
    _sfx_3d_receipts=[]
    if not _sfx_live_3d() or not is_instance_valid(_sfx):
        return
    var epoch: int=_sfx.scope_epoch()
    var owner: Variant=_sfx_3d_owner.get_ref()
    for receipt in batch:
        if not _sfx_live_3d() or _sfx_3d_owner.get_ref()!=owner or _sfx.scope_epoch()!=epoch:
            return
        if _sfx_receipt_current(receipt):
            _play_sfx_receipt(receipt)

# What a cue sounds like: now, or when its moment comes.
func _sound_cue(cue: Dictionary, receipt: Dictionary) -> void:
    if _timeline == null:
        _route_sfx_receipt(receipt)
    else:
        cue["receipt"] = receipt.duplicate(true)

func _sound_due(cue: Dictionary) -> void:
    if cue["elapsed"] >= 0.0 and cue.has("receipt"):
        _route_sfx_receipt(cue["receipt"],cue.get("told",false))
        cue.erase("receipt")
    elif cue["elapsed"] >= 0.0 and cue.has("sound"):
        _play_public_action_sfx(cue["sound"])
        cue.erase("sound")

# The player goes on before everything has been told: who was still to set off
# is there already, and the shots that were not fired are not waited for. What
# a leader of the player has just done does wait: nobody is telling it.
func _skip_waiting() -> void:
    _told_left = 0.0
    for motion in motion_effects:
        if motion["elapsed"] < 0.0:
            motion["elapsed"] = motion["duration"]
            motion.erase("receipt")
    for cues: Array[Dictionary] in [combat_effects,mend_effects,_cards]:
        for i in range(cues.size()-1,-1,-1):
            if cues[i]["elapsed"] < 0.0 and cues[i].get("told",false):
                cues.remove_at(i)

# A turn that was resolved at once is still being seen.
func telling() -> bool:
    return _told_left > 0.0

# The battle whose turn is on show: while one is told, as it was when it began.
func acting() -> Dictionary:
    return _told_from if telling() else state

func _forget_told() -> void:
    _timeline = null
    _told_left = 0.0
    _told_from = {}
    _cards.clear()
    _watch.clear()

# What this player has just done is seen to its end before anybody else moves.
func _open_timeline() -> void:
    _timeline = ActionTimeline.new()
    var left := 0.0
    for cue in motion_effects:
        left = maxf(left,float(cue.get("duration",0.32))-float(cue["elapsed"]))
    for cue in combat_effects:
        left = maxf(left,ActionTimeline.AFTER_SHOT-float(cue["elapsed"]))
    _timeline.hold(left)

# The turn has been resolved: from now on it is seen. What does not fit in
# "limit" goes faster, but the card of a leader takes what it takes to read.
func _close_timeline(before: Dictionary, limit: float = INF) -> void:
    var told: Array[Dictionary] = []
    for cues: Array[Dictionary] in [motion_effects,combat_effects,mend_effects,_cards]:
        for cue in cues:
            if cue.get("told",false) and cue["elapsed"] <= 0.0:
                told.append(cue)
    var total: float = _timeline.rest()
    _timeline = null
    _watch.clear()
    if told.is_empty():
        return
    var card: float = INF if _cards.is_empty() else -_cards.back()["elapsed"]
    var reading: float = 0.0 if _cards.is_empty() else Flash.BRIEF
    var pace: float = clampf(limit/maxf(total-reading,0.01),TOLD_FASTEST,1.0)
    _told_left = 0.0
    for cue in told:
        var read: float = clampf(-cue["elapsed"]-card,0.0,reading)
        cue["elapsed"] = (cue["elapsed"]+read)*pace-read
        var lasts: float = Flash.BRIEF if cue.has("summary") else (ActionTimeline.AFTER_ANSWER if int(cue.get("counter_damage",0)) > 0 else ActionTimeline.AFTER_SHOT)
        if cue.has("duration"):
            cue["duration"] *= pace
            lasts = cue["duration"]
        _told_left = maxf(_told_left,lasts-cue["elapsed"])
    _told_from = before
    told_turns += 1
    _mark_leavers(told)

# Who is seen in this turn and not when it ends: they are in a transport or in
# the fog, or have lost who watched them. Whoever draws the battle, which is
# already the next one, keeps them until they have done what they do.
func _mark_leavers(told: Array[Dictionary]) -> void:
    var viewer: int = presentation_viewer()
    var fog: bool = ReviewVisibility.fog_active(state)
    var sight: Dictionary = Visibility.visible_cells(state,viewer) if fog else {}
    var stays := {}
    for unit in state["units"]:
        if int(unit["hp"]) > 0 and (not fog or Visibility.sees(state,viewer,sight,unit)):
            stays[unit["id"]] = true
    for cue in told:
        if cue.has("path"):
            cue["boards"] = not stays.has(cue["id"])
        elif cue.has("target"):
            var gone := {}
            if cue["origin"].x >= 0 and not stays.has(cue["actor_id"]):
                gone[cue["actor_id"]] = cue["origin"]
            if not cue.get("structure",false) and not stays.has(cue["target_id"]):
                gone[cue["target_id"]] = cue["target"]
            cue["fades"] = gone

# Another battle takes this board: nothing of the last one is seen on it.
func clear_show() -> void:
    motion_effects.clear()
    combat_effects.clear()
    mend_effects.clear()
    _forget_told()
    unit_headings.clear()
    if is_instance_valid(_sfx):
        _sfx.stop_all()

func _record_move_effect(before: Dictionary, after: Dictionary, unit_id: String, committed_path: Array = []) -> void:
    if unit_id.is_empty():
        return
    var old: Dictionary = {}
    var current: Dictionary = {}
    for u in before.get("units",[]):
        if str(u.get("id","")) == unit_id:
            old = u
            break
    for u in after.get("units",[]):
        if str(u.get("id","")) == unit_id:
            current = u
            break
    if old.is_empty() or current.is_empty() or old["pos"] == current["pos"]:
        return
    if _ai_running and not ai_detailed and _timeline == null:
        return
    var viewer: int = presentation_viewer(before)
    var motion: Dictionary
    if _timeline != null and int(old["faction"]) != viewer and Visibility.enabled(before):
        motion = RouteMotion.glimpse(before,old,current["pos"],viewer,_watched(before,viewer),committed_path)
    else:
        motion = RouteMotion.record(before,after,old,current["pos"],viewer,_ai_running,committed_path)
    if motion.is_empty():
        return
    var destination: Vector2i=current["pos"]
    var terrain: Array=after.get("terrain",[])
    var surface: String=str(terrain[destination.y][destination.x]) if not terrain.is_empty() and Rules.inside(destination,terrain) else ""
    if _timeline != null:
        _tell_walk(motion)
    else:
        _retire_movement(unit_id)
        motion_effects.append(motion)
        while motion_effects.size() > 16:
            motion_effects.pop_front()
    _sound_cue(motion,{"kind":"move","id":unit_id,"role":str(old.get("role","line")),"weather":Weather.from_state(after),"terrain":surface,"biome":Winter.from_state(after)})
    var path: Array = motion["path"]
    if path[-1] != path[-2]:
        unit_headings[unit_id] = path[-1] - path[-2]
    queue_redraw()

# Gives somebody its moment in the turn that is being told.
func _tell_walk(motion: Dictionary) -> void:
    motion["told"] = true
    motion["duration"] = ActionTimeline.walk(motion["path"].size()-1,false)
    _timeline.move(motion)
    motion_effects.append(motion)

# Whoever has just been built is not there until its moment comes.
func _tell_arrivals(before: Dictionary) -> void:
    var viewer: int = presentation_viewer(before)
    var known := {}
    for unit in before["units"]:
        known[unit["id"]] = true
    for unit in state["units"]:
        if not known.has(unit["id"]) and _in_sight(state,viewer,unit):
            var place: Array[Vector2i] = [unit["pos"],unit["pos"]]
            var arrival: Dictionary = RouteMotion.cue(unit,place,viewer,true)
            arrival["enters"] = true
            _tell_walk(arrival)

# Soldiers who get into a transport, or out of it: neither of them does
# anything else until it is done.
func _tell_passenger(before: Dictionary, result: Dictionary) -> void:
    var viewer: int = presentation_viewer(before)
    var lands: bool = result["action"] == "unload"
    var field: Dictionary = state if lands else before
    var who := {}
    var carrier := {}
    for unit in field["units"]:
        if unit["id"] == result["passenger_id" if lands else "unit_id"]:
            who = unit
        elif unit["id"] == result["unit_id" if lands else "carrier_id"]:
            carrier = unit
    if who.is_empty() or not _in_sight(field,viewer,who):
        return
    var way: Array[Vector2i] = [who["pos"]]
    var enters: bool = lands
    for i in range(motion_effects.size()-1,-1,-1):
        if not lands and motion_effects[i]["id"] == who["id"] and motion_effects[i].get("told",false):
            # It walked up to it in this same turn: one walk for all.
            way.assign(motion_effects[i]["path"])
            enters = motion_effects[i].get("enters",false)
            motion_effects.remove_at(i)
    if not carrier.is_empty() and _in_sight(field,viewer,carrier):
        way.insert(0 if lands else way.size(),carrier["pos"])
    if way.size() == 1:
        way.append(way[0])
    var walk: Dictionary = RouteMotion.cue(who,way,viewer,true)
    walk["enters"] = enters
    _timeline.hold(_timeline.rest())
    _tell_walk(walk)
    _timeline.hold(_timeline.rest())

# What this player watches in a battle that is being told. The end of an order
# is the beginning of the next one: each is looked at once.
func _watched(field: Dictionary, viewer: int) -> Dictionary:
    if _timeline == null:
        return Visibility.visible_cells(field,viewer)
    for one in _watch:
        if is_same(one[0],field) and one[1] == viewer:
            return one[2]
    if _watch.size() > 1:
        _watch.pop_front()
    _watch.append([field,viewer,Visibility.visible_cells(field,viewer)])
    return _watch.back()[2]

func _in_sight(field: Dictionary, viewer: int, unit: Dictionary) -> bool:
    return not Visibility.enabled(field) or Visibility.sees(field,viewer,_watched(field,viewer),unit)

func _retire_movement(unit_id: String) -> void:
    for i in range(motion_effects.size()-1,-1,-1):
        if str(motion_effects[i]["id"]) == unit_id:
            motion_effects.remove_at(i)

func _record_attack_effect(before: Dictionary, result: Dictionary, attacker_id: String, defender_id: String) -> void:
    if _timeline == null:
        _retire_movement(attacker_id)
        _retire_movement(defender_id)
    if attacker_id.is_empty() or defender_id.is_empty():
        return
    var shot_from := Vector2i(-1,-1)
    var target := Vector2i(-1,-1)
    var target_was_alive := false
    var defender_before_hp := 0
    var attacker_before_hp := 0
    var attacker_role := ""
    var defender_role := ""
    var attacker := {}
    var defender := {}
    for unit in before.get("units", []):
        if not unit is Dictionary:
            continue
        if str(unit.get("id","")) == attacker_id:
            attacker = unit
            shot_from = unit["pos"]
            attacker_role = str(unit.get("role","line"))
            attacker_before_hp = int(unit.get("hp",0))
        elif str(unit.get("id","")) == defender_id:
            defender = unit
            target = unit["pos"]
            defender_role = str(unit.get("role","line"))
            defender_before_hp = int(unit.get("hp",0))
            target_was_alive = defender_before_hp > 0
    if target.x < 0 or not target_was_alive:
        return
    # Enemy fire must never expose positions or origins hidden from the human.
    var watcher: int = presentation_viewer(before)
    if not _in_sight(before,watcher,defender):
        return
    if attacker.is_empty() or not _in_sight(before,watcher,attacker):
        shot_from = Vector2i(-1,-1)
        attacker_role = ""
    # Destroyed units may be removed entirely from the next state's array.
    var defender_after_hp := 0
    var attacker_after_hp := 0
    for unit in result.get("state", {}).get("units", []):
        if not unit is Dictionary:
            continue
        if str(unit.get("id","")) == defender_id:
            defender_after_hp = maxi(0,int(unit.get("hp",0)))
        elif str(unit.get("id","")) == attacker_id:
            attacker_after_hp = maxi(0,int(unit.get("hp",0)))
    var target_destroyed := defender_after_hp == 0
    # Use observed HP loss, never theoretical overkill damage.
    var confirmed_damage: int = maxi(0,defender_before_hp-defender_after_hp)
    if shot_from.x >= 0:
        unit_headings[attacker_id] = target - shot_from
    # Use both the committed result and the actual public HP delta, just
    # as with the primary target. No sound for a claimed loss without HP loss.
    var counter_damage: int=mini(maxi(0,int(result.get("counter_damage",0))),maxi(0,attacker_before_hp-attacker_after_hp)) if shot_from.x>=0 else 0
    # A consumable disappearing is not a counterattack casualty. Only a
    # formerly living public attacker, with committed counter damage, qualifies.
    var counter_destroyed: bool=counter_damage>0 and attacker_before_hp>0 and attacker_after_hp==0 and str(result.get("consumed_unit_id",""))!=attacker_id
    var effect: Dictionary={
        "viewer":presentation_viewer(before),"actor_id":attacker_id if shot_from.x>=0 else "","target_id":defender_id,
        "origin":shot_from, "target":target,
        "elapsed":0.0, "destroyed":target_destroyed,
        "attacker_role":attacker_role, "defender_role":defender_role,
        "damage":confirmed_damage,
        "counter_damage":counter_damage, "counter_destroyed":counter_destroyed,
        "consumed":shot_from.x >= 0 and not str(result.get("consumed_unit_id", "")).is_empty()
    }
    _effect_serial += 1
    effect["serial"] = _effect_serial
    if _timeline != null:
        effect["told"] = true
        _timeline.shot(effect)
    combat_effects.append(effect)
    _sound_cue(effect,{"kind":"attack","id":attacker_id if effect["origin"].x>=0 else "","role":str(effect["attacker_role"]),"target_id":defender_id,"effect":effect})
    while _timeline == null and combat_effects.size() > 8:
        combat_effects.pop_front()
    queue_redraw()

# Structural feedback is based on the actual committed camp HP delta.
# Reuse the bounded combat queue; never animate a hidden target or expose
# an unseen firing origin. No visual field is written into battle state.
func _record_camp_attack_effect(before:Dictionary,result:Dictionary,attacker_id:String)->void:
    if _timeline == null:
        _retire_movement(attacker_id)
    if not result.get("valid",false) or not result.get("camp_pos") is Vector2i:
        return
    var target:Vector2i=result["camp_pos"]
    var fog:bool=Visibility.enabled(before)
    var sight:Dictionary=_watched(before,presentation_viewer(before)) if fog else {}
    if fog and not sight.has(target):
        return
    var old_hp:int=0
    var remaining:int=0
    for camp in before.get("camps",[]):
        if camp["pos"]==target:
            old_hp=camp["hp"]
            break
    for camp in result["state"].get("camps",[]):
        if camp["pos"]==target:
            remaining=camp["hp"]
            break
    var damage:int=old_hp-remaining
    if damage<=0:
        return
    var origin:=Vector2i(-1,-1)
    var role:String=""
    for unit in before["units"]:
        if unit["id"]==attacker_id:
            if not fog or sight.has(unit["pos"]):
                origin=unit["pos"]
                role=str(unit.get("role","line"))
                unit_headings[attacker_id]=target-origin
            break
    var effect: Dictionary={"origin":origin,"target":target,"elapsed":0.0,
        "destroyed":remaining==0,"attacker_role":role,"defender_role":"",
        "damage":damage,"counter_damage":0,"structure":true,
        "consumed":origin.x>=0 and not str(result.get("consumed_unit_id","")).is_empty()}
    _effect_serial += 1
    effect["serial"] = _effect_serial
    if _timeline != null:
        effect.merge({"told":true,"viewer":presentation_viewer(before),"actor_id":attacker_id if origin.x>=0 else ""})
        _timeline.shot(effect)
    combat_effects.append(effect)
    _sound_cue(effect,{"kind":"attack","id":attacker_id if effect["origin"].x>=0 else "","role":str(effect["attacker_role"]),"effect":effect})
    while _timeline == null and combat_effects.size()>8:
        combat_effects.pop_front()
    queue_redraw()

func _draw_combat_effects(tile: float, board_origin: Vector2) -> void:
    for effect in combat_effects:
        if effect["elapsed"] < 0.0:
            continue
        var progress: float = clampf(float(effect["elapsed"]) / COMBAT_EFFECT_SECONDS, 0.0, 1.0)
        var alpha: float = 1.0 - progress
        var target: Vector2i = effect["target"]
        var offset:=Vector2(0.80,0.80) if bool(effect.get("structure",false)) else Vector2(0.5,0.5)
        var center: Vector2 = board_origin + (Vector2(target) + offset) * tile
        var radius: float = tile * (0.14 + 0.40 * progress)
        draw_arc(center, radius, 0.0, TAU, 26,
            Color(1.0, 0.72, 0.22, alpha), maxf(2.0, tile * 0.055))
        draw_circle(center, tile * (0.08 + (0.12 if bool(effect["destroyed"]) else 0.04)) * alpha,
            Color(1.0, 0.37, 0.14, alpha * 0.8))
        var from_cell: Vector2i = effect["origin"]
        if from_cell.x >= 0:
            var launch: Vector2 = board_origin + (Vector2(from_cell) + Vector2(0.5, 0.5)) * tile
            draw_line(launch, center, Color(1.0, 0.84, 0.41, alpha * 0.6), maxf(1.0, tile * 0.035))
            if int(effect.get("counter_damage",0)) > 0:
                # Reverse tracer and blue-red pulse signal the defensive shot.
                # The origin is never drawn if fog hides the attacking tile.
                draw_line(center,launch,Color(0.99,0.30,0.23,alpha*0.8),maxf(2.0,tile*0.055))
                draw_arc(launch,tile*(0.11+0.23*progress),0.0,TAU,24,
                    Color(1.0,0.28,0.22,alpha),maxf(2.0,tile*0.04))
            if bool(effect["consumed"]):
                draw_arc(launch, tile * (0.06 + 0.30 * progress), 0.0, TAU, 22,
                    Color(1.0, 0.28, 0.18, alpha), maxf(2.0, tile * 0.04))
        var origin_center: Vector2 = board_origin + (Vector2(from_cell)+Vector2(0.5,0.5))*tile if from_cell.x >= 0 else Vector2.ZERO
        BattleVFX.draw_damage_readout(self,effect,center,origin_center,tile,battery_saver)

func cancel_selection() -> void:
    _clear_destination_comparison()
    if selected_id.is_empty() and inspected_enemy_id.is_empty() and pending_order.is_empty() and selected_factory_pos == Vector2i(-1,-1) and inspected_cell == Vector2i(-1,-1):
        return
    selected_id = ""
    inspected_enemy_id = ""
    selected_factory_pos = Vector2i(-1,-1)
    inspected_cell = Vector2i(-1,-1)
    pending_order.clear()
    message = "Selección cancelada."
    queue_redraw()

# A small X on the new battlefield HUD discards only the preview.
# Unlike cancel_selection, the selected unit remains highlighted and no
# movement, ammunition or turn state is touched.
func cancel_prepared_order() -> void:
    if pending_order.is_empty():
        return
    pending_order.clear()
    message = "Orden descartada. Elige otro destino."
    queue_redraw()

func confirm_pending_order() -> bool:
    if pending_order.is_empty():
        return false
    var order: Dictionary = pending_order.duplicate(true)
    var committed := _commit_order(order)
    queue_redraw()
    return committed

# Options are derived only for an active, still-legal pending attack.
# A stale target never silently becomes a different enemy.
func attack_target_choices()->Dictionary:
    if campaign_locked or _ai_running or compare_mode or not require_order_confirmation or not _may_command():
        return {}
    if pending_order.get("kind")!="attack" or pending_order.get("unit_id")!=selected_id or not pending_order.get("cell") is Vector2i:
        return {}
    var options:Dictionary=TacticalHints.attack_options(state,selected_id,pending_order["cell"])
    if options.size()<2 or not options.has(pending_order.get("target_id")):
        return {}
    return options

# Explicit choice changes a preview, never spends an action. The other
# ID is passed through the same fresh public quote as an ordinary tap.
func cycle_pending_attack_target()->bool:
    var options:Dictionary=attack_target_choices()
    if options.is_empty():
        return false
    var ids:Array=options.keys()
    var uid:String=ids[(ids.find(pending_order["target_id"])+1)%ids.size()]
    var cell:Vector2i=pending_order["cell"]
    for unit in state["units"]:
        if unit.get("id")==uid:
            _request_order(cell,unit)
            queue_redraw()
            return pending_order.get("target_id")==uid and pending_order.get("kind")=="attack"
    return false

func _request_order(cell: Vector2i, target: Dictionary) -> void:
    var enemy_id := str(target.get("id", ""))
    var kind := "attack" if not target.is_empty() else "move"
    var forecast:Dictionary=TacticalHints.attack_options(state,selected_id,cell).get(enemy_id,{}) if kind=="attack" else {}
    var legal:bool=not forecast.is_empty() if kind=="attack" else TacticalHints.for_unit(state,selected_id)["moves"].has(cell)
    if not legal:
        pending_order.clear()
        message = "Apertura completada. Pulsa Terminar turno." if Opening.remaining(state) == 0 else "Acción no permitida."
        return
    var order: Dictionary = {"unit_id": selected_id, "cell": cell, "kind": kind, "target_id": enemy_id}
    if require_order_confirmation and pending_order != order:
        pending_order = order
        if kind == "attack":
            var damage := int(forecast["damage"])
            var response_max: int = int(forecast.get("counter_damage",0))
            var effects: Dictionary = forecast
            var ground_note := " | terreno: ATQ %+d, cobertura rival +%d%s" % [
                int(effects.get("terrain_attack_bonus",0)),int(effects.get("terrain_defense_cover",0)),
                ", flanqueo" if bool(effects.get("flanked",false)) else ""
            ]
            message = "Atacar %s (-%d). Posible respuesta hasta -%d PV%s. Toca otra vez o Confirmar orden." % [enemy_id,damage,response_max,ground_note]
        else:
            var unseen: bool = Visibility.enabled(state) and not Visibility.visible_cells(state, int(state["faction"])).has(cell)
            message = "Mover a (%d,%d)%s. Toca otra vez o Confirmar orden." % [cell.x + 1, cell.y + 1,
                " · destino sin visión: el avance puede detenerse" if unseen else ""]
        return
    _commit_order(order)

# A separate contextual command preserves ordinary tile taps and never
# silently converts a move or unit attack into a structural attack.
static func _is_camp_order(order:Dictionary) -> bool:
    return str(order.get("kind","")) in ["deploy_camp","attack_camp"]

func contextual_camp_intent() -> Dictionary:
    if campaign_locked or _ai_running or compare_mode or not require_order_confirmation or _is_camp_order(pending_order) or not _may_command():
        return {}
    if not Rules.inside(inspected_cell,state.get("terrain",[])):
        return {}
    return TacticalHints.camp_intent(state,selected_id,inspected_cell)

func prepare_contextual_camp() -> bool:
    if contextual_camp_intent().is_empty():
        return false
    return prepare_camp_order(inspected_cell)

# A camp order can only be prepared through an explicit command. Unlike
# normal touch movement/attack, a repeated preview never executes it.
func prepare_camp_order(cell:Vector2i) -> bool:
    if campaign_locked or _ai_running or not require_order_confirmation or not _may_command():
        return false
    var intent: Dictionary=TacticalHints.camp_intent(state,selected_id,cell)
    if intent.is_empty():
        return false
    pending_order={"kind":intent["kind"],"unit_id":selected_id,"cell":cell,"target_id":intent["target_id"]}
    var details: Dictionary=intent["details"]
    if intent["kind"]=="deploy_camp":
        message="Construir campamento %s: -%d créditos. Confirma la orden." % [intent["target_id"],int(details["cost"])]
    else:
        message="Atacar el campamento: -%d PV estructurales. Confirma la orden." % int(details["damage"])
    queue_redraw()
    return true

func _commit_order(order: Dictionary) -> bool:
    # Comparison is read-only. A direct confirm must obey this boundary
    # even if a stale callback reaches the board instead of the HUD.
    if campaign_locked or _ai_running or compare_mode:
        return false
    # State can change between preview and confirmation; never trust a stale hint.
    var unit_id := str(order.get("unit_id", ""))
    var cell = order.get("cell", null)
    var kind := str(order.get("kind", ""))
    var enemy_id := str(order.get("target_id", ""))
    pending_order.clear()
    _clear_destination_comparison()
    if unit_id.is_empty() or unit_id != selected_id or not (cell is Vector2i):
        message = "Orden cancelada."
        return false
    if int(state.get("winner", -1)) != -1 or not _may_command():
        message = "Orden cancelada."
        return false
    var result: Dictionary = {}
    if kind == "attack":
        if not TacticalHints.attack_options(state,unit_id,cell).has(enemy_id):
            message = "Objetivo ya no disponible."
            return false
        result = _carry({"kind":"attack","unit":unit_id,"target":enemy_id})
    elif kind == "move":
        if not TacticalHints.for_unit(state,unit_id)["moves"].has(cell):
            message = "Destino ya no disponible."
            return false
        result = _carry({"kind":"move","unit":unit_id,"cell":cell})
    elif kind in ["deploy_camp","attack_camp"]:
        var intent: Dictionary=TacticalHints.camp_intent(state,unit_id,cell)
        if intent.is_empty() or intent.get("kind")!=kind or intent.get("target_id")!=enemy_id:
            message="Campamento u orden ya no disponible."
            return false
        result=_carry({"kind":kind,"unit":unit_id,"camp":enemy_id} if kind=="deploy_camp" else {"kind":kind,"unit":unit_id,"cell":cell})
    else:
        message = "Orden no válida."
        return false
    if result.get("pending",false):
        return true
    if not result.get("valid", false):
        message = "Acción no permitida."
        return false
    return _finish_order(kind,unit_id,cell,enemy_id,result)

func _victory_line(side: int) -> String:
    return "Victoria de %s." % Identity.name_for(state,side)

# --- Troop transports. One contextual action for the unit in hand: step into
# the carrier beside it, or let somebody out on one of the marked tiles.
const Transport = Session.Transport
var landing_id := "" # Passenger who steps out with the next tap.

func _transport_ready() -> bool:
    return not campaign_locked and not _ai_running and not compare_mode and pending_order.is_empty() and not selected_id.is_empty() and int(state.get("winner",-1)) == -1 and _may_command() and Opening.can_order(state)

func landing_cells() -> Dictionary:
    if not _transport_ready():
        return {}
    var carrier: Dictionary = Transport.find(state["units"],selected_id)
    if carrier.is_empty() or Transport.aboard(carrier).is_empty():
        return {}
    var side: int = state["faction"]
    var known: Array = state["units"]
    if Visibility.enabled(state):
        var sight: Dictionary = Visibility.visible_cells(state,side)
        known = known.filter(func(unit): return Visibility.sees(state,side,sight,unit))
    return Transport.landing_cells(state["terrain"],known,carrier,side)

# Who is about to step out, or nobody.
func landing_passenger() -> Dictionary:
    if landing_id.is_empty() or landing_cells().is_empty():
        return {}
    return Transport.find(Transport.aboard(Transport.find(state["units"],selected_id)),landing_id)

func cargo_action() -> Dictionary:
    if not _transport_ready():
        return {}
    var carriers: Array[String] = Transport.carriers_for(state,selected_id)
    if not carriers.is_empty():
        return {"kind":"embark","target":carriers[0],"text":"SUBIR AL TRANSPORTE",
            "tooltip":"Sube a %s. Bajará en la casilla que elijas." % Roles.label(Transport.find(state["units"],carriers[0])["role"])}
    if landing_cells().is_empty():
        return {}
    var next: Dictionary = landing_passenger()
    if next.is_empty():
        return {"kind":"land","text":"DESEMBARCAR","tooltip":"Elige una casilla azul junto al transporte."}
    return {"kind":"land","text":"BAJA: "+Roles.label(next["role"]).to_upper(),
        "tooltip":"Toca una casilla azul. Pulsa otra vez para elegir a otra unidad o cancelar."}

func use_cargo_action() -> bool:
    var action: Dictionary = cargo_action()
    if action.is_empty():
        return false
    if action["kind"] == "embark":
        return _carry_troops({"kind":"embark","unit":selected_id,"target":action["target"]})
    var cargo: Array = Transport.aboard(Transport.find(state["units"],selected_id))
    var index := -1
    for i in range(cargo.size()):
        if cargo[i]["id"] == landing_id:
            index = i
    landing_id = cargo[index+1]["id"] if index+1 < cargo.size() else ""
    message = "Toca una casilla azul para bajar a %s." % Roles.label(cargo[index+1]["role"]) if not landing_id.is_empty() else "Desembarco cancelado."
    queue_redraw()
    return true

# True when the tap belonged to the landing, on a marked tile or off it.
func land_at(cell: Vector2i) -> bool:
    if landing_passenger().is_empty():
        landing_id = ""
        return false
    if not landing_cells().has(cell):
        landing_id = ""
        message = "Desembarco cancelado."
        queue_redraw()
        return true
    if not _carry_troops({"kind":"unload","unit":selected_id,"target":landing_id,"cell":cell}):
        message = "No se puede bajar ahí: hay algo que no se ve."
    return true

func _carry_troops(order: Dictionary) -> bool:
    var result: Dictionary = _carry(order)
    if result.get("pending",false):
        return true
    return bool(result.get("valid",false)) and _finish_transport(order,result)

func _finish_transport(order: Dictionary, result: Dictionary) -> bool:
    state = result["state"]
    landing_id = ""
    _before_move = {}
    pending_order.clear()
    selected_factory_pos = Vector2i(-1,-1)
    selected_id = order["target"] if order["kind"] == "embark" else order["unit"]
    var carrier: Dictionary = Transport.find(state["units"],selected_id)
    if order["kind"] == "embark":
        message = "%s lleva %d de %d." % [Roles.label(carrier["role"]),Transport.aboard(carrier).size(),Transport.capacity(carrier["role"])]
    else:
        message = "Desembarco completado. Actuará el próximo turno."
        if not landing_cells().is_empty():
            landing_id = Transport.aboard(carrier)[0]["id"]
    _play_public_action_sfx("supply")
    tactical_action_committed.emit({"kind":order["kind"],"unit_id":order["unit"],"result":result})
    _write_autosave()
    queue_redraw()
    return true

# The last move of the person on duty can be taken back while nothing else
# has happened and it showed nothing new: never a way to peek under the fog.
var _before_move: Dictionary = {}

func can_undo_move() -> bool:
    return not _before_move.is_empty() and is_same(state,_before_move["after"]) and remote == null and not campaign_locked and not _ai_running and not compare_mode and pending_order.is_empty() and int(state.get("winner",-1)) == -1 and _may_command()

func undo_move() -> bool:
    if not can_undo_move():
        return false
    var unit_id: String = _before_move["unit"]
    state = _before_move["before"]
    _before_move = {}
    _retire_movement(unit_id)
    unit_headings.erase(unit_id)
    selected_id = unit_id
    selected_factory_pos = Vector2i(-1,-1)
    message = "Movimiento deshecho."
    tactical_action_committed.emit({"kind":"undo","unit_id":unit_id,"result":{}})
    _write_autosave()
    queue_redraw()
    return true

static func _move_showed_nothing(before: Dictionary, after: Dictionary) -> bool:
    if not Visibility.enabled(before):
        return true
    var side: int = before["faction"]
    var known: Dictionary = Visibility.visible_cells(before,side)
    for cell in Visibility.visible_cells(after,side):
        if not known.has(cell):
            return false
    return true

func can_surrender() -> bool:
    return remote == null and not campaign_locked and not _ai_running and int(state.get("winner",-1)) == -1 and _may_command()

func surrender() -> bool:
    if not can_surrender():
        return false
    var result: Dictionary = Session.surrender(state)
    if not result["valid"]:
        return false
    cancel_selection()
    state = result["state"]
    message = "Te has rendido."
    _write_autosave()
    queue_redraw()
    return true

func _finish_order(kind: String, unit_id: String, cell: Vector2i, enemy_id: String, result: Dictionary) -> bool:
    var prior_state: Dictionary = state
    state = result["state"]
    _before_move = {}
    if kind == "move" and remote == null and not result.get("interrupted",false) and _move_showed_nothing(prior_state,state):
        _before_move = {"before":prior_state,"after":state,"unit":unit_id}
    if kind == "attack":
        _record_attack_effect(prior_state, result, unit_id, enemy_id)
    elif kind=="attack_camp":
        _record_camp_attack_effect(prior_state,result,unit_id)
    elif kind == "move":
        _record_move_effect(prior_state, state, unit_id,result.get("move_route",[]))
    elif kind=="deploy_camp":
        _play_public_action_sfx("repair")
    selected_factory_pos = Vector2i(-1,-1)
    tactical_action_committed.emit({"kind":kind,"unit_id":unit_id,"result":result})
    _write_autosave()
    var winner := int(state.get("winner", -1))
    if winner != -1:
        message = _victory_line(winner)
        selected_id = ""
    elif kind == "move":
        # Keep the mover selected if an enemy is now within its attack range.
        # Fog observations were refreshed by Session.move, so the list is fair.
        var follow_up: Dictionary = TacticalHints.for_unit(state, unit_id)
        var camp_follow: bool=state.has("camp_rules") and (
            not TacticalHints.camp_intent(state,unit_id,cell).is_empty() or
            not TacticalHints.camp_targets(state,unit_id).is_empty())
        if bool(result.get("interrupted", false)):
            selected_id = unit_id if not follow_up["attacks"].is_empty() else ""
            message = "Avance detenido: límite de movimiento, terreno o contacto."
        elif not follow_up["attacks"].is_empty() or camp_follow:
            selected_id = unit_id
            message = "Movimiento completado. Selecciona una orden de campamento o un objetivo rojo." if camp_follow else "Movimiento completado. Ahora selecciona un objetivo rojo para atacar."
        else:
            selected_id = ""
            message = "Movimiento completado. Sin objetivos visibles en alcance."
    elif kind=="deploy_camp":
        selected_id=""
        message="Campamento %s desplegado." % str(result["camp_kind"])
    elif kind=="attack_camp":
        selected_id=""
        message="Campamento %s: -%d PV%s." % [str(result["camp_kind"]),int(result["damage"])," · destruido" if result["destroyed"] else ""]
    else:
        selected_id = ""
        var outgoing: int = int(result.get("damage",0))
        var incoming: int = int(result.get("counter_damage",0))
        var exchange_text := "Ataque: Enemigo -%d PV. Respuesta: -%d PV propios." % [outgoing,incoming]
        message = "Impacto confirmado. Munición de un solo uso consumida. " + exchange_text if not str(result.get("consumed_unit_id", "")).is_empty() else exchange_text
    if kind=="attack" and Session.Progression.enabled(state.get("economy",{})):
        for unit in state.units:
            if unit.id==unit_id and unit.hp>0 and unit.has("merit"):
                message+=" "+Session.Evolution.label(unit)
                break
    if Opening.remaining(state) == 0 and int(state.get("winner",-1)) == -1:
        message += " Apertura completada: pulsa Terminar turno."
    return true

# A manual supply action spends credits and the selected unit's action.
func can_resupply_selected() -> bool:
    return not campaign_locked and not _ai_running and Opening.can_order(state) and pending_order.is_empty() and not selected_id.is_empty() and _may_command() and Logistics.can_resupply(state, selected_id)

func resupply_selected() -> bool:
    if not can_resupply_selected():
        message = "Reabastecimiento no disponible: requiere base amiga o camión logístico, créditos y suministros gastados."
        return false
    var action: Dictionary = _carry({"kind":"resupply","unit":selected_id})
    if action.get("pending",false):
        return true
    if not action.get("valid", false):
        message = "Reabastecimiento rechazado."
        return false
    return _finish_resupply(action)

func _finish_resupply(action: Dictionary) -> bool:
    state = action["state"]
    _play_public_action_sfx("supply")
    var source_label := "camión logístico" if str(action.get("source_kind", "")) == "truck" else "instalación aliada"
    var fuel_message: String = ", +%d combustible" % int(action["fuel"]) if int(action["fuel"]) > 0 else ""
    message = "Recarga desde %s: +%d munición%s (%s)." % [
        source_label, int(action["ammo"]), fuel_message,
        "sin costo adicional" if int(action["cost"]) == 0 else "-%d créditos" % int(action["cost"])
    ]
    if int(action["cargo_ammo"]) + int(action["cargo_fuel"]) > 0:
        message += " Camión repuesto: +%d munición, +%d combustible." % [
            int(action["cargo_ammo"]), int(action["cargo_fuel"])
        ]
    selected_id = ""
    selected_factory_pos = Vector2i(-1,-1)
    pending_order.clear()
    _write_autosave()
    queue_redraw()
    return true

# Purchases come from a selected, currently owned and unoccupied workshop.
# The definitive decision is validated again by BattleSession.purchase.
func can_develop()->bool:
    return not campaign_locked and not _ai_running and not compare_mode and pending_order.is_empty() and state.get("winner",-1)==-1 and _may_command() and Opening.can_order(state) and Session.Progression.enabled(state.get("economy",{}))

func develop(order:Dictionary)->bool:
    if not can_develop():
        return false
    var result:Dictionary
    match order.get("action",""):
        "power": result=_carry({"kind":"power"})
        "upgrade": result=_carry({"kind":"upgrade","cell":order.cell})
        "refit": result=_carry({"kind":"refit","unit":order.id,"kit":order.kit})
        _: return false
    if result.get("pending",false):
        return true
    if not result.valid:
        return false
    return _finish_development(result)

func _finish_development(result:Dictionary)->bool:
    var before:Dictionary = state
    state=result.state
    cancel_selection()
    message=result.get("summary","Instalación mejorada a nivel "+str(result.get("tier","")))
    if result.action=="power":
        _present_power(before,message,false)
    tactical_action_committed.emit({"kind":result.action,"result":result})
    _write_autosave()
    queue_redraw()
    return true

func _present_power(before:Dictionary,summary:String,enemy:bool)->void:
    var power:Dictionary = Session.Powers.describe(before)
    # Only public commander identity and effect are announced under fog.
    if enemy and Visibility.enabled(before):
        summary="Tu aliado ha activado su poder." if int(before["faction"]) == 0 else "El rival ha activado su poder."
    if _timeline != null:
        # Its card is read when all those before it have been seen; then what
        # it does, and the rest go on.
        var at: float = _timeline.rest()
        var seen: bool = _record_changes(before,power.key,at+Flash.BRIEF)
        _cards.append({"elapsed":-at,"told":true,"key":power.key,"name":power.name,"summary":summary,"brief":seen})
        _timeline.hold(at+Flash.BRIEF+(1.2 if seen else 0.0))
        return
    var wait: float = 0.0 if _ai_running and not ai_detailed else Flash.BRIEF
    var told: bool = _record_changes(before,power.key,wait)
    if told and _ai_running:
        _power_pause = wait+1.2
    Flash.present(self,power.key,power.name,summary,battery_saver,told)

# What each unit gained or lost without a shot, as far as this player sees it:
# by the power of a leader, told on the map once its card has been read, or at
# the end of a turn. False if there is nothing to see.
func _record_changes(before: Dictionary, leader: String, wait: float) -> bool:
    var viewer: int = presentation_viewer(before)
    var sight: Dictionary = _watched(before,viewer) if Visibility.enabled(before) else {}
    var left := {}
    for unit in state["units"]:
        left[unit["id"]] = int(unit["hp"])
    var struck := 0
    var mended := false
    for unit in before["units"]:
        var change: int = left.get(unit["id"],unit["hp"])-unit["hp"]
        if change == 0 or unit["hp"] <= 0 or (Visibility.enabled(before) and not Visibility.sees(before,viewer,sight,unit)):
            continue
        _effect_serial += 1
        if change > 0:
            var mend: Dictionary = ActionShow.mend(_effect_serial,viewer,unit,change,wait)
            if not mended:
                mend["sound"] = "supply"
            mended = true
            mend["told"] = _timeline != null
            mend_effects.append(mend)
            continue
        var effect := {"viewer":viewer,"actor_id":"","target_id":unit["id"],"origin":Vector2i(-1,-1),"target":unit["pos"],
            "destroyed":unit["hp"]+change <= 0,"attacker_role":"","defender_role":unit.get("role","line"),"damage":-change,
            "counter_damage":0,"counter_destroyed":false,"consumed":false,"serial":_effect_serial}
        ActionShow.power(effect,leader,struck,wait)
        effect["told"] = _timeline != null
        if leader.is_empty():
            effect["note"] = ActionShow.STRANDED
        if struck < 5:
            effect["receipt"] = {"kind":"attack","id":"","role":"","effect":effect.duplicate()}
        combat_effects.append(effect)
        struck += 1
    return struck > 0 or mended

func can_purchase_selected(role: String) -> bool:
    if campaign_locked or _ai_running or selected_factory_pos == Vector2i(-1,-1) or not pending_order.is_empty() or not Opening.can_order(state):
        return false
    if not _may_command():
        return false
    return Economy.can_purchase(state, selected_factory_pos, role)

func buy_selected(role: String) -> bool:
    if not can_purchase_selected(role):
        message = "No se puede producir: revisa créditos, propietario y espacio."
        return false
    var action: Dictionary = _carry({"kind":"purchase","cell":selected_factory_pos,"role":role})
    if action.get("pending",false):
        return true
    if not action.get("valid", false):
        message = "No se pudo producir la unidad."
        return false
    return _finish_purchase(role,action)

func _finish_purchase(role: String, action: Dictionary) -> bool:
    state = action["state"]
    _play_public_action_sfx("ui_confirm")
    selected_factory_pos = Vector2i(-1,-1)
    selected_id = ""
    pending_order.clear()
    message = "Unidad %s producida (-%d créditos). Actuará el próximo turno." % [Roles.label(role), int(action["cost"])]
    _write_autosave()
    queue_redraw()
    return true

func selected_unit_summary() -> String:
    if not inspected_enemy_id.is_empty():
        var intel: Dictionary = enemy_inspection_hints()
        if bool(intel.get("valid",false)):
            return str(intel["summary"])
    return TacticalHints.unit_summary(state, selected_id, presentation_viewer())

func enemy_inspection_hints() -> Dictionary:
    return TacticalHints.inspect_enemy(state, inspected_enemy_id, presentation_viewer())

func _inspect_enemy(enemy: Dictionary) -> void:
    var enemy_id: String = str(enemy.get("id",""))
    if not bool(TacticalHints.inspect_enemy(state,enemy_id,presentation_viewer()).get("valid",false)):
        return
    inspected_enemy_id = enemy_id
    selected_id = ""
    selected_factory_pos = Vector2i(-1,-1)
    pending_order.clear()
    message = "Inspeccionando unidad enemiga %s (sin ordenar ataque)." % enemy_id

func legal_action_hints() -> Dictionary:
    return TacticalHints.for_unit(state, selected_id)

func selected_weapon_coverage() -> Dictionary:
    # Just a UI preview. It does not reveal enemies or affect the saved game.
    return TacticalHints.friendly_weapon_coverage(state, selected_id)

# Display-only anchored camera transformation. Classic and isometric
# projections both scale about the board centre and add a pixel pan.
# Pinch zoom preserves the terrain point beneath the moving midpoint.
func zoom_camera_anchored(scale: float, old_anchor: Vector2, new_anchor: Vector2) -> void:
    if scale <= 0.0 or size.x <= 0.0 or size.y <= 0.0:
        return
    var previous: float = iso_zoom if iso_enabled else view_zoom
    var minimum: float = IsoProjection.MIN_ZOOM if iso_enabled else 1.0
    var maximum: float = IsoProjection.MAX_ZOOM if iso_enabled else 4.0
    var next_zoom: float = clampf(previous * scale,minimum,maximum)
    var previous_pan: Vector2 = iso_pan if iso_enabled else view_pan
    var ratio: float = next_zoom / maxf(previous,0.0001)
    var next_pan: Vector2 = new_anchor - size * 0.5 - (old_anchor - size * 0.5 - previous_pan) * ratio
    if iso_enabled:
        iso_zoom = next_zoom
        iso_pan = next_pan
    else:
        view_zoom = next_zoom
        view_pan = next_pan
    queue_redraw()

# Run only after accepting a new/restored battle. Invalidate transient
# input and cached tactical readouts; preserve user display preferences.
# A finger released after loading must never become a tap on the new map.
func _reset_battle_interaction() -> void:
    _sfx_3d_receipts.clear()
    _reset_touch_gesture()
    _site_overlay_key = -1
    _site_overlay_snapshot = []
    _alert_marker_cache_key = -1
    _alert_marker_snapshot = []
    _threat_preview_key = -1
    _threat_preview_snapshot = {}
    _compare_signature = -1
    _ambient_accum = 0.0

func _reset_touch_gesture() -> void:
    _touch_points.clear()
    touch_origin = Vector2.ZERO
    touch_active = false
    touch_finger_index = -1
    touch_cancelled = false
    _pinch_distance = 0.0
    _pinch_midpoint = Vector2.ZERO

func _pinch_pair() -> Array:
    var indices: Array = _touch_points.keys()
    indices.sort()
    return [_touch_points[indices[0]],_touch_points[indices[1]]]

func _start_pinch() -> void:
    var pair: Array = _pinch_pair()
    var first: Vector2 = pair[0]
    var second: Vector2 = pair[1]
    _pinch_distance = maxf(1.0,first.distance_to(second))
    _pinch_midpoint = (first+second)*0.5
    touch_cancelled = true

func _update_pinch() -> void:
    var pair: Array = _pinch_pair()
    var first: Vector2 = pair[0]
    var second: Vector2 = pair[1]
    var distance: float = maxf(1.0,first.distance_to(second))
    var midpoint: Vector2 = (first+second)*0.5
    if _pinch_distance > 0.0:
        zoom_camera_anchored(distance/_pinch_distance,_pinch_midpoint,midpoint)
    _pinch_distance = distance
    _pinch_midpoint = midpoint

func _gui_input(event: InputEvent) -> void:
    if event is InputEventScreenTouch:
        # Android can cancel an in-flight touch (rather than release it).
        # Retire its tracking normally, but never issue a tactical tap.
        if event.pressed and not event.canceled:
            _touch_points[event.index] = event.position
            if _touch_points.size() == 1:
                touch_origin = event.position
                touch_cancelled = false
                touch_finger_index = event.index
                touch_active = true
            elif _touch_points.size() == 2:
                _start_pinch()
            else:
                touch_cancelled = true
        elif _touch_points.has(event.index):
            var only_finger: bool = _touch_points.size() == 1
            var should_tap: bool = not event.canceled and only_finger and touch_active and event.index == touch_finger_index and not touch_cancelled and touch_origin.distance_to(event.position) <= TAP_DRAG_LIMIT
            _touch_points.erase(event.index)
            if _touch_points.is_empty():
                _reset_touch_gesture()
                if should_tap:
                    _tap(event.position)
            elif _touch_points.size() == 1:
                # Remaining finger can continue panning after a pinch,
                # but its release can never issue a game order.
                var index: int = int(_touch_points.keys()[0])
                touch_finger_index = index
                touch_origin = _touch_points[index]
                touch_active = true
                touch_cancelled = true
                _pinch_distance = 0.0
            else:
                _start_pinch()
        accept_event()
    elif event is InputEventScreenDrag:
        if _touch_points.has(event.index):
            _touch_points[event.index] = event.position
            if _touch_points.size() >= 2:
                _update_pinch()
            elif touch_active and event.index == touch_finger_index:
                if touch_origin.distance_to(event.position) > TAP_DRAG_LIMIT:
                    touch_cancelled = true
                if touch_cancelled:
                    if iso_enabled:
                        iso_pan += event.relative
                    else:
                        view_pan += event.relative
                    queue_redraw()
        accept_event()
    elif event is InputEventMouseButton:
        # Android synthesizes mouse clicks from touches, including pinches.
        # Do not let a synthetic press execute an order.
        if event.device == InputEvent.DEVICE_ID_EMULATION:
            accept_event()
        elif event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
            _tap(event.position)
            accept_event()
        elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
            var factor: float = 1.15 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0/1.15
            zoom_camera_anchored(factor,event.position,event.position)
            accept_event()

func _tap(point: Vector2) -> void:
    tap_tactical_cell(screen_cell(point))

# Shared authorized input path for the campaign native 3D camera.
func tap_tactical_cell(cell: Vector2i) -> void:
    if campaign_locked or _ai_running:
        return
    if not _may_command():
        return
    if int(state.get("winner",-1)) != -1:
        return
    var terrain: Array = state.get("terrain",[])
    # Rules.inside intentionally accepts a default 10x8 empty terrain.
    # A late native input must not index units from an unloaded battle.
    if not state.has("units") or not Rules.valid_terrain(terrain) or not Rules.inside(cell,terrain):
        return
    if _is_camp_order(pending_order):
        message="Confirma o cancela primero la orden de campamento."
        return
    # Compare mode is an explicit safety tool: taps only add/remove LEGAL
    # movement candidates, never fire weapons or commit an order.
    if compare_mode:
        comparison_cells() # Invalidate stale UI state after turn/selection changes.
        if compare_mode:
            toggle_compared_cell(cell)
            queue_redraw()
            return
    if land_at(cell):
        return
    inspected_cell = cell # Any revealed tile may show contextual info.
    # A repeated tap revalidates only the staged action. A changed layer
    # must never turn a move into an attack or silently switch targets.
    if require_order_confirmation and pending_order.get("kind") in ["move","attack"] and pending_order.get("unit_id")==selected_id and pending_order.get("cell")==cell:
        confirm_pending_order()
        return
    var target: Dictionary = {}
    var viewer: int = presentation_viewer()
    var visible: Dictionary = Visibility.visible_cells(state, viewer) if Visibility.enabled(state) else {}
    var units_here: Array = []
    for unit in state["units"]:
        if int(unit.get("hp",0)) > 0 and unit["pos"] == cell:
            if Visibility.enabled(state) and not Visibility.sees(state,viewer,visible,unit):
                continue
            units_here.append(unit)
    # Same precedence as Battle3DOrders.legal_intent: a legal attack wins,
    # then a legal move on the free layer, then selection or inspection.
    # Never infer traversability from a visible sprite or its ownership.
    if not selected_id.is_empty() and not units_here.is_empty():
        var hints: Dictionary = TacticalHints.for_unit(state,selected_id)
        var preferred_id := str(hints["attacks"].get(cell,{}).get("id",""))
        for occupant in units_here:
            if str(occupant["id"]) == preferred_id and int(occupant["faction"]) != int(state["faction"]):
                target = occupant
                break
        if not target.is_empty() or hints["moves"].has(cell):
            inspected_enemy_id = ""
            _request_order(cell,target)
            queue_redraw()
            return
    if not units_here.is_empty():
        var friendlies: Array = []
        for occupant in units_here:
            if int(occupant.get("faction",-1)) == int(state["faction"]):
                friendlies.append(occupant)
        if not friendlies.is_empty():
            # Surface first, aircraft second. Tapping again cycles distinct
            # actionable units; a single-unit tile retains tap-to-deselect.
            friendlies.sort_custom(func(a,b):
                if Domains.layer(a) != Domains.layer(b):
                    return Domains.layer(a) == "surface"
                return str(a["id"]) < str(b["id"])
            )
            var actionable: Array = []
            for friendly in friendlies:
                if not bool(friendly.get("acted",false)):
                    actionable.append(friendly)
            if actionable.is_empty():
                target = friendlies[0]
            elif actionable.size() == 1:
                target = actionable[0]
            else:
                var current_index := -1
                for i in range(actionable.size()):
                    if str(actionable[i]["id"]) == selected_id:
                        current_index = i
                        break
                target = actionable[(current_index + 1) % actionable.size()]
        else:
            target = units_here[0]
    if not target.is_empty() and int(target["faction"]) == int(state["faction"]):
        selected_factory_pos = Vector2i(-1,-1)
        inspected_enemy_id = ""
        pending_order.clear()
        var tapped_id := str(target["id"])
        if tapped_id == selected_id:
            selected_id = ""
            message = "Selección cancelada."
        elif bool(target.get("acted", false)):
            selected_id = ""
            message = "Esta unidad ya terminó sus acciones."
        else:
            selected_id = tapped_id
            message = "Unidad seleccionada: %s." % Roles.called(target)
    elif not target.is_empty() and int(target.get("faction",-1)) != int(state["faction"]):
        if not contextual_camp_intent().is_empty():
            # A visible structure can be targetable even if its occupant is not.
            inspected_enemy_id=""
            pending_order.clear()
            message="Campamento hostil: usa la orden estructural explícita."
        else:
            _inspect_enemy(target)
    elif not selected_id.is_empty():
        inspected_enemy_id = ""
        _request_order(cell, target)
    elif target.is_empty() and state.has("economy"):
        var found := false
        var own_side: int = int(state["faction"])
        var fogged: bool = Visibility.enabled(state)
        var discovered: Dictionary = Visibility.explored_cells(state,own_side) if fogged else {}
        for site in state["economy"]["sites"]:
            if site["pos"] != cell:
                continue
            # Unknown installations never expose their existence or owner
            # through tapping a dark cell.
            if fogged and not discovered.has(cell) and int(site["owner"]) != own_side:
                continue
            var owner_known: bool = not fogged or visible.has(cell) or int(site["owner"]) == own_side
            var owner_text := "desconocido"
            if owner_known:
                owner_text = Identity.team_name(state,int(site["owner"]),own_side) if int(site["owner"]) in [0,1] else "neutral"
            if site["kind"] != "city" and int(site["owner"]) == own_side:
                selected_factory_pos = cell if selected_factory_pos != cell else Vector2i(-1,-1)
                message = "Instalación aliada: produce unidades y repone munición y combustible de su dominio." if selected_factory_pos == cell else "Instalación cancelada."
            else:
                selected_factory_pos = Vector2i(-1,-1)
                if site["kind"] == "city":
                    message = "Ciudad (%s): genera ingresos al iniciar turno. Captura de 20 puntos. Infantería sana aporta 10 por turno." % owner_text
                else:
                    message = "%s (%s): produce unidades para su propietario." % [preload("res://scripts/ui/SiteNames.gd").of(site["kind"]),owner_text]
            found = true
            break
        if not found:
            selected_factory_pos = Vector2i(-1,-1)
    queue_redraw()

func finish_turn() -> void:
    if campaign_locked or _ai_running:
        return
    # Human cannot manually skip the computer faction.
    if not _may_command():
        return
    # This is the shared UI authority, not just a button handler. Never
    # consume a turn or discard another caller's unconfirmed preview.
    if not pending_order.is_empty():
        message="Confirma o cancela la orden antes de terminar turno."
        return
    var result: Dictionary = _carry({"kind":"end_turn"})
    if result.get("valid", false):
        _finish_own_turn(result)

func _finish_own_turn(result: Dictionary) -> void:
    var previous: Dictionary = state.duplicate(true)
    state = result["state"]
    # Hotseat changes the viewer. Transient effects from the old human
    # must not disclose hidden paths, shots or headings to the next one.
    if not ai_enabled and int(previous["faction"]) != int(state["faction"]):
        _sfx_3d_receipts.clear()
        motion_effects.clear()
        combat_effects.clear()
        mend_effects.clear()
        if is_instance_valid(_sfx):
            _sfx.stop_all()
        unit_headings.clear()
        inspected_cell = Vector2i(-1,-1)
    if ai_enabled:
        _record_changes(previous,"",0.0)
    tactical_phase_completed.emit(int(previous["faction"]))
    selected_id = ""
    inspected_enemy_id = ""
    selected_factory_pos = Vector2i(-1,-1)
    pending_order.clear()
    last_enemy_turn_report = ""
    last_economy_report = ""
    var own_capture: bool=false
    if previous.has("economy") and state.has("economy"):
        var captured_cities := 0
        var captured_factories := 0
        var after: Dictionary = state
        if Commands.everyone_alone(state["economy"]):
            # The sides may have been dealt again for the next person.
            after = Commands.look(state,Commands.active(previous["economy"]))
        for i in range(previous["economy"]["sites"].size()):
            var before_site: Dictionary = previous["economy"]["sites"][i]
            var after_site: Dictionary = after["economy"]["sites"][i]
            if int(before_site["owner"]) != int(previous["faction"]) and int(after_site["owner"]) == int(previous["faction"]):
                if after_site["kind"] == "city":
                    captured_cities += 1
                else:
                    captured_factories += 1
        if captured_cities + captured_factories > 0:
            own_capture=true
            var gains: PackedStringArray = []
            if captured_cities > 0:
                gains.append("%d %s" % [captured_cities,"ciudad" if captured_cities == 1 else "ciudades"])
            if captured_factories > 0:
                gains.append("%d %s" % [captured_factories,"instalación" if captured_factories == 1 else "instalaciones"])
            last_economy_report = "%s ha capturado %s." % [Identity.name_for(previous,int(previous["faction"]))," y ".join(gains)]
    message = "Turno de %s." % Identity.name_for(state,int(state["faction"]))
    if state.has("control"):
        message = "Relés: " + _relay_turn_report(previous, state, presentation_viewer(previous))
        if previous.has("control"):
            var old_nodes: Array=previous["control"]["nodes"]
            var new_nodes: Array=state["control"]["nodes"]
            for i in range(mini(old_nodes.size(),new_nodes.size())):
                if int(old_nodes[i]["owner"])!=int(previous["faction"]) and int(new_nodes[i]["owner"])==int(previous["faction"]):
                    own_capture=true
                    break
    # Do not carry previous local-player audio into the next view.
    if own_capture and presentation_viewer(previous)==presentation_viewer(state):
        _play_public_action_sfx("capture")
    if int(state.get("winner", -1)) != -1:
        message = _victory_line(int(state["winner"]))
    if _computer_on_duty():
        _ai_report_credits = previous.has("economy")
        _ai_start_credits = int(previous["economy"]["credits"][0]) if _ai_report_credits else 0
        if (ai_detailed or ai_background or remote != null) and _begin_ai_turn():
            # Persist the start of the computer phase, never a partial replay.
            # Recovery executes the same deterministic decisions synchronously.
            _write_autosave()
            queue_redraw()
            return
        _play_ai_turn()
        _append_ai_economy_report()
    _write_autosave()
    queue_redraw()

# The one on duty is the computer, or a person holding this device. With
# several commands an ally played by the computer also locks the controls.
func _computer_on_duty() -> bool:
    return ai_enabled and Commands.computer_turn(state)

func _may_command() -> bool:
    if remote != null and (remote.awaiting() or not remote.connected):
        return false
    return Commands.at_the_controls(state,ai_enabled)

# Every order given on this phone goes through here.
func _carry(order: Dictionary) -> Dictionary:
    var result: Dictionary = Orders.apply(state,order) if remote == null else remote.carry(state,order)
    if result.get("refused",false):
        state = result["state"] # The board of the other phone rules.
    if result.get("valid",false):
        _skip_waiting()
    return result

# Seats this board in a match against another phone.
func play_remote(match_node: Node, opening: Dictionary) -> void:
    remote = match_node
    ai_enabled = true
    autosave_enabled = false
    remote.resolved.connect(_on_remote_resolved)
    remote.refreshed.connect(_on_remote_refreshed)
    if not opening.is_empty():
        _adopt_battle(opening,false,false)
        message = "Partida por Wi-Fi."
    if ai_enabled and Commands.computer_turn(state):
        _begin_ai_turn()

func stop_remote() -> void:
    if remote == null:
        return
    remote.resolved.disconnect(_on_remote_resolved)
    remote.refreshed.disconnect(_on_remote_refreshed)
    remote = null
    _reset_ai_presentation()

# The phone that keeps the battle has answered an order of this one.
func _on_remote_resolved(order: Dictionary, result: Dictionary) -> void:
    if not result["valid"]:
        state = result["state"]
        cancel_selection()
        message = "Orden no aceptada: el tablero se ha actualizado."
        queue_redraw()
        return
    var unit: String = order.get("unit","")
    match order.get("kind",""):
        "move","attack_camp": _finish_order(order["kind"],unit,order["cell"],"",result)
        "attack": _finish_order("attack",unit,Vector2i(-1,-1),order["target"],result)
        "deploy_camp": _finish_order("deploy_camp",unit,Vector2i(-1,-1),order["camp"],result)
        "resupply": _finish_resupply(result)
        "embark","unload": _finish_transport(order,result)
        "power","upgrade","refit": _finish_development(result)
        "purchase": _finish_purchase(order["role"],result)
        "end_turn": _finish_own_turn(result)
        _: state = result["state"]
    queue_redraw()

func _on_remote_refreshed(fresh: Dictionary) -> void:
    _adopt_battle(fresh,false,false)
    message = "Tablero actualizado."
    if _computer_on_duty():
        _begin_ai_turn()

func set_ai_detailed(enabled: bool) -> void:
    ai_detailed = enabled or remote != null
    enabled = ai_detailed
    # Switching to fast while a phase is playing finishes that same phase.
    if not enabled and _ai_running and _thinking == null:
        _run_ai_turns()
        _finish_presented_ai_turn()

func _reset_ai_presentation() -> void:
    _drop_thought()
    _forget_told()
    _ai_quiet = false
    _ai_running = false
    _ai_actions_left = 0
    _ai_counts.clear()
    _ai_delay = 0.0
    _ai_last_action_observable = false
    _ai_report_credits = false
    _ai_start_credits = 0

# "again": another computer command follows in the same wait of the player.
func _begin_ai_turn(again: bool = false) -> bool:
    if _ai_running or campaign_locked or not _computer_on_duty() or int(state.get("winner", -1)) != -1:
        return false
    _ai_actions_left = Thinking.limit(state)
    if not again:
        _ai_quiet = false
        _away = 0.0
    if ai_background and remote == null and _thinking == null:
        _thinking = Thinking.new()
        if not _thinking.begin(state):
            _thinking = null
    if not again:
        _ai_counts = {"move":0,"attack":0,"produce":0,"resupply":0,"deploy_camp":0,"attack_camp":0}
    _ai_delay = 0.0
    _power_pause = 0.0
    _ai_last_action_observable = false
    _ai_running = true
    return true

# Pacing is independent of renderer choice and never inspects hidden enemy
# positions for presentation. An arriving/departing contact is observable;
# _record_move_effect still requires both endpoints before drawing a path.
static func _ai_action_observable(before: Dictionary, result: Dictionary) -> bool:
    if not Visibility.enabled(before):
        return true
    var after: Dictionary = result.get("state",{})
    var kind: String = str(result.get("action",""))
    if kind == "attack":
        var defender: String = str(result.get("defender_id",""))
        return not defender.is_empty() and Visibility.is_unit_visible(before,0,defender)
    if kind in ["deploy_camp","attack_camp"]:
        var camp_cell:Variant=result.get("camp_pos")
        if not camp_cell is Vector2i:
            return false
        return Visibility.visible_cells(before,0).has(camp_cell) or Visibility.visible_cells(after,0).has(camp_cell)
    if kind in ["move","resupply","embark","unload"]:
        for key in ["unit_id","passenger_id"]:
            var uid: String = str(result.get(key,""))
            if not uid.is_empty() and (Visibility.is_unit_visible(before,0,uid) or Visibility.is_unit_visible(after,0,uid)):
                return true
        return false
    if kind == "produce":
        # Only a new contact actually visible to the player can merit a pause.
        var old_ids: Dictionary = {}
        for unit in before.get("units",[]):
            old_ids[str(unit.get("id",""))] = true
        for unit in after.get("units",[]):
            var uid: String = str(unit.get("id",""))
            if not old_ids.has(uid) and Visibility.is_unit_visible(after,0,uid):
                return true
    return false

# One authoritative action per call; both presentation modes use this path.
func _advance_ai_action() -> bool:
    if not _ai_running or _ai_actions_left <= 0 or campaign_locked or int(state.get("winner", -1)) != -1 or not Commands.computer_turn(state):
        return false
    _ai_actions_left -= 1
    var prior_state: Dictionary = state
    var result: Dictionary = _thinking.order() if _thinking != null else (BasicAI.step(state) if remote == null else remote.step(state))
    if not result.get("valid", false):
        return false
    state = result["state"]
    _ai_last_action_observable = not _ai_unseen() and _ai_action_observable(prior_state,result)
    var kind: String = str(result.get("action",""))
    _ai_last_action_attack = kind in ["attack","attack_camp"]
    if kind=="power":
        _present_power(prior_state,result.get("summary",""),true)
    var committed_event:Dictionary={"kind":kind,"unit_id":str(result.get("unit_id",result.get("attacker_id",""))),"result":result}
    # Internal, synchronous presentation context only. Hidden and fast AI
    # orders must not allocate a receipt or extend the presentation pause.
    if ai_detailed and _ai_last_action_observable and kind in ["deploy_camp","attack_camp"]:
        committed_event["camp_visual_before"]=prior_state
    tactical_action_committed.emit(committed_event)
    if kind == "attack":
        _record_attack_effect(prior_state, result, str(result.get("attacker_id", "")), str(result.get("defender_id", "")))
    elif kind=="attack_camp":
        _record_camp_attack_effect(prior_state,result,str(result.get("attacker_id","")))
    elif kind == "move":
        _record_move_effect(prior_state, state, str(result.get("unit_id", "")),result.get("move_route",[]))
    elif _timeline != null and kind == "produce":
        _tell_arrivals(prior_state)
    elif _timeline != null and kind in ["embark","unload"]:
        _tell_passenger(prior_state,result)
    if _timeline != null and kind not in ["attack","attack_camp","power"]:
        var viewer: int = presentation_viewer(prior_state)
        if int(prior_state["faction"]) != viewer and Visibility.enabled(state):
            # Nothing of this changes what a rival of theirs is watching.
            _watch = [[state,viewer,_watched(prior_state,viewer)]]
    if _ai_counts.has(kind):
        _ai_counts[kind] += 1
    return true

func _complete_ai_turn() -> void:
    if not _ai_running:
        return
    _ai_running = false
    var movements: int = int(_ai_counts["move"])
    var attacks: int = int(_ai_counts["attack"])
    var produced: int = int(_ai_counts["produce"])
    var resupplied: int = int(_ai_counts["resupply"])
    last_enemy_turn_report = "Turno enemigo: movimientos %d, ataques %d." % [movements, attacks]
    if state.has("economy"):
        last_enemy_turn_report += " Refuerzos producidos: %d." % produced
    if resupplied > 0:
        last_enemy_turn_report += " Reabastecimientos: %d." % resupplied
    var camps_built:int=int(_ai_counts.get("deploy_camp",0))
    var camps_attacked:int=int(_ai_counts.get("attack_camp",0))
    if camps_built+camps_attacked>0:
        last_enemy_turn_report+=" Campamentos: %d construidos, %d atacados." % [camps_built,camps_attacked]
    if movements + attacks + produced + resupplied + camps_built + camps_attacked == 0:
        last_enemy_turn_report = "Turno enemigo: sin acciones disponibles."
    if Visibility.enabled(state):
        # Never disclose enemy production, hidden orders or even absence of orders.
        last_enemy_turn_report = "Turno enemigo finalizado. Inteligencia limitada por niebla."
    if campaign_locked or int(state.get("winner", -1)) != -1:
        _drop_thought()
        message = "Ejercicio finalizado." if campaign_locked else _victory_line(int(state["winner"]))
        return
    var before_score: Dictionary = state.duplicate(true)
    var next: Dictionary = _thinking.close() if _thinking != null else (Session.end_turn(state) if remote == null else remote.close_turn(state))
    if _thinking != null and not next.get("valid",false):
        # It should not happen: the turn passes anyway, never a stuck battle.
        _drop_thought()
        next = Session.end_turn(state)
    if next.get("valid", false):
        state = next["state"]
        var at: float = _timeline.rest() if _timeline != null else 0.0
        if _record_changes(before_score,"",at) and _timeline != null:
            _timeline.hold(at+ActionTimeline.AFTER_SHOT)
        tactical_phase_completed.emit(int(before_score["faction"]))
        if _begin_ai_turn(true):
            return
        _drop_thought()
        if state.has("control"):
            last_enemy_turn_report += " " + _relay_turn_report(before_score, state, 1)
        message = _victory_line(int(state["winner"])) if int(state.get("winner", -1)) != -1 else "Tu turno."

func _append_ai_economy_report() -> void:
    if _ai_report_credits and state.has("economy") and int(state.get("faction",-1)) == 0 and int(state.get("winner",-1)) == -1:
        var received: int = int(state["economy"]["credits"][0]) - _ai_start_credits
        if Commands.present(state["economy"]):
            # The person on duty may not be the one who ended the last turn.
            received = Economy.income_for(state["economy"],0)
        if received > 0:
            last_economy_report += " +%d créditos al iniciar tu turno." % received
    _ai_report_credits = false

func _finish_presented_ai_turn() -> void:
    _append_ai_economy_report()
    _write_autosave()
    queue_redraw()

# Thinking apart, and only the result will be shown.
func _ai_unseen() -> bool:
    return _thinking != null and (_ai_quiet or not ai_detailed)

# The thread has given everything it had, or nobody waits for it.
func _drop_thought() -> void:
    if _thinking != null:
        _thinking.drop()
        _dropped_thinking.append(_thinking)
        _thinking = null

func _forget_thinking(now: bool) -> void:
    for job in _dropped_thinking.duplicate():
        if now or job.finished():
            job.wait()
            _dropped_thinking.erase(job)

func _play_ai_turn() -> void:
    if not _begin_ai_turn():
        return
    if _thinking != null:
        _ai_quiet = true # _process shows the result when it is ready.
    else:
        _run_ai_turns()

func _run_ai_turns() -> void:
    if remote != null:
        return # A person takes the time they need.
    var before: Dictionary = state
    if quick_show:
        _open_timeline()
    while _ai_running:
        while _advance_ai_action():
            pass
        _complete_ai_turn()
    if _timeline != null:
        _close_timeline(before)

# What the thread has thought for one command, all at once: this player is told
# what they can see of it, unless the battle is only being opened or loaded.
func _resolve_unseen_turn() -> void:
    var before: Dictionary = state
    var economy: Variant = state.get("economy")
    var others: int = Commands.count(economy)-Commands.people(economy) if Commands.present(economy) else 1
    if quick_show and not _ai_quiet and _away == 0.0:
        _open_timeline()
    while _advance_ai_action():
        pass
    _complete_ai_turn()
    if _timeline != null:
        _close_timeline(before,minf(TOLD_SECONDS,TOLD_IN_ALL/maxi(1,others)))
    if not _ai_running:
        _finish_presented_ai_turn()

# Derive reports from actual post-turn state, never inferred intentions.
# Scores are public mission information; no hidden positions are exposed.
static func _relay_turn_report(before: Dictionary, after: Dictionary, faction: int) -> String:
    if faction not in [0, 1] or not before.has("control") or not after.has("control"):
        return ""
    var nodes_before: Array = before["control"]["nodes"]
    var nodes_after: Array = after["control"]["nodes"]
    var captures := 0
    for i in range(mini(nodes_before.size(), nodes_after.size())):
        if int(nodes_before[i]["owner"]) != faction and int(nodes_after[i]["owner"]) == faction:
            captures += 1
    var earned: int = int(after["control"]["scores"][faction]) - int(before["control"]["scores"][faction])
    return "%d relés capturados, +%d señal." % [captures, earned]

func save_game(path: String = SaveStore.DEFAULT_PATH) -> bool:
    if _ai_running:
        message = "Espera a que termine el turno enemigo para guardar."
        return false # Do not persist a partially animated computer phase.
    var ok := SaveStore.save(state, path)
    message = "Partida guardada." if ok else "No se pudo guardar la partida."
    return ok

func load_game(path: String = SaveStore.DEFAULT_PATH) -> bool:
    var report: Dictionary = SaveStore.load_report(path)
    var restored: Dictionary = report["state"]
    if restored.is_empty():
        message = "No se pudo cargar la partida."
        return false
    # Selecting the autosave slot in the saved-games menu also abandons
    # an uncommitted reset. Loading an independent manual slot does not.
    if path == autosave_path:
        _autosave_reset_pending = false
    return _adopt_battle(restored, bool(report["recovered"]), false)

func begin_custom_map(candidate: Dictionary) -> bool:
    if _ai_running or campaign_locked or candidate.is_empty():
        return false
    # Round-trip before touching the active battle or either save slot.
    var raw := BattleCodec.encode(candidate)
    if raw.is_empty():
        return false
    var fresh := BattleCodec.decode(raw)
    # Buildings, several commands and signals come with the 3D editor; the
    # codec has already checked them as in any saved match.
    if fresh.is_empty() or int(fresh.get("winner", -2)) != -1:
        return false
    var alive := [false,false]
    for unit in fresh["units"]:
        if int(unit["hp"]) > 0:
            alive[int(unit["faction"])] = true
    if not alive[0] or not alive[1]:
        return false
    campaign_markers.clear()
    return _adopt_battle(fresh, false, true)

func _adopt_battle(restored: Dictionary, recovered: bool, from_editor: bool) -> bool:
    _reset_ai_presentation()
    _reset_battle_interaction()
    state = restored
    weather_visual_current = Weather.from_state(state)
    weather_visual_previous = weather_visual_current
    weather_blend = 1.0
    view_zoom = 1.0
    view_pan = Vector2.ZERO
    iso_zoom = 1.0
    iso_pan = Vector2.ZERO
    motion_effects.clear()
    unit_headings.clear()
    combat_effects.clear()
    mend_effects.clear()
    if is_instance_valid(_sfx):
        _sfx.stop_all()
    selected_factory_pos = Vector2i(-1,-1)
    inspected_cell = Vector2i(-1,-1)
    current_scenario_id = Scenarios.scenario_for_state(state)
    modern_roster = Arsenal.is_modern(state["units"]) or bool(state.get("economy", {}).get("modern", false))
    specialized_roster = Roles.is_specialized(state["units"])
    symmetric_setup = _infer_symmetric_setup()
    selected_id = ""
    inspected_enemy_id = ""
    pending_order.clear()
    _clear_destination_comparison()
    last_enemy_turn_report = ""
    last_economy_report = ""
    var loaded_winner := int(state.get("winner", -1))
    message = _victory_line(loaded_winner) if loaded_winner != -1 else "Partida cargada."
    if from_editor:
        message = "Mapa propio · elimina las unidades rivales." if not state.has("control") else "Mapa propio · elimina al rival o reúne los puntos de señal."
    elif recovered:
        message = "Se recuperó una copia anterior de la partida."
    # A saved computer turn must resume immediately; human input is locked during it.
    if _computer_on_duty() and int(state.get("winner", -1)) == -1:
        _play_ai_turn()
    _write_autosave(not from_editor)
    queue_redraw()
    return true

# Autosave is a separate file; manual "Guardar partida" always remains untouched.
# The main scene chooses when to restore so unit tests can create fresh boards.
func _infer_symmetric_setup() -> bool:
    # Existing v1 saved games contain per-unit attack values but no setup flag.
    # Those values do not decrease when units lose HP, so the mode is recoverable.
    for unit in state.get("units", []):
        if int(unit.get("faction", -1)) == 1:
            return int(unit.get("attack", 0)) == 5
    return false

func resume_autosave() -> bool:
    var report: Dictionary = SaveStore.load_report(autosave_path)
    var restored: Dictionary = report["state"]
    if restored.is_empty():
        return false
    # Explicitly restoring the committed battle abandons the unsaved
    # in-memory progress and its warning. A resumed enemy turn can raise
    # a new warning if its subsequent checkpoint fails to write.
    _autosave_reset_pending = false
    autosave_warning = ""
    _reset_ai_presentation()
    _reset_battle_interaction()
    state = restored
    weather_visual_current = Weather.from_state(state)
    weather_visual_previous = weather_visual_current
    weather_blend = 1.0
    view_zoom = 1.0
    view_pan = Vector2.ZERO
    iso_zoom = 1.0
    iso_pan = Vector2.ZERO
    motion_effects.clear()
    unit_headings.clear()
    combat_effects.clear()
    mend_effects.clear()
    if is_instance_valid(_sfx):
        _sfx.stop_all()
    selected_factory_pos = Vector2i(-1,-1)
    inspected_cell = Vector2i(-1,-1)
    current_scenario_id = Scenarios.scenario_for_state(state)
    modern_roster = Arsenal.is_modern(state["units"]) or bool(state.get("economy", {}).get("modern", false))
    specialized_roster = Roles.is_specialized(state["units"])
    symmetric_setup = _infer_symmetric_setup()
    selected_id = ""
    inspected_enemy_id = ""
    pending_order.clear()
    _clear_destination_comparison()
    last_enemy_turn_report = ""
    last_economy_report = ""
    message = "Se recuperó una copia anterior de la partida." if bool(report["recovered"]) else "Partida recuperada automáticamente."
    if _computer_on_duty() and int(state.get("winner", -1)) == -1:
        _play_ai_turn()
        _write_autosave()
    queue_redraw()
    return true

func _write_autosave(retain_previous: bool = true) -> bool:
    # Preserve reset intent even while writes are disabled. Startup's
    # explicit successful resume clears it before any normal rotation.
    if not retain_previous:
        _autosave_reset_pending = true
    if not autosave_enabled:
        return false
    var ok: bool = SaveStore.save(state, autosave_path, not _autosave_reset_pending)
    if ok:
        _autosave_reset_pending = false
    # An interrupted or unwritable save must not silently imply progress is safe.
    autosave_warning = "" if ok else "Atención: no se pudo guardar automáticamente. Guarda la partida manualmente."
    return ok
