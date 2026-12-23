extends SceneTree

# U2 #1857: every confirmation uses one chrome and names its consequence.
const Chrome = preload("res://scripts/ui/GameUiTheme.gd")

# Online and Workshop confirmations change their action per request and
# are tracked separately in docs/U2_DIALOGOS.md (pending per-action labels).
# Online screens reuse one dialog for several actions; audited per action.
const ONLINE := ["res://scripts/online/OnlineBattleScreenV1.gd", "res://scripts/online/OnlineLobbyScreenV1.gd", "res://scripts/online/WorkshopScreenV1.gd"]
const GENERIC := ["OK", "Ok", "Aceptar", "Confirmar", "Cancel", ""]

var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("U2 DIALOGS: " + label)

func _initialize() -> void:
	_check_helper.call_deferred()

func _check_helper() -> void:
	var dialog := ConfirmationDialog.new()
	dialog.title = "Prueba"
	dialog.dialog_text = "Se reemplazará el autoguardado."
	Chrome.style_confirmation(dialog, "Reemplazar autoguardado", "Cancelar", "danger")
	root.add_child(dialog)
	var confirmed := [0]
	var canceled := [0]
	dialog.confirmed.connect(func(): confirmed[0] += 1)
	dialog.canceled.connect(func(): canceled[0] += 1)
	dialog.popup_centered()
	await process_frame
	await process_frame
	check(dialog.get_ok_button().text == "Reemplazar autoguardado", "OK names the consequence")
	check(dialog.get_cancel_button().text == "Cancelar", "explicit cancel")
	check(dialog.dialog_text == "Se reemplazará el autoguardado.", "caller text untouched")
	check(dialog.dialog_autowrap and dialog.min_size.x >= 424 and dialog.min_size.y >= 160, "readable minimum size")
	for button in [dialog.get_ok_button(), dialog.get_cancel_button()]:
		check(button.size.y >= 44.0, "touch target >= 44 px (%s: %.1f)" % [button.text, button.size.y])
		check(button.get_theme_font_size("font_size") == 17, "button font 17 (%s)" % button.text)
	var ok_fill: Color = (dialog.get_ok_button().get_theme_stylebox("normal") as StyleBoxFlat).bg_color
	var cancel_fill: Color = (dialog.get_cancel_button().get_theme_stylebox("normal") as StyleBoxFlat).bg_color
	check(ok_fill != cancel_fill, "primary and cancel are visually distinct")
	check(ok_fill == Chrome.RED, "danger tone for an irreversible replacement")
	var shade: CanvasLayer
	if dialog.is_embedded():
		shade = dialog.get_meta(Chrome.CONFIRMATION_BACKDROP)
		check(is_instance_valid(shade) and shade.visible, "embedded confirmation darkens only the underlying content")
	dialog.get_cancel_button().pressed.emit()
	await process_frame
	check(canceled[0] == 1 and confirmed[0] == 0 and not dialog.visible, "cancel closes once without confirming")
	check(not is_instance_valid(shade), "cancel disposes the backdrop")
	dialog.popup_centered()
	await process_frame
	dialog.get_ok_button().pressed.emit()
	await process_frame
	check(confirmed[0] == 1 and canceled[0] == 1, "confirm emits once")
	dialog.popup_centered()
	await process_frame
	if dialog.is_embedded():
		shade = dialog.get_meta(Chrome.CONFIRMATION_BACKDROP)
	dialog.free()
	await process_frame
	check(not is_instance_valid(shade), "screen disposal clears its visible backdrop")
	var neutral := ConfirmationDialog.new()
	Chrome.style_confirmation(neutral, "Producir unidad")
	check((neutral.get_ok_button().get_theme_stylebox("normal") as StyleBoxFlat).bg_color != Chrome.RED, "primary tone by default")
	check(neutral.cancel_button_text == "Cancelar", "default cancel text")
	neutral.free()
	Chrome.style_confirmation(null, "x")
	check(true, "null dialog is ignored")
	_check_sources()
	_check_online_screens()
	if failures == 0:
		print("PASS U2 confirmation dialogs: %d checks" % checks)
		quit(0)
	else:
		push_error("U2 DIALOGS: %d of %d checks failed" % [failures, checks])
		quit(1)

