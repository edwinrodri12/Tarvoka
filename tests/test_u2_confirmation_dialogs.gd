extends SceneTree

# U2 #1857: every confirmation uses one chrome and names its consequence.
const Chrome = preload("res://scripts/ui/GameUiTheme.gd")

# Online and Workshop confirmations change their action per request and
# are tracked separately in docs/U2_DIALOGOS.md (pending per-action labels).
const PENDING := ["res://scripts/online/OnlineBattleScreenV1.gd", "res://scripts/online/OnlineLobbyScreenV1.gd", "res://scripts/online/WorkshopScreenV1.gd"]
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
	dialog.get_cancel_button().pressed.emit()
	await process_frame
	check(canceled[0] == 1 and confirmed[0] == 0 and not dialog.visible, "cancel closes once without confirming")
	dialog.popup_centered()
	await process_frame
	dialog.get_ok_button().pressed.emit()
	await process_frame
	check(confirmed[0] == 1 and canceled[0] == 1, "confirm emits once")
	dialog.free()
	var neutral := ConfirmationDialog.new()
	Chrome.style_confirmation(neutral, "Producir unidad")
	check((neutral.get_ok_button().get_theme_stylebox("normal") as StyleBoxFlat).bg_color != Chrome.RED, "primary tone by default")
	check(neutral.cancel_button_text == "Cancelar", "default cancel text")
	neutral.free()
	Chrome.style_confirmation(null, "x")
	check(true, "null dialog is ignored")
	_check_sources()
	if failures == 0:
		print("PASS U2 confirmation dialogs: %d checks" % checks)
		quit(0)
	else:
		push_error("U2 DIALOGS: %d of %d checks failed" % [failures, checks])
		quit(1)

# Every ConfirmationDialog created by the game (outside the tracked online
# screens) is styled by the shared helper with a concrete, non-generic action.
func _check_sources() -> void:
	var found := 0
	for path in _scripts("res://scripts"):
		if path in PENDING:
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
