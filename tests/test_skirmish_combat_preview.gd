extends SceneTree

const Roles = preload("res://scripts/core/UnitRoles.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Hints = preload("res://scripts/core/TacticalHints.gd")
const Preview = preload("res://scripts/ui/CombatPreviewData.gd")
const PreviewPanel = preload("res://scripts/ui/CombatPreviewPanel.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const BattleActions = preload("res://scripts/core/BattleActions.gd")
const Terrain = preload("res://scripts/core/TerrainTactics.gd")
const Domains = preload("res://scripts/core/Domains.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var attacker := Roles.make_unit("A",0,Vector2i(1,2),"line")
    var defender := Roles.make_unit("X",1,Vector2i(2,2),"line")
    var map: Array = Scenarios.terrain(1)
    assert(map[2][2] == "forest")
    var state: Dictionary = Session.start([attacker,defender],map,0,true)
    var snapshot: Dictionary = state.duplicate(true)
    var preview_order := {
        "kind":"attack","unit_id":"A","target_id":"X","cell":Vector2i(2,2)
    }
    var hinted: Dictionary = Hints.for_unit(state,"A")["attacks"][Vector2i(2,2)]
    var forecast: Dictionary = Preview.estimate(state,preview_order)
    _check_forecast_public_authority(map)
    _check_outcome_consistency(map)
    _check_shared_attack_observation()
    assert(bool(forecast["valid"]))
    assert(int(forecast["enemy_loss"]) == mini(int(defender["hp"]),int(hinted["damage"])))
    assert(int(forecast["counter_max"]) == int(hinted["counter_damage"]))
    assert(int(forecast["defender_after"]) == maxi(0,int(defender["hp"])-int(hinted["damage"])))
    assert(str(forecast["explanation"]).contains("Cobertura enemiga: +1"))
    assert(str(forecast["counter_note"]).contains("MAXIMA"))
    assert(state == snapshot)
    var summit: Dictionary = Session.start([
        Roles.make_unit("A",0,Vector2i(4,0),"line"),
        Roles.make_unit("X",1,Vector2i(4,1),"line")
    ],map)
    var high_order := {"kind":"attack","unit_id":"A","target_id":"X","cell":Vector2i(4,1)}
    assert(str(Preview.estimate(summit,high_order)["explanation"]).contains("Ataque desde altura: +1"))
    var uphill: Dictionary = Session.start([
        Roles.make_unit("A",0,Vector2i(4,1),"line"),
        Roles.make_unit("X",1,Vector2i(4,0),"line")
    ],map)
    high_order["cell"] = Vector2i(4,0)
    assert(str(Preview.estimate(uphill,high_order)["explanation"]).contains("Ataque cuesta arriba: -1"))
    var disposable: Dictionary = Session.start([
        Roles.make_unit("F",0,Vector2i(2,2),"fpv"),
        Roles.make_unit("T",1,Vector2i(3,2),"tank")
    ],map)
    var kamikaze: Dictionary = Preview.estimate(disposable,{
        "kind":"attack","unit_id":"F","target_id":"T","cell":Vector2i(3,2)
    })
    assert(bool(kamikaze["valid"]))
    assert(bool(kamikaze["consumed"]) and int(kamikaze["attacker_after_min"]) == 0)
    # A hypothetical unseen reacted flag is never used to tell the player
    # that a defender cannot respond. No hidden ammo or readiness leaks.
    var altered: Dictionary = state.duplicate(true)
    altered["units"][1]["reacted"] = true
    assert(int(Preview.estimate(altered,preview_order)["counter_max"]) == int(forecast["counter_max"]))
    var forged: Dictionary = preview_order.duplicate(true)
    forged["target_id"] = "OTRO"
    assert(not bool(Preview.estimate(state,forged).get("valid",false)))
    var hidden: Dictionary = Session.start([
        Roles.make_unit("A",0,Vector2i(1,2),"line"),
        Roles.make_unit("X",1,Vector2i(8,6),"line")
    ],map,0,true)
    forged["target_id"] = "X"
    forged["cell"] = Vector2i(8,6)
    assert(not bool(Preview.estimate(hidden,forged).get("valid",false)))
    assert(not bool(Preview.estimate(state,{}).get("valid",false)))

    var main: Control = load("res://scenes/Main.tscn").instantiate()
    root.add_child(main)
    await process_frame
    var board = main.board
    assert(main.skirmish_setup != null)
    assert(not main.skirmish_setup.visible)
    var battle_snapshot: Dictionary = board.state.duplicate(true)
    main._prepare_skirmish()
    var setup: Control = main.skirmish_setup
    assert(setup.visible)
    assert(board.state == battle_snapshot)
    setup.apply_preset(0)
    var choices: Dictionary = setup.options()
    assert(choices["roster"] == 0 and choices["economy"] == 0 and choices["size"] == 0)
    setup.apply_preset(2)
    choices = setup.options()
    assert(choices["roster"] == 2 and choices["economy"] == 1 and choices["objective"] == 1)
    assert(choices["scenario"] == Scenarios.RANDOM_SCENARIO_ID)
    assert(board.state == battle_snapshot)
    setup.load_choices({"scenario":0,"size":0,"roster":0,"fog":0,"economy":1,
        "objective":0,"balance":0,"first":0,"seed":12345})
    assert(setup.options()["economy"] == 0) # Invalid classic+economy combination normalized.
    assert(setup.economy_picker.disabled)
    # The setup button only requests an existing confirmation. No automatic reset.
    setup.start_button.pressed.emit()
    assert(board.state == battle_snapshot)
    assert(main.new_game_dialog != null)
    main.new_game_dialog.confirmed.emit()
    assert(not setup.visible)
    assert(board.state["faction"] == 0)
    assert(board.state["terrain"].size() == 8)

    board.state = state
    board.selected_id = "A"
    board.inspected_cell = Vector2i(2,2)
    board.pending_order = preview_order
    main._set_compact_hud(true)
    main._process(0.0)
    assert(main.compact_combat_preview.visible)
    assert(main.sidebar_combat_preview.visible)
    assert(main.compact_combat_preview.exchange.text.contains("Respuesta hasta"))
    assert(main.compact_combat_preview.effects.text.contains("Cobertura enemiga"))
    _check_shared_attack_advisory(main,forecast)
    assert(not main.compact_info_panel.visible) # One compact overlay, never two.
    var same_state: Dictionary = board.state.duplicate(true)
    _check_classic_forecast_boundary(main,preview_order)
    board.cancel_selection()
    main._process(0.0)
    assert(not main.compact_combat_preview.visible)
    assert(board.state == same_state)
    assert(not main.immersive_battle_hud.order_advisory.visible)
    # A one-way unit must not imply it survives with zero merely optional HP.
    board.state=disposable.duplicate(true)
    board.ai_enabled=false
    board.selected_id="F"
    board.pending_order={"kind":"attack","unit_id":"F","target_id":"T","cell":Vector2i(3,2)}
    main._process(0.0)
    assert(main.immersive_battle_hud.order_advisory.is_visible_in_tree())
    assert(main.immersive_battle_hud.order_advisory.text.contains("Un solo uso"))
    assert(main.immersive_battle_hud.order_advisory.tooltip_text.contains("se consume"))
    assert(board.state==disposable)
    board.cancel_selection()
    main._process(0.0)
    assert(not main.immersive_battle_hud.order_advisory.visible)
    print("PASS immersive one-way advisory: native consumption warning and cancellation, no mutation")

    main.queue_free()
    for suffix in ["",".bak"]:
        var path: String = "user://tarvoka_autosave_v1.json" + suffix
        if FileAccess.file_exists(path):
            assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK)
    print("PASS skirmish setup and combat forecast: presets, confirmation, forest cover, counter upper bound, fog privacy, HUD")
    quit(0)

func _check_classic_forecast_boundary(main:Control,order:Dictionary)->void:
    var board:Control=main.board
    board.autosave_enabled=false
    var original:Dictionary=board.state
    var old_ai:bool=board.ai_enabled
    var old_confirm:bool=board.require_order_confirmation
    board.require_order_confirmation=true
    var denied:=0
    for mode in ["selection","campaign","ai","compare","rival"]:
        board.state=original.duplicate(true)
        board.ai_enabled=old_ai
        board.selected_id="A"
        board.campaign_locked=false
        board._ai_running=false
        board.compare_mode=false
        board.pending_order=order.duplicate(true)
        if mode=="selection":
            board.selected_id=""
        elif mode=="campaign":
            board.campaign_locked=true
        elif mode=="ai":
            board._ai_running=true
        elif mode=="compare":
            board.compare_mode=true
        else:
            board.ai_enabled=true
            board.state["faction"]=1
            board.selected_id="X"
            board.pending_order={"kind":"attack","unit_id":"X","target_id":"A","cell":Vector2i(1,2)}
        # The pure quote really is valid even while its UI context is not.
        assert(Preview.estimate(board.state,board.pending_order).get("valid",false))
        var snapshot:Dictionary=board.state.duplicate(true)
        var pending_ref:Dictionary=board.pending_order
        var pending_snapshot:Dictionary=pending_ref.duplicate(true)
        main._process(0.0)
        assert(not main.immersive_battle_hud.pending_order_available)
        assert(not main.immersive_battle_hud.order_advisory.visible and main.immersive_battle_hud.order_advisory.text.is_empty())
        assert(not main.compact_combat_preview.visible and not main.sidebar_combat_preview.visible)
        assert(main.order_preview_label.text=="Orden no disponible. Cancela la selección.")
        assert(main.confirm_button.disabled and main.compact_confirm.disabled and main.expanded_confirm.disabled)
        assert(not main.cancel_button.disabled and not main.compact_cancel.disabled and not main.expanded_cancel.disabled)
        # Main may retire a conflicting compare session during refresh.
        # Reproduce the same context at dispatch, before the next frame.
        if mode=="compare":
            board.compare_mode=true
        main.confirm_button.pressed.emit()
        main.compact_confirm.pressed.emit()
        main.expanded_confirm.pressed.emit()
        assert(board.state==snapshot and is_same(board.pending_order,pending_ref) and board.pending_order==pending_snapshot)
        denied+=1
    board.state=original
    board.ai_enabled=old_ai
    board.selected_id="A"
    board.campaign_locked=false
    board._ai_running=false
    board.compare_mode=false
    board.require_order_confirmation=old_confirm
    board.pending_order=order.duplicate(true)
    main._process(0.0)
    assert(main.immersive_battle_hud.pending_order_available)
    assert(main.immersive_battle_hud.order_advisory.is_visible_in_tree())
    assert(main.compact_combat_preview.visible and main.sidebar_combat_preview.visible)
    assert(not main.confirm_button.disabled and not main.compact_confirm.disabled and not main.expanded_confirm.disabled)
    assert(denied==5)
    print("PASS classic combat forecast boundary: five valid pure quotes denied by context, fifteen forced confirmations and recovery")


func _check_forecast_public_authority(map: Array) -> void:
    var phases: int=0
    var orders: int=0
    var records: int=0
    var recovered: int=0
    for side in [0,1]:
        for fog in [false,true]:
            var state: Dictionary=Session.start([
                Roles.make_unit("A",0,Vector2i(1,2),"line"),
                Roles.make_unit("X",1,Vector2i(2,2),"line")
            ],map,side,fog)
            var uid: String="A" if side==0 else "X"
            var target: String="X" if side==0 else "A"
            var pending: Dictionary={"kind":"attack","unit_id":uid,"target_id":target,"cell":Vector2i(2 if side==0 else 1,2)}
            var frozen: Dictionary=state.duplicate(true)
            var exact: Dictionary=Preview.estimate(state,pending)
            assert(exact["valid"])
            var panel=PreviewPanel.new()
            root.add_child(panel)
            for field in ["winner","faction"]:
                for value in [null,false,"0",2,-2,"missing"]:
                    var invalid: Dictionary=state.duplicate(true)
                    if value is String and value=="missing":
                        invalid.erase(field)
                    else:
                        invalid[field]=value
                    _assert_forecast_rejected(panel,state,pending,exact,invalid,pending)
                    phases+=1
            for mode in range(7):
                var bad_order: Dictionary=pending.duplicate(true)
                match mode:
                    0: bad_order["kind"]=false
                    1: bad_order["unit_id"]=7
                    2: bad_order["target_id"]=7
                    3: bad_order["target_id"]=uid
                    4: bad_order["cell"]="2,2"
                    5: bad_order["cell"]=Vector2i(-1,0)
                    6: bad_order.erase("target_id")
                _assert_forecast_rejected(panel,state,pending,exact,state,bad_order)
                orders+=1
            for identity in [uid,target]:
                for field in ["id","hp","faction","pos","role"]:
                    var invalid: Dictionary=state.duplicate(true)
                    for unit in invalid["units"]:
                        if unit["id"]==identity:
                            unit[field]={"id":7,"hp":"10","faction":str(unit["faction"]),"pos":"1,2","role":false}[field]
                    _assert_forecast_rejected(panel,state,pending,exact,invalid,pending)
                    records+=1
            var unobservable: Dictionary=pending.duplicate(true)
            unobservable["target_id"]="NO_EXISTE"
            var absent: Dictionary=Preview.estimate(state,unobservable)
            var outside: Dictionary=pending.duplicate(true)
            outside["cell"]=Vector2i(8,6)
            assert(Preview.estimate(state,outside)==absent)
            # Old saves legally omit the role field. Preserve the generic
            # soldier label and the authoritative damage for those units.
            var legacy: Dictionary=state.duplicate(true)
            for unit in legacy["units"]:
                unit.erase("role")
            var legacy_frozen: Dictionary=legacy.duplicate(true)
            var legacy_quote: Dictionary=Preview.estimate(legacy,pending)
            var legacy_hint: Dictionary=Hints.attack_options(legacy,uid,pending["cell"])[target]
            assert(legacy_quote["valid"] and legacy_quote["attacker"]=="Soldado" and legacy_quote["defender"]=="Soldado")
            assert(legacy_quote["enemy_loss"]==mini(legacy_quote["defender_hp"],legacy_hint["damage"]))
            assert(legacy==legacy_frozen)
            assert(state==frozen and Preview.estimate(state,pending)==exact)
            recovered+=29
            panel.queue_free()
    assert(phases==48 and orders==28 and records==40 and recovered==116)
    print("PASS combat forecast public authority: 48 invalid phases, 28 invalid orders, 40 invalid actor/target records, 116 native recoveries, 4 legacy forecasts, no mutation")

func _assert_forecast_rejected(panel: Control, legal: Dictionary, legal_order: Dictionary,
        exact: Dictionary, invalid: Dictionary, bad_order: Dictionary) -> void:
    var state_before: Dictionary=invalid.duplicate(true)
    var order_before: Dictionary=bad_order.duplicate(true)
    panel.update_forecast(legal,legal_order)
    assert(panel.visible and not panel.exchange.text.is_empty())
    assert(not Preview.estimate(invalid,bad_order)["valid"])
    panel.update_forecast(invalid,bad_order)
    assert(not panel.visible and panel.title_text.text.is_empty())
    assert(panel.attacker.text.is_empty() and panel.defender.text.is_empty())
    assert(panel.exchange.text.is_empty() and panel.effects.text.is_empty() and panel.warning.text.is_empty())
    assert(panel.own_bar.value==0.0 and panel.enemy_bar.value==0.0)
    assert(invalid==state_before and bad_order==order_before)
    panel.update_forecast(legal,legal_order)
    assert(panel.visible and panel.own_bar.value==float(exact["attacker_after_min"]))
    assert(panel.enemy_bar.value==float(exact["defender_after"]))
    assert(Preview.estimate(legal,legal_order)==exact)


func _check_shared_attack_advisory(main:Control,exact:Dictionary)->void:
    var hud:Control=main.immersive_battle_hud
    var board:Control=main.board
    var pending:Dictionary=board.pending_order
    var snapshot:Dictionary=board.state.duplicate(true)
    var original:Dictionary=exact.duplicate(true)
    assert(Preview.valid_public_quote(exact))
    var expected:String="PV rival %d→%d · Aliado ≥%d" % [exact["defender_hp"],exact["defender_after"],exact["attacker_after_min"]]
    assert(hud.order_advisory.is_visible_in_tree() and hud.order_advisory.text==expected)
    assert(hud.order_advisory.tooltip_text.contains("Cobertura enemiga"))
    assert(hud.order_advisory.tooltip_text.contains(exact["counter_note"]))
    assert(main.compact_combat_preview.exchange.text==main.sidebar_combat_preview.exchange.text)
    var denied:int=0
    for mode in range(8):
        var bad:Dictionary=exact.duplicate(true)
        match mode:
            0: bad["valid"]="true"
            1: bad["attacker_id"]=""
            2: bad["defender_id"]="OTRO"
            3: bad["attacker_hp"]="10"
            4: bad["defender_after"]=-1
            5: bad["enemy_loss"]=bad["defender_hp"]+1
            6: bad["attacker_after_min"]=bad["attacker_hp"]+1
            7: bad["consumed"]=null
        var frozen:Dictionary=bad.duplicate(true)
        hud.bind_order_advisory(pending,{},bad)
        assert(not hud.order_advisory.visible and hud.order_advisory.text.is_empty())
        if mode!=2:
            assert(not Preview.valid_public_quote(bad))
            main.compact_combat_preview.bind_forecast(bad)
            assert(not main.compact_combat_preview.visible and main.compact_combat_preview.own_bar.value==0.0)
            main.compact_combat_preview.bind_forecast(exact)
            assert(main.compact_combat_preview.visible and main.compact_combat_preview.own_bar.value==float(exact["attacker_after_min"]))
        hud.bind_order_advisory(pending,{},exact)
        assert(hud.order_advisory.is_visible_in_tree() and hud.order_advisory.text==expected)
        assert(bad==frozen and exact==original and board.state==snapshot)
        denied+=1
    hud.bind_order_advisory(pending.duplicate(true),{},exact)
    assert(not hud.order_advisory.visible)
    hud.bind_order_advisory(pending,{},exact)
    assert(hud.order_advisory.text==expected)
    assert(denied==8 and is_same(board.pending_order,pending) and board.state==snapshot)
    print("PASS shared immersive combat advisory: 8 contradictory quotes and 1 stale order withheld, exact recovery, no mutation")

# The visible "OBJETIVO ELIMINADO" label must be backed by zero remaining
# HP. Native panels reject contradictory outcomes even if their individual
# numeric fields and the rest of the arithmetic remain valid.
func _check_outcome_consistency(map: Array) -> void:
    var panel:Control=PreviewPanel.new()
    root.add_child(panel)
    var denied:int=0
    var recovered:int=0
    var legal:int=0
    for side in [0,1]:
        for fog in [false,true]:
            for role in ["line","fpv"]:
                for lethal in [false,true]:
                    var own:Dictionary=Roles.make_unit("A",side,Vector2i(1,2),role)
                    var foe:Dictionary=Roles.make_unit("X",1-side,Vector2i(2,2),"line")
                    # Generate both actual surviving and defeated targets.
                    if lethal:
                        foe["hp"]=1
                    else:
                        foe["hp"]=100
                        own["attack"]=1
                    var state:Dictionary=Session.start([own,foe],map,side,fog)
                    var frozen:Dictionary=state.duplicate(true)
                    var order:Dictionary={"kind":"attack","unit_id":"A","target_id":"X","cell":Vector2i(2,2)}
                    var exact:Dictionary=Preview.estimate(state,order)
                    assert(Preview.valid_public_quote(exact) and exact["lethal"]==lethal and exact["consumed"]==(role=="fpv"))
                    panel.bind_forecast(exact)
                    assert(panel.visible and panel.exchange.text.contains("OBJETIVO ELIMINADO")==lethal)
                    legal+=1
                    var forged:Dictionary=exact.duplicate(true)
                    forged["lethal"]=not lethal
                    var before:Dictionary=forged.duplicate(true)
                    panel.bind_forecast(forged)
                    assert(not Preview.valid_public_quote(forged) and not panel.visible and panel.exchange.text.is_empty() and panel.enemy_bar.value==0.0)
                    assert(forged==before)
                    denied+=1
                    panel.bind_forecast(exact)
                    assert(panel.visible and panel.exchange.text.contains("OBJETIVO ELIMINADO")==lethal)
                    recovered+=1
                    if lethal or role=="fpv":
                        forged=exact.duplicate(true)
                        forged["counter_max"]=1
                        forged["attacker_after_min"]=0 if forged["consumed"] else forged["attacker_hp"]-1
                        before=forged.duplicate(true)
                        panel.bind_forecast(forged)
                        assert(not Preview.valid_public_quote(forged) and not panel.visible and panel.warning.text.is_empty())
                        assert(forged==before)
                        denied+=1
                        panel.bind_forecast(exact)
                        assert(panel.visible and panel.enemy_bar.value==float(exact["defender_after"]))
                        recovered+=1
                    assert(state==frozen and Preview.estimate(state,order)==exact)
    assert(legal==16 and denied==28 and recovered==28)
    panel.queue_free()
    print("PASS combat outcome consistency: 16 real forecasts, 28 contradictory outcomes denied, 28 native recoveries, immutable states")

# Frozen prior forecast from 58378c05, with its independent observation.
static func _legacy_estimate(state: Dictionary, pending: Dictionary) -> Dictionary:
    var none: Dictionary = {"valid":false,"reason":"Sin ataque preparado"}
    if not pending.get("kind") is String or pending["kind"] != "attack" or not pending.get("unit_id") is String or not pending.get("target_id") is String:
        return none
    var attacker_id: String = pending["unit_id"]
    var defender_id: String = pending["target_id"]
    var cell: Variant = pending.get("cell")
    if attacker_id.is_empty() or defender_id.is_empty() or attacker_id == defender_id or not cell is Vector2i:
        return none
    if not state.get("faction") is int or state["faction"] not in [0,1] or not state.get("winner") is int or state["winner"] != -1 or not state.get("units") is Array or not state.get("terrain") is Array:
        return none
    var faction: int = state["faction"]
    var own: Dictionary = {}
    for unit in state["units"]:
        if Preview._public_actor(unit,attacker_id,faction):
            own = unit
            break
    if own.is_empty():
        return none
    # Check only the projected roster for the target. Do not distinguish
    # unseen enemies from nonexistent or malformed targets in the response.
    var observed: Dictionary = Visibility.observed_state(state,faction)
    var opponent: Dictionary = {}
    for enemy in observed.get("units",[]):
        if Preview._public_actor(enemy,defender_id,1-faction) and enemy["pos"] == cell:
            opponent = enemy
            break
    var unavailable: Dictionary = {"valid":false,"reason":"Objetivo fuera de alcance. Cancela la orden."}
    if opponent.is_empty():
        return unavailable
    var entry: Dictionary = Hints.attack_options(state,attacker_id,cell).get(defender_id,{})
    if entry.is_empty():
        return unavailable
    var dealt: int = maxi(0,int(entry.get("damage",0)))
    var possible_counter: int = maxi(0,int(entry.get("counter_damage",0)))
    var own_hp: int = maxi(0,int(own.get("hp",0)))
    var enemy_hp: int = maxi(0,int(opponent.get("hp",0)))
    var own_role: String = str(own.get("role",""))
    var is_consumable: bool = own_role in BattleActions.ONE_WAY_ROLES
    var enemy_role: String = str(opponent.get("role",""))
    var attack_bonus: int = int(entry.get("terrain_attack_bonus",0))
    var defender_cover: int = int(entry.get("terrain_defense_cover",0))
    var flank: bool = bool(entry.get("flanked",false))
    var notes: Array[String] = []
    if Domains.domain(own) == Domains.GROUND and Domains.domain(opponent) == Domains.GROUND:
        var own_ground: String = Terrain.tile_at(state["terrain"],own["pos"])
        var enemy_ground: String = Terrain.tile_at(state["terrain"],opponent["pos"])
        var height_advantage: int = Terrain.height_of(own_ground) - Terrain.height_of(enemy_ground)
        if height_advantage > 0:
            notes.append("Ataque desde altura: +1")
        elif height_advantage < 0:
            notes.append("Ataque cuesta arriba: -1")
    if attack_bonus != 0:
        notes.append("Posición: ataque %+d" % attack_bonus)
    if defender_cover > 0:
        notes.append("Cobertura enemiga: +%d" % defender_cover)
    if flank:
        notes.append("Flanqueo activo")
    if notes.is_empty():
        notes.append("Sin modificadores de terreno")
    if is_consumable:
        notes.append("Munición de un solo uso: el atacante se consume al impactar")
    return {
        "valid":true,
        "attacker":Roles.label(own_role),"defender":Roles.label(enemy_role),
        "attacker_id":attacker_id,"defender_id":defender_id,
        "attacker_hp":own_hp,"defender_hp":enemy_hp,
        "enemy_loss":mini(enemy_hp,dealt),
        "counter_max":mini(own_hp,possible_counter),
        "attacker_after_min":0 if is_consumable else maxi(0,own_hp-possible_counter),
        "consumed":is_consumable,
        "defender_after":maxi(0,enemy_hp-dealt),
        "lethal":bool(entry.get("defeated",false)),
        "explanation":"  ·  ".join(notes),
        "counter_note":"Respuesta enemiga MAXIMA estimada. La municion y reaccion rival no son visibles."
    }

func _check_shared_attack_observation() -> void:
    var exact_count:int=0
    var masked_count:int=0
    var invalid_count:int=0
    var pairs:int=0
    for dims in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        var terrain:Array=[]
        for y in range(dims.y):
            var row:Array=[]
            for x in range(dims.x):
                row.append("forest" if (x+y)%7==0 else "plain")
            terrain.append(row)
        for side in [0,1]:
            for fog in [false,true]:
                for role in ["line","fpv"]:
                    var own:Dictionary=Roles.make_unit("A",side,Vector2i(3,3),role)
                    var foe:Dictionary=Roles.make_unit("X",1-side,Vector2i(4,3),"line")
                    var remote:Dictionary=Roles.make_unit("REMOTE",1-side,Vector2i(dims.x-1,dims.y-1),"tank")
                    var army:Array=[own,foe,remote]
                    for i in range(6):
                        army.append(Roles.make_unit("SUPPORT%d"%i,side,Vector2i(i+1,0),"line"))
                    var state:Dictionary=Session.start(army,terrain,side,fog)
                    var frozen:Dictionary=state.duplicate(true)
                    var order:Dictionary={"kind":"attack","unit_id":"A","target_id":"X","cell":Vector2i(4,3)}
                    var expected:Dictionary=_legacy_estimate(state,order)
                    assert(expected["valid"] and Preview.estimate(state,order)==expected)
                    var quote:Dictionary=Hints.attack_options_with_public_targets(state,"A",order["cell"])
                    assert(quote["options"]==Hints.attack_options(state,"A",order["cell"]) and quote["targets"].size()==1)
                    var target:Dictionary=quote["targets"]["X"]
                    assert(target.size()==6 and target["id"]=="X" and target["hp"]==foe["hp"] and target["pos"]==foe["pos"] and target["role"]=="line")
                    for field in ["ammo","fuel","acted","moved","reacted","supply_used","attack","defense"]:
                        assert(not target.has(field))
                    target["hp"]=9999
                    assert(state==frozen and Preview.estimate(state,order)==expected)
                    exact_count+=1
                    for patch in [{"ammo":"PRIVATE","fuel":{}},{"reacted":true,"moved":false}]:
                        var masked:Dictionary=state.duplicate(true)
                        masked["units"][1].merge(patch,true)
                        var before:Dictionary=masked.duplicate(true)
                        assert(Preview.estimate(masked,order)==expected and _legacy_estimate(masked,order)==expected and masked==before)
                        masked_count+=1
                    for target_order in [{"target_id":"MISSING"},{"target_id":"REMOTE","cell":remote["pos"]},{"cell":Vector2i(-1,-1)}]:
                        var invalid:Dictionary=order.duplicate(true)
                        invalid.merge(target_order,true)
                        var before:Dictionary=invalid.duplicate(true)
                        var result:Dictionary=Preview.estimate(state,invalid)
                        assert(not result["valid"] and result==_legacy_estimate(state,invalid) and invalid==before)
                        invalid_count+=1
                    var old_us:int=0
                    var new_us:int=0
                    for arm in [0,1,1,0]:
                        var start:int=Time.get_ticks_usec()
                        var result:Dictionary=_legacy_estimate(state,order) if arm==0 else Preview.estimate(state,order)
                        var elapsed:int=Time.get_ticks_usec()-start
                        assert(result==expected)
                        if arm==0:
                            old_us+=elapsed
                        else:
                            new_us+=elapsed
                    print("SHARED_ATTACK_OBSERVATION_AB "+JSON.stringify({"map":str(dims),"side":side,"fog":fog,"role":role,"old_us":old_us/2.0,"new_us":new_us/2.0}))
                    pairs+=1
                    assert(state==frozen)
    assert(exact_count==24 and masked_count==48 and invalid_count==72 and pairs==24)
    print("PASS shared attack observation: 24 exact forecasts, 48 private field projections, 72 invalid orders, 24 paired samples, detached identities")
