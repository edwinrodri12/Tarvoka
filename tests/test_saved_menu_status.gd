extends SceneTree

const Menu = preload("res://scripts/ui/SavedMatchesMenu.gd")
const Storage = preload("res://tests/qa_isolated_user_data.gd")
const Store = preload("res://scripts/core/SaveStore.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
var failures := 0

func _initialize() -> void:
    call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
    if not ok:
        failures += 1
        push_error("SAVE MENU: "+detail)

func _write(path: String, bytes: PackedByteArray) -> bool:
    var file := FileAccess.open(path,FileAccess.WRITE)
    if file == null:
        return false
    file.store_buffer(bytes)
    var ok: bool = file.get_error()==OK
    file.close()
    return ok

func _run() -> void:
    if not Storage.begin("save_menu_status"):
        quit(1)
        return
    var menu := Menu.new()
    root.add_child(menu)
    menu.show()
    menu.reflow_for_size(Vector2(915,412))
    menu.refresh_slots()
    var requested: Array[String] = []
    menu.load_requested.connect(func(path: String): requested.append(path))
    _check(menu.slot_statuses["auto"].text=="SIN PARTIDA","empty auto slot")
    _check(menu.slot_buttons["auto"].disabled,"empty slot cannot load")

    var invalid := "invalid snapshot".to_utf8_buffer()
    _check(_write(Menu.AUTO_PATH,invalid),"write isolated malformed fixture")
    var state: Dictionary = Session.start(Roles.experimental_armies(true),Scenarios.terrain(0))
    _check(Store.save(state,Menu.MANUAL_PATH),"write valid manual fixture")
    var valid: PackedByteArray = FileAccess.get_file_as_bytes(Menu.MANUAL_PATH)
    _check(not valid.is_empty(),"manual bytes")
    menu.refresh_slots()
    _check(menu.slot_statuses["auto"].text=="NO VÁLIDO" and menu.slot_buttons["auto"].disabled,"invalid distinct from empty")
    _check(menu.slot_statuses["manual"].text=="DISPONIBLE" and not menu.slot_buttons["manual"].disabled,"other slot remains available")
    _check(menu.status_label.visible,"failure visible in compact layout")
    _check(FileAccess.get_file_as_bytes(Menu.AUTO_PATH)==invalid,"invalid file preserved")

    _check(_write(Menu.AUTO_PATH+".bak",valid),"create valid isolated backup")
    menu.refresh_slots()
    _check(menu.slot_statuses["auto"].text=="RECUPERADO" and not menu.slot_buttons["auto"].disabled,"validated backup available")
    menu.slot_buttons["auto"].pressed.emit()
    _check(menu.confirmation_panel.visible and menu.confirmation_label.text.contains("copia válida"),"backup explicitly disclosed")
    _check(menu.cancel_load_button.has_focus(),"cancel receives default focus")
    menu.confirm_load_button.grab_focus()
    menu.reflow_for_size(Vector2(780,360))
    _check(menu.confirm_load_button.has_focus(),"reflow does not steal confirmation focus")
    menu.cancel_load_button.pressed.emit()
    _check(not menu.confirmation_panel.visible and menu.status_label.visible and requested.is_empty(),"cancel remains visible and read-only")
    _check(menu.slot_buttons["auto"].has_focus(),"cancel restores slot focus")
    menu.slot_buttons["auto"].pressed.emit()
    _check(_write(Menu.AUTO_PATH,valid),"external repair of selected file")
    menu.confirm_load_button.pressed.emit()
    _check(requested.is_empty() and menu.status_label.visible and menu.status_label.text.contains("cambió"),"changed recovery status requires renewed consent")
    _check(menu.slot_statuses["auto"].text=="DISPONIBLE","refreshed authority")
    menu.slot_buttons["auto"].pressed.emit()
    menu.confirm_load_button.pressed.emit()
    _check(requested==[Menu.AUTO_PATH],"unchanged validated report emits exactly one request")
    _check(FileAccess.get_file_as_bytes(Menu.AUTO_PATH)==valid and FileAccess.get_file_as_bytes(Menu.AUTO_PATH+".bak")==valid,"preview never writes")
    menu.queue_free()
    await process_frame
    _check(Storage.finish([Menu.AUTO_PATH,Menu.MANUAL_PATH]),"isolated profile cleanup")
    if failures==0:
        print("PASS saved menu: empty, invalid, recovery, compact feedback, safe focus, stale consent and read-only previews")
    quit(int(failures>0))
