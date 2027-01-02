extends Control
class_name TarvokaCampaignNativeBoard3D

# Native presentation only. A picked tile is routed to the campaign's
# original cell handler, never to a parallel BattleSession or a save store.
signal cell_pressed(cell: Vector2i)
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const Picker = preload("res://scripts/ui/BattleTerrainPicker3D.gd")
const Ranges = preload("res://scripts/ui/BattleRanges3D.gd")
const Prefs = preload("res://scripts/ui/DisplayPreferences.gd")
const Style = preload("res://scripts/ui/VisualStyle.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Weather = preload("res://scripts/core/Weather.gd")
const Climate = preload("res://scripts/ui/BattleWeather3D.gd")
const GraphicsPrefs = preload("res://scripts/ui/GraphicsPreferences.gd")
const Pace = preload("res://scripts/ui/FramePace.gd")
const Biomes = preload("res://scripts/ui/WinterBattleBiome.gd")
const MissionProps = preload("res://scripts/ui/CampaignPublicProps3D.gd")
const Landmarks = preload("res://scripts/ui/MissionLandmarks3D.gd")
const NativeFramebuffer = preload("res://scripts/ui/NativeFramebuffer3D.gd")
const FullBoard = preload("res://scripts/ui/FullBoardCamera.gd")
const UnitStatus = preload("res://scripts/ui/UnitStatusOverlay3D.gd")
const ObjectiveOverlay = preload("res://scripts/ui/CampaignObjectiveOverlay.gd")
const ActionShow = preload("res://scripts/ui/CampaignActionShow.gd")
const HitFeedback = preload("res://scripts/ui/BattleHitFeedback3D.gd")
const Motion = preload("res://scripts/ui/BattlePublicMotion3D.gd")
const Leavers = preload("res://scripts/ui/BattleLeavers3D.gd")
const Loading = preload("res://scripts/ui/BattleLoadingScreen.gd")
const Curtain = preload("res://scripts/ui/StoryCurtain.gd")
const ViewMode = preload("res://scripts/ui/BattleViewMode.gd")
const OBJECTIVE := Color(1.0,0.83,0.29,0.34)
const SELECTED := Color(1.0,0.86,0.36,0.42)
var _native_framebuffer = NativeFramebuffer.new()

var holder: SubViewportContainer
var preview: SubViewport
var camera: Camera3D
var scene: Node3D
var annotations: Node3D
var mission_props: Node3D
var _prop_key: Array = []
var cells: Dictionary = {}
var dimensions := Vector2i.ZERO
var zoom_factor := 1.0
var focus := Vector3.ZERO
var interactive := false
# Buildings of the chapter map, for the eye only: no rule knows them.
var scenery: Array = []
var _saved_field: Dictionary = {}
var _saved_scenery: Array = []
var _saved_sight: Dictionary = {}
var _saved_faction := -1
var _last_input_extent := Vector2.ZERO
var _battery_saver := false
var _night := false
var _overlay_key: Array = []
var _marked: Dictionary = {}
# A lesson names tiles of its board: none may be out of the picture.
var every_tile := false
var landmarks: Node3D # What stands on the places that the mission names.
var _landmark_key: Array = []
var _pressed := false
var _dragged := false
var _press := Vector2.ZERO
var _mouse_last := Vector2.ZERO
const DRAG_LIMIT := 10.0
var _touch_points: Dictionary = {}
var _touch_origin := Vector2.ZERO
var _touch_suppressed := false
var _pinch_distance := 0.0
var _pinch_midpoint := Vector2.ZERO
var _climate: Climate
var unit_status: UnitStatus
var objectives: ObjectiveOverlay
# The map covers the screen, as in a skirmish; otherwise the tilted view.
var full_board := true
# The briefing calls the units by these names.
var name_units := true
var name_everyone := false # The Academy also names the rival.
# An order is seen as in a skirmish: who moves walks there, who fires is seen
# firing. The mission tells its steps (tell); the first chapter and the Academy
# are played on a TouchBoard, which has cues of its own.
var actions: ActionShow
var cues: Control
var feedback: HitFeedback
var motion := Motion.new()
var _steps: Variant = null
var _leaving := Leavers.new() # Drawn although the field no longer has them.
var _water_clock := 0.0
var _water_tick := 0.0
var _cover: Loading # Over the map alone, where no curtain came down.
var _paced := false

func _ready() -> void:
    mouse_filter = Control.MOUSE_FILTER_STOP
    clip_contents = true
    _battery_saver = bool(Prefs.load_config(OS.has_feature("mobile"))["battery_saver"])
    holder = SubViewportContainer.new()
    holder.stretch = true
    holder.stretch_shrink = 1
    holder.mouse_filter = Control.MOUSE_FILTER_STOP
    add_child(holder)
    holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    holder.gui_input.connect(_on_input)
    preview = SubViewport.new()
    preview.own_world_3d = true
    preview.msaa_3d = Viewport.MSAA_DISABLED if _battery_saver or not GraphicsPrefs.enabled("antialiasing") else Viewport.MSAA_2X
    preview.render_target_update_mode = SubViewport.UPDATE_DISABLED
    holder.add_child(preview)
    var world := WorldEnvironment.new()
    world.name = "CampaignWorld"
    var env := Environment.new()
    env.background_mode = Environment.BG_COLOR
    env.background_color = Color("#263f50")
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color("#dce8ef")
    env.ambient_light_energy = 0.55
    world.environment = env
    preview.add_child(world)
    var sun := DirectionalLight3D.new()
    sun.name = "CampaignSun"
    sun.rotation_degrees = Vector3(-56,-36,0)
    sun.light_energy = 1.06
    sun.shadow_enabled = true
    preview.add_child(sun)
    camera = Camera3D.new()
    camera.projection = Camera3D.PROJECTION_ORTHOGONAL
    preview.add_child(camera)
    camera.current = true
    feedback = HitFeedback.new()
    feedback.every_role = true
    preview.add_child(feedback)
    motion.carries_all = true
    actions = ActionShow.new()
    add_child(actions)
    cues = actions
    objectives = ObjectiveOverlay.new()
    add_child(objectives)
    objectives.bind(holder,preview,camera)
    unit_status = UnitStatus.new()
    add_child(unit_status)
    unit_status.bind(holder,preview,camera)
    unit_status.feedback = feedback
    objectives.status = unit_status
    holder.resized.connect(_resize_target)
    hide()

static func _cell_set(source: Variant) -> Dictionary:
    var result: Dictionary = {}
    if source is Dictionary or source is Array:
        for cell in source:
            if cell is Vector2i:
                result[cell] = true
    return result

static func public_sight(snapshot: Dictionary) -> Dictionary:
    var visible: Dictionary = _cell_set(snapshot.get("visible",[]))
    var explored: Dictionary = _cell_set(snapshot.get("explored",[]))
    explored.merge(visible,true)
    return {"visible":visible,"explored":explored}

func _exit_tree() -> void:
    if _paced:
        Pace.begin()

func hide_board() -> void:
    hide()
    interactive = false
    _reset_input()
    if preview != null:
        preview.render_target_update_mode = SubViewport.UPDATE_DISABLED
        _native_framebuffer.disable(holder,preview)
    Terrain.Shelf.forget_the_rest()
    if is_instance_valid(unit_status):
        unit_status.clear()
        objectives.show_places([])
    forget()
    motion.reset()
    if is_instance_valid(_cover):
        _cover.finish()
    if is_instance_valid(scene):
        scene.free()
    scene = null
    annotations = null
    mission_props = null
    _prop_key.clear()
    _climate = null
    _saved_field.clear()
    _saved_sight.clear()
    _overlay_key.clear()
    cells.clear()
    dimensions = Vector2i.ZERO

func _resize_target() -> void:
    if not visible or holder == null or preview == null or not is_instance_valid(scene):
        return
    if holder.size!=_last_input_extent:
        _last_input_extent=holder.size
        _reset_input()
    if not NativeFramebuffer.valid_logical_extent(holder.size):
        return
    if not _battery_saver:
        _native_framebuffer.enable(holder,preview)
    else:
        _native_framebuffer.disable(holder,preview)
        var cap := Vector2(640,400)
        holder.stretch_shrink = clampi(ceili(maxf(holder.size.x/cap.x,holder.size.y/cap.y)),1,8)
    _update_camera()

# The steps of the order whose result comes with the next picture. A new
# mission, or one that is resumed, tells nothing: it is just there.
func tell(steps: Array) -> void:
    _steps = steps

# Something of the last order is still to be seen.
func showing() -> bool:
    return is_instance_valid(scene) and not (cues.motion_effects.is_empty() and cues.combat_effects.is_empty() and cues.mend_effects.is_empty() and not feedback.telling() and not MissionProps.moving(mission_props))

# Another battle takes the board: nothing of the last one is seen on it.
func forget() -> void:
    _steps = null
    _leaving.clear()
    motion.clear_headings()
    if is_instance_valid(actions):
        actions.clear()
        feedback.reset()

# Gets the last order ready to be seen on the new picture, before the old one
# is freed. Whoever is lost in it, or gets into a transport, is added to the
# units to be drawn and leaves when its moment comes.
func _stage(visual: Dictionary, sight: Dictionary, steps: Variant, player_faction: int) -> void:
    if _saved_field.is_empty() or not is_instance_valid(scene):
        actions.clear()
        feedback.reset()
        _leaving.clear()
        return
    if cues == actions:
        if steps == null or player_faction != _saved_faction:
            forget()
            return
        motion.conclude(actions,0)
        actions.tell(_saved_field,_saved_sight,visual,sight,steps)
    feedback.settle(scene)
    _leaving.clear()
    visual["units"] = _leaving.stage(cues,feedback,0,_saved_field["units"],visual["units"])

# One moment of what is being told, on the same clock for everybody.
func _present(delta: float) -> void:
    if not is_instance_valid(scene):
        return
    if cues == actions:
        actions.advance(delta)
    feedback.advance(delta,cues,0,scene,cells)
    motion.step(scene,cells,cues,0,feedback)
    _leaving.part(scene,cues,feedback)
    MissionProps.advance(mission_props,delta)

# As in a skirmish: ten small steps a second, none to save battery.
func _advance_water(delta: float) -> void:
    if _battery_saver or not is_instance_valid(scene) or not scene.has_meta("water_material_v40"):
        return
    _water_tick += maxf(delta,0.0)
    if _water_tick >= 0.1:
        _water_clock = fposmod(_water_clock+_water_tick,100.0)
        _water_tick = 0.0
        _place_water()

func _place_water() -> void:
    if scene.has_meta("water_material_v40"):
        (scene.get_meta("water_material_v40") as StandardMaterial3D).uv1_offset = Vector3(_water_clock*0.01,_water_clock*0.02,0.0)

func sync_board(field: Dictionary, selected: String, pending: Vector2i,
        moves: Dictionary, attacks: Dictionary, labels: Dictionary,
        enabled: bool, player_faction: int, sight: Dictionary = {}, night: bool = false, props: Array = []) -> bool:
    if not is_instance_valid(preview) or not Rules.valid_terrain(field.get("terrain",[])):
        hide_board()
        return false
    props = props+Landmarks.travellers(labels,field,props)
    var steps: Variant = _steps
    _steps = null
    var old_props: Dictionary = MissionProps.public_positions(mission_props)
    var opening: bool = not is_instance_valid(scene)
    var rebuild: bool = opening or field != _saved_field or scenery != _saved_scenery or sight != _saved_sight or player_faction != _saved_faction or night != _night
    if rebuild or interactive!=enabled:
        # A release from the previous mission state must never issue an
        # order after a turn, checkpoint, or input-ownership transition.
        _reset_input()
    if rebuild:
        var visual: Dictionary = field.duplicate(true)
        # Explicit public mask comes from the mission, not from reconstructed
        # visibility after stripping hidden actors. Do not retain raw actors.
        if not sight.is_empty():
            var public_units: Array = []
            for unit in visual.get("units",[]):
                if int(unit.get("faction",-1)) == 0 or sight["visible"].has(unit.get("pos")):
                    public_units.append(unit)
            visual["units"] = public_units
        _stage(visual,sight,steps,player_faction)
        var faction: int = clampi(player_faction,0,Style.FACTIONS.size()-1)
        var rival: int = 1 if faction != 1 else 0
        visual["visual_factions"] = {"0":Style.FACTIONS[faction]["key"],"1":Style.FACTIONS[rival]["key"]}
        var dressed: Dictionary = visual
        if not scenery.is_empty():
            dressed = visual.duplicate()
            dressed["economy"] = visual.get("economy",{}).duplicate()
            dressed["economy"]["sites"] = dressed["economy"].get("sites",[])+scenery
        var fresh: Node3D = Terrain.build(dressed,"",0,false,false,false,false,false,not _battery_saver,sight)
        if fresh == null:
            hide_board()
            return false
        var old_size := dimensions
        var weather_mode: String = Weather.from_state(visual)
        var initial: Vector2 = _climate.weights() if is_instance_valid(_climate) else Vector2(1.0 if weather_mode==Weather.RAIN else 0.0,1.0 if weather_mode==Weather.SNOW else 0.0)
        if is_instance_valid(scene):
            scene.free()
        mission_props = null
        scene = fresh
        preview.add_child(scene)
        cells = scene.get_meta("public_cells")
        dimensions = scene.get_meta("board_size")
        FullBoard.apply(scene,full_board)
        feedback.transform = scene.transform
        actions.battery_saver = _battery_saver
        actions.set_ground(visual)
        _place_water()
        motion.reset()
        motion.apply_headings(scene,dimensions,0)
        Terrain.Shelf.ask(Terrain.Shelf.KINDS)
        unit_status.names = _unit_names(visual)
        unit_status.refresh(scene,visual,0)
        feedback.set_wounded(unit_status.wounded())
        _present(0.0)
        _saved_field = field.duplicate(true)
        _saved_sight = sight.duplicate(true)
        _saved_scenery = scenery.duplicate(true)
        _saved_faction = player_faction
        _night = night
        var sun: DirectionalLight3D = preview.get_node("CampaignSun") as DirectionalLight3D
        var world: WorldEnvironment = preview.get_node("CampaignWorld") as WorldEnvironment
        var biome: String = Biomes.from_state(visual)
        var background: Color = Color("#394d5b")
        match biome:
            Biomes.WINTER: background = Color("#9fb6c2")
            Biomes.CANYON: background = Color("#8d8377")
            Biomes.COASTAL: background = Color("#4d7d89")
            Biomes.DESERT: background = Color("#aa967a")
            Biomes.URBAN: background = Color("#687782")
        _climate = Climate.new()
        _climate.name = "CampaignClimate3D"
        _climate.void_color = FullBoard.VOID if full_board else Color.TRANSPARENT
        scene.add_child(_climate)
        var no_origins: Array[Vector3] = []
        var geometry: Dictionary = {"origins":no_origins,"surface":null}
        if weather_mode!=Weather.CLEAR or visual.has("weather_cycle") or initial.length_squared()>0.0:
            geometry = Terrain.weather_geometry(cells,biome,scene.has_meta(Terrain.Sight.FOG))
        _climate.configure(geometry["origins"],geometry["surface"],world.environment,sun,background,weather_mode,initial,night)
        _climate.advance(0.0,_battery_saver,GraphicsPrefs.enabled("shadows"),GraphicsPrefs.enabled("weather_effects"))
        annotations = null
        _prop_key.clear()
        _overlay_key.clear()
        if old_size != dimensions:
            old_props.clear()
            frame_map()
    # Mission objects depend only on public positions and quality; a
    # selection/preview changes the overlay, not the convoy or civilians.
    if not is_instance_valid(mission_props) or props != _prop_key:
        _sync_props(props,old_props,steps != null)
    var next_key: Array = [selected,pending,moves.duplicate(),attacks.duplicate(),labels.duplicate()]
    if next_key != _overlay_key:
        _overlay_key = next_key
        _draw_annotations(selected,pending,moves,attacks,labels)
    interactive = enabled
    show()
    preview.render_target_update_mode = SubViewport.UPDATE_ALWAYS
    _resize_target()
    if rebuild and (opening or Curtain.is_down() or is_instance_valid(_cover) and _cover.revealing()):
        _light_up()
    return true

# What is drawn for the first time holds the picture while the driver writes
# its programs: it is met little by little, behind the curtain of the chapter
# that opens or, in the Academy, behind a cover of its own.
func _light_up() -> void:
    if not ViewMode.always_3d() or Curtain.light(scene):
        return
    if not is_instance_valid(_cover):
        if Loading.Warmup.strange(preview) < Loading.FEW:
            Loading.Warmup.slip(preview)
            return
        _cover = Loading.new(Control.new())
        _cover.what = "el terreno"
        add_child(_cover)
    _cover.appear()
    _cover.reveal(scene)

# Shown as written in the orders of the briefing: "C02_S1" is S1.
func _unit_names(field: Dictionary) -> Dictionary:
    var result: Dictionary = {}
    if name_units:
        for unit in field.get("units",[]):
            if name_everyone or int(unit.get("faction",-1)) == 0:
                result[str(unit["id"])] = str(unit["id"]).get_slice("_",str(unit["id"]).get_slice_count("_")-1)
    return result

func set_full_board(enabled: bool) -> void:
    if full_board == enabled:
        return
    full_board = enabled
    if is_instance_valid(scene):
        FullBoard.apply(scene,enabled)
        feedback.transform = scene.transform
        _climate.void_color = FullBoard.VOID if enabled else Color.TRANSPARENT
        _climate.advance(0.0,_battery_saver,GraphicsPrefs.enabled("shadows"),GraphicsPrefs.enabled("weather_effects"))
        _place_objectives()
        frame_map()

# Graphics options changed while the mission is open. The next sync rebuilds
# the scene only when the quality level did.
func apply_graphics(battery_saver: bool) -> void:
    if _battery_saver != battery_saver:
        _battery_saver = battery_saver
        _saved_field.clear()
    preview.msaa_3d = Viewport.MSAA_DISABLED if _battery_saver or not GraphicsPrefs.enabled("antialiasing") else Viewport.MSAA_2X
    _resize_target()

# "told": an order brought this picture, and whoever it took to another tile
# is seen going there. A mission that begins, or that is resumed, is just there.
func _sync_props(props: Array, previous: Dictionary, told: bool) -> void:
    if is_instance_valid(mission_props):
        mission_props.free()
    mission_props = Node3D.new()
    mission_props.name = "CampaignPublicProps"
    scene.add_child(mission_props)
    mission_props.set_meta("mission_prop_count",MissionProps.build(mission_props,cells,props,not _battery_saver,previous))
    if told and not _battery_saver:
        var taken: Array = _saved_field["units"].filter(func(unit): return int(unit["hp"]) > 0).map(func(unit): return unit["pos"])
        for walk in MissionProps.set_off(mission_props,cells,props,previous,taken):
            actions.escort(walk["kind"],walk["cell"],walk["seconds"])
    _prop_key = props.duplicate(true)

func _draw_annotations(selected: String, pending: Vector2i, moves: Dictionary, attacks: Dictionary, labels: Dictionary) -> void:
    if is_instance_valid(annotations):
        annotations.free()
    annotations = Node3D.new()
    annotations.name = "CampaignPublicAnnotations"
    scene.add_child(annotations)
    var reach: Array[Vector2i] = []
    var targets: Array[Vector2i] = []
    var chosen: Array[Vector2i] = []
    for pos in moves:
        if cells.has(pos) and bool(cells[pos].get("seen",false)) and pos != pending and not attacks.has(pos):
            reach.append(pos)
    for pos in attacks:
        if cells.has(pos) and bool(cells[pos].get("visible",false)) and pos != pending:
            targets.append(pos)
    if cells.has(pending):
        chosen.append(pending)
    Ranges.paint(annotations,reach,cells,scene,Ranges.MOVEMENT,"CampaignLegalTiles")
    Ranges.paint(annotations,targets,cells,scene,Ranges.TARGET,"CampaignTargetTiles")
    Ranges.paint(annotations,chosen,cells,scene,Color(1.0,0.8,0.22,0.55),"CampaignPendingTile")
    var marked: Array[Vector2i] = []
    _marked = {}
    for pos in labels:
        if cells.has(pos):
            _marked[pos] = str(labels[pos])
            if pos != pending and not moves.has(pos) and not attacks.has(pos):
                marked.append(pos)
    Ranges.paint(annotations,marked,cells,scene,OBJECTIVE,"CampaignObjectiveTiles")
    # Only a public unit that is really drawn can be highlighted.
    var own: Array[Vector2i] = []
    for unit in _saved_field.get("units",[]):
        if str(unit.get("id","")) == selected and int(unit.get("faction",-1)) == 0 and int(unit.get("hp",0)) > 0 and cells.has(unit["pos"]):
            own.append(unit["pos"])
    Ranges.paint(annotations,own,cells,scene,SELECTED,"CampaignSelectedTile")
    _raise_landmarks()
    _place_objectives()

func _raise_landmarks() -> void:
    var taken: Array = _prop_key.map(func(item): return item.get("cell"))
    var known: Array = _marked.keys().filter(func(pos): return cells[pos].get("seen",false) or cells[pos].get("visible",false))
    var key: Array = [_marked,taken,known,_saved_faction]
    if is_instance_valid(landmarks) and key == _landmark_key:
        return
    _landmark_key = key.duplicate(true)
    if is_instance_valid(landmarks):
        landmarks.free()
    landmarks = Node3D.new()
    landmarks.name = "LugaresDeLaMision"
    scene.add_child(landmarks)
    var colors: Array = [0,1].map(func(seat): return Terrain.FactionIdentity.color_for(_saved_field,seat))
    Landmarks.build(landmarks,cells,_marked,taken,colors)

func _place_objectives() -> void:
    var places: Array = []
    var near: Vector3 = Vector3.BACK.rotated(Vector3.UP,_heading())*Terrain.CELL
    var seen: Array = _saved_field.get("units",[]).filter(func(unit): return int(unit.get("hp",0)) > 0 and (int(unit.get("faction",-1)) == 0 or bool(cells.get(unit["pos"],{}).get("visible",false)))).map(func(unit): return unit["pos"])
    for pos in _marked:
        var ground: Vector3 = scene.transform*(Terrain.world_at(pos)+Vector3.UP*Terrain.model_surface_y(cells,pos))
        places.append({"text":_marked[pos],"at":ground+near*0.18,"middle":ground,"far":ground-near*0.5,"taken":pos in seen})
    if is_instance_valid(landmarks):
        Landmarks.place(landmarks,cells,_heading())
    objectives.show_places(places)

# Direction from the map towards the player.
func _heading() -> float:
    return FullBoard.yaw(dimensions,holder.size) if full_board else PI*0.25
func frame_map() -> void:
    if dimensions.x <= 0:
        return
    focus = Terrain.world_at(Vector2i.ZERO)+Vector3(float(dimensions.x-1)*Terrain.CELL*0.5,0,float(dimensions.y-1)*Terrain.CELL*0.5)
    if full_board and not every_tile:
        focus = FullBoard.opening(dimensions,holder.size,_saved_field.get("units"),0)
    zoom_factor = 1.0
    _update_camera()

func set_zoom_factor(value: float) -> void:
    if not is_finite(value) or value<=0.0 or not NativeFramebuffer.projection_ready(holder,preview,camera):
        return
    zoom_factor = clampf(value,1.0,3.5)
    _update_camera()

func _update_camera() -> void:
    if dimensions.x<=0 or dimensions.y<=0 or not is_instance_valid(camera) or not is_instance_valid(holder) or not NativeFramebuffer.valid_logical_extent(holder.size):
        return
    if full_board:
        var whole: float = FullBoard.whole(dimensions,holder.size) if every_tile else FullBoard.size(dimensions,holder.size)
        var lean: float = FullBoard.tilt(dimensions,holder.size)
        camera.size = maxf(minf(FullBoard.CLOSEST,whole),whole/zoom_factor)
        focus = FullBoard.hold(dimensions,holder.size,focus,camera.size,true)
        focus.y = FullBoard.GROUND_Y
        camera.position = focus+(Vector3.BACK.rotated(Vector3.UP,_heading())*cos(lean)+Vector3.UP*sin(lean))*maxf(12.0,camera.size*1.15)
        camera.look_at(focus,Vector3.UP)
        return
    focus.y = 0.0
    var aspect: float = maxf(0.5,holder.size.x/holder.size.y)
    var diagonal: float = float(dimensions.x+dimensions.y)*Terrain.CELL*0.7071
    camera.size = maxf(diagonal*0.9,diagonal*1.12/aspect)/zoom_factor
    camera.position = focus+Vector3(0.65,0.94,0.65)*maxf(camera.size,20.0)
    camera.look_at(focus,Vector3.UP)

func pick_cell(point: Vector2) -> Vector2i:
    if not is_instance_valid(scene) or not NativeFramebuffer.projection_ready(holder,preview,camera):
        return Vector2i(-1,-1)
    if not point.is_finite() or not Rect2(Vector2.ZERO,holder.size).has_point(point):
        return Vector2i(-1,-1)
    var pixel: Vector2 = point*(Vector2(preview.size)/holder.size)
    if not pixel.is_finite():
        return Vector2i(-1,-1)
    var origin: Vector3 = camera.project_ray_origin(pixel)
    var direction: Vector3 = camera.project_ray_normal(pixel)
    if not origin.is_finite() or not direction.is_finite():
        return Vector2i(-1,-1)
    # The picker knows real heights: undo the full-screen relief on the ray.
    var upright: Transform3D = scene.transform.affine_inverse()
    var hit: Dictionary = Picker.cast(cells,upright*origin,(upright.basis*direction).normalized())
    return hit.get("cell",Vector2i(-1,-1))

func _process(_delta: float) -> void:
    if not visible or not is_instance_valid(preview):
        if _paced:
            _paced = false
            Pace.begin()
        return
    _paced = true
    Pace.step(not (showing() or is_instance_valid(_cover) and _cover.visible))
    if not NativeFramebuffer.projection_ready(holder,preview,camera):
        _reset_input()
    Terrain.Shelf.tick()
    if is_instance_valid(_cover) and _cover.visible:
        if _cover.revealing():
            _cover.step_reveal()
        else:
            _cover.finish()
    if is_instance_valid(_climate):
        _climate.advance(_delta,_battery_saver,GraphicsPrefs.enabled("shadows"),GraphicsPrefs.enabled("weather_effects"))
    _present(_delta)
    _advance_water(_delta)
    if _native_framebuffer.active:
        _native_framebuffer.sync(holder,preview)
        return
    var cap := Vector2i(640,400) if _battery_saver else Vector2i(2560,1440)
    if preview.size.x>cap.x or preview.size.y>cap.y:
        holder.stretch_shrink = mini(8,holder.stretch_shrink+1)

func _reset_input() -> void:
    _pressed = false
    _dragged = false
    _touch_points.clear()
    _touch_suppressed = false
    _pinch_distance = 0.0

func _notification(what: int) -> void:
    if what==NOTIFICATION_APPLICATION_FOCUS_OUT or (what==NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree()):
        _reset_input()

func _pan_by(relative: Vector2) -> void:
    if not relative.is_finite() or dimensions.x<=0 or dimensions.y<=0 or not NativeFramebuffer.projection_ready(holder,preview,camera):
        return
    var step: float = camera.size/holder.size.y
    var right: Vector3 = camera.global_transform.basis.x
    var forward := Vector3(-right.z,0,right.x)
    # A finger moves the ground under it, also when seen from a low angle.
    var depth: float = 1.0/sin(FullBoard.tilt(dimensions,holder.size)) if full_board else 1.0
    var candidate: Vector3 = focus-(right*relative.x+forward*relative.y*depth)*step
    if not candidate.is_finite():
        return
    candidate.x = clampf(candidate.x,0,float(dimensions.x-1)*Terrain.CELL)
    candidate.z = clampf(candidate.z,0,float(dimensions.y-1)*Terrain.CELL)
    focus = candidate
    _update_camera()

func _tap_at(point: Vector2) -> void:
    if not interactive or not Rect2(Vector2.ZERO,holder.size).has_point(point):
        return
    var picked: Vector2i = pick_cell(point)
    if picked.x>=0:
        cell_pressed.emit(picked)

func _begin_pinch() -> void:
    _touch_suppressed = true
    _pinch_distance = 0.0
    if _touch_points.size()!=2:
        return
    var points: Array = _touch_points.values()
    _pinch_distance = points[0].distance_to(points[1])
    _pinch_midpoint = (points[0]+points[1])*0.5

func _on_input(event: InputEvent) -> void:
    if not visible or not is_instance_valid(scene):
        return
    if not NativeFramebuffer.projection_ready(holder,preview,camera):
        _reset_input()
        return
    if event is InputEventScreenTouch or event is InputEventScreenDrag or event is InputEventMouse:
        if not event.position.is_finite():
            _reset_input()
            return
    # Real touch owns the gesture; its emulated mouse events are ignored.
    # Once a second finger appears, no release in that gesture can order.
    if event is InputEventScreenTouch:
        if event.pressed and not event.canceled:
            _pressed = false
            _dragged = false
            if _touch_points.has(event.index):
                _touch_suppressed = true
                holder.accept_event()
                return
            if _touch_points.is_empty() and not Rect2(Vector2.ZERO,holder.size).has_point(event.position):
                holder.accept_event()
                return
            _touch_points[event.index] = event.position
            if _touch_points.size()==1:
                _touch_origin = event.position
                _touch_suppressed = false
            else:
                _begin_pinch()
        elif _touch_points.has(event.index):
            var tap: bool = _touch_points.size()==1 and not _touch_suppressed and not event.canceled and _touch_origin.distance_to(event.position)<=DRAG_LIMIT
            _touch_points.erase(event.index)
            if _touch_points.is_empty():
                _touch_suppressed = false
                _pinch_distance = 0.0
                if tap:
                    _tap_at(event.position)
            else:
                _begin_pinch()
        holder.accept_event()
    elif event is InputEventScreenDrag:
        if not _touch_points.has(event.index):
            return
        var previous: Vector2 = _touch_points[event.index]
        _touch_points[event.index] = event.position
        if _touch_points.size()==2:
            var points: Array = _touch_points.values()
            var distance: float = points[0].distance_to(points[1])
            var middle: Vector2 = (points[0]+points[1])*0.5
            if not is_finite(distance) or not middle.is_finite() or distance<7.0:
                _pinch_distance=0.0
            else:
                if is_finite(_pinch_distance) and _pinch_distance>7.0:
                    _pan_by(middle-_pinch_midpoint)
                    set_zoom_factor(zoom_factor*distance/_pinch_distance)
                _pinch_distance = distance
                _pinch_midpoint = middle
        elif _touch_points.size()==1:
            if event.position.distance_to(_touch_origin)>DRAG_LIMIT:
                _touch_suppressed = true
            if _touch_suppressed:
                _pan_by(event.position-previous)
        holder.accept_event()
    elif event is InputEventMouseButton:
        if event.device==InputEvent.DEVICE_ID_EMULATION or not _touch_points.is_empty():
            holder.accept_event()
            return
        if event.pressed and not event.canceled and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
            set_zoom_factor(zoom_factor*(1.2 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.0/1.2))
            holder.accept_event()
        elif event.button_index==MOUSE_BUTTON_LEFT:
            if event.pressed and not event.canceled:
                if _pressed:
                    _dragged = true
                    holder.accept_event()
                    return
                if not Rect2(Vector2.ZERO,holder.size).has_point(event.position):
                    holder.accept_event()
                    return
                _pressed = true
                _dragged = false
                _press = event.position
                _mouse_last = event.position
            elif _pressed:
                _pressed = false
                if not event.canceled and not _dragged and _press.distance_to(event.position)<=DRAG_LIMIT:
                    _tap_at(event.position)
            holder.accept_event()
    elif event is InputEventMouseMotion and _pressed:
        if event.device==InputEvent.DEVICE_ID_EMULATION:
            holder.accept_event()
            return
        if not _dragged and event.position.distance_to(_press)>DRAG_LIMIT:
            _dragged = true
        if _dragged:
            # Use the same validated local coordinates as the touch path;
            # an invalid OS relative delta cannot poison camera focus.
            _pan_by(event.position-_mouse_last)
        _mouse_last = event.position
        holder.accept_event()