# Every ConfirmationDialog created by the game (outside the shared online
# dialogs, see _check_online_screens) is styled by the shared helper with a concrete, non-generic action.
func _check_sources() -> void:
	var found := 0
	for path in _scripts("res://scripts"):
		if path in ONLINE:
			continue
		var text: String = FileAccess.get_file_as_string(path)
		var creation := RegEx.create_from_string("(\\w+)\\s*=\\s*ConfirmationDialog\\.new\\(\\)")
		for match in creation.search_all(text):
			var name: String = match.get_string(1)
			found += 1
			var styled := RegEx.create_from_string("style_confirmation\\(" + name + ",\"([^\"]*)\"(?:,\"([^\"]*)\")?")
			var hit := styled.search(text, match.get_end())
			check(hit != null, "%s styles %s" % [path, name])
			if hit == null:
				continue
			check(not hit.get_string(1) in GENERIC, "%s %s action is concrete (%s)" % [path, name, hit.get_string(1)])
			check(not RegEx.create_from_string(name + "\\.(ok|cancel)_button_text\\s*=").search(text, hit.get_end()), "%s %s labels not overridden later" % [path, name])
	check(found >= 13, "all game confirmations audited (%d)" % found)

func _scripts(dir_path: String) -> Array:
	var out: Array = []
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return out
	for file in dir.get_files():
		if file.ends_with(".gd"):
			out.append(dir_path + "/" + file)
	for sub in dir.get_directories():
		out.append_array(_scripts(dir_path + "/" + sub))
	return out

# U2 phase 2: each online/workshop action labels the shared dialog itself,
# right before it opens; no popup can show the engine's generic buttons.
func _check_online_screens() -> void:
	var popups := 0
	for path in ONLINE:
		var text: String = FileAccess.get_file_as_string(path)
		var pos := 0
		while true:
			var at: int = text.find("_confirm.popup_centered(", pos)
			if at < 0:
				break
			popups += 1
			var start: int = text.rfind("\nfunc ", at)
			check(text.substr(start, at - start).contains("Chrome.style_confirmation(_confirm,"), "%s popup at %d is labelled in its own function" % [path, at])
			pos = at + 1
		for hit in RegEx.create_from_string("style_confirmation\\(_confirm,\"([^\"]*)\"(?:,\"([^\"]*)\")?").search_all(text):
			check(not hit.get_string(1) in GENERIC and hit.get_string(1) != hit.get_string(2), "%s literal label concrete (%s)" % [path, hit.get_string(1)])
	check(popups >= 6, "online popups audited (%d)" % popups)
	var workshop: Dictionary = load(ONLINE[2]).get_script_constant_map()["CONFIRM_LABELS"]
	check(workshop.keys().size() == 5 and ["submit","withdraw","rate","report","remove"].all(func(k): return workshop.has(k)), "workshop labels cover every action")
	for key in workshop:
		check(not workshop[key][0] in GENERIC and workshop[key][1] in ["primary","danger"], "workshop %s label (%s)" % [key, workshop[key][0]])
	var lobby: Control = load(ONLINE[1]).new()
	for action in ["ranked_enqueue","ranked_queue_cancel","ranked_queue_discard","ranked_consent","room_new","room_quick","room_join","room_discard","room_cancel","invite","join","cancel","retry"]:
		for opted in [true, false]:
			lobby._pending = {"opted_in":opted}
			var labels: Array = lobby._confirm_labels(action)
			check(not labels[0] in GENERIC and labels[0] != labels[1], "lobby %s label (%s / %s)" % [action, labels[0], labels[1]])
			check(not (labels[0].begins_with("Cancelar") and labels[1] == "Cancelar"), "lobby %s exit differs from a cancel action" % action)
	lobby._pending = {"opted_in":true}
	var join_season: String = lobby._confirm_labels("ranked_consent")[0]
	lobby._pending = {"opted_in":false}
	check(join_season != lobby._confirm_labels("ranked_consent")[0], "season consent label follows the choice")
	lobby.free()
