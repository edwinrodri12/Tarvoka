extends SceneTree

# Exercise the buttons on the real standalone inspector. The Pages overlay
# has separate naval playback owners, covered by test_sfx_shared_naval_studio.
const Models := preload("res://scripts/ui/UnitModels3D.gd")
var studio: Control
var failures := 0

func _initialize() -> void:
    call_deferred("_run")

func _check(valid: bool, label: String) -> void:
    if not valid:
        push_error("Native inspection: " + label)
        failures += 1

func _select(role: String) -> Dictionary:
    var picker: OptionButton = studio.role_picker
    picker.select(Models.ROLES.find(role))
    picker.item_selected.emit(picker.selected)
    var result := {}
    var entries: Array = studio._studio_animation_specs(role)
    var buttons: Array = studio.studio_animation_inventory.find_children("*","Button",true,false)
    for entry in entries:
        if entry.has("action"):
            result[entry.action] = buttons[result.size()]
    _check(studio._role==role and result.size()==buttons.size(),role+" catalog")
    return result

func _run() -> void:
    studio = load("res://scenes/UnitArtStudioWeb.tscn").instantiate()
    root.add_child(studio)
    await process_frame
    var stale: Button
    for role in ["patrol","destroyer"]:
        var buttons := _select(role)
        var art: Node3D = studio.model_root
        var patrol: bool = role=="patrol"
        var key := "patrol_damage" if patrol else "destroyer_damage_stage"
        var wake: Node3D = art.get_node("EstelaPatrulla" if patrol else "EstelaEspuma").get_child(0)
        var flash: Node3D = art.get_node("ModuloVisualPatrulla/DestelloVisual" if patrol else "TorretaNavalPivot/CanonNavalPivot/DestelloVisual")
        var impact: Node3D = art.get_node("DanoPatrulla/ImpactoVisualPatrulla" if patrol else "DanoNavalVisual/ImpactoBreve")
        if is_instance_valid(stale):
            stale.pressed.emit()
            _check(art.get_meta(key)==0,role+" ignores detached controls")
        for action in ["ship_move","ship_attack","ship_hit"]:
            buttons[action].pressed.emit()
            var tween: Tween = studio._ship_preview_tween
            _check(tween!=null,role+" "+action)
            if tween==null:
                continue
            tween.pause()
            tween.custom_step(0.125)
            _check(wake.visible==(action=="ship_move") and flash.visible==(action=="ship_attack") and impact.visible==(action=="ship_hit"),role+" visible pose "+action)
            buttons.stop.pressed.emit()
            _check(not wake.visible and not flash.visible and not impact.visible and studio._studio_preview_loops.is_empty(),role+" restores pose and loop")
        for stage in range(1,4):
            buttons["ship_d"+str(stage)].pressed.emit()
            _check(art.get_meta(key)==stage,role+" damage "+str(stage))
        buttons.ship_sink.pressed.emit()
        var descent: Tween = studio._ship_preview_tween
        _check(descent!=null and art.get_meta(key)==4,role+" synchronous start")
        if descent!=null:
            var hull := art.get_node("CascoNaval") as Node3D
            var before := hull.transform
            descent.pause()
            descent.custom_step(1.0)
            _check(not hull.transform.is_equal_approx(before),role+" descent")
            buttons.stop.pressed.emit()
            buttons.ship_move.pressed.emit()
            _check(studio._ship_preview_tween==null and art.get_meta(key)==4,role+" no animation after sinking")
            buttons.ship_d0.pressed.emit()
            _check(art.get_meta(key)==0 and hull.transform.is_equal_approx(before),role+" repair")
        stale = buttons.ship_sink
        buttons.ship_move.pressed.emit()
    var g13 := _select("mobile_aa")
    _check(studio._ship_preview_tween==null,"switch retires naval action")
    for action in ["move","g13_scan","g13_aim_legacy","g13_aim_air","g13_aim_ground","g13_attack_air","g13_attack_ground"]:
        g13[action].pressed.emit()
        var pose: String = "aim" if action=="g13_aim_legacy" else action.trim_prefix("g13_")
        _check(studio.model_root.get_meta("tarvoka_g13_v1_pose")==pose and studio._g13_v4_tween!=null,action)
    g13.stop.pressed.emit()
    _check(studio._g13_v4_tween==null and studio.model_root.get_meta("tarvoka_g13_v1_pose")=="idle","G13 stopped")
    var first: Node3D = studio.model_root
    studio.faction_picker.item_selected.emit(3)
    _check(studio._role=="mobile_aa" and studio._faction==3 and studio.model_root!=first,"G13 faction rebuild preserves role")
    g13.g13_scan.pressed.emit()
    studio._studio_jump_category(1)
    _check(studio._g13_v4_tween==null,"category change clears playback")
    studio.queue_free()
    await process_frame
    if not failures:
        print("PASS native inspection: G13 live role, M01 and M05 timed poses, descent, recovery, interruption and stale controls")
    quit(int(failures>0))
