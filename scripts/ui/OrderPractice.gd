extends VBoxContainer

# Every lesson owns a disposable real TouchBoard and BattleSession.
# No AI, no save paths, no live session, and no changes to game rules.
const Board = preload("res://scripts/ui/PracticeTouchBoard.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Hints = preload("res://scripts/core/TacticalHints.gd")
const Vision = preload("res://scripts/core/Visibility.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Transport = preload("res://scripts/core/CampaignTransport.gd")
const Field = preload("res://scripts/core/CampaignGroundField.gd")
const Electronics = preload("res://scripts/core/CampaignContractsMission.gd")
const Chrome = preload("res://scripts/ui/GameUiTheme.gd")
const BRIDGES := 2
const LESSONS := ["Movimiento","Combate y contraataque","Niebla de guerra","Captura e ingresos","Producción","Suministros y combustible","Transporte de campaña","Habilidades de apoyo"]
enum { MOVE, COMBAT, FOG, CAPTURE, PRODUCTION, SUPPLY, CARGO, ELECTRONIC }
const CAPTURE_CITY := Vector2i(3, 4)
const CARRIER_TARGET := Vector2i(4,2)
const LANDING_TARGET := Vector2i(5,2)

var board: Board
var progress: Label
var heading: Label
var instruction: Label
var confirm: Button
var cancel: Button
var reset: Button
var special: Button
var next_lesson: Button
var previous_lesson: Button
var completed := false
var lesson := MOVE
var outcome := ""
var highest_unlocked := MOVE
var cargo: Array = []
var electronic_state: Dictionary = {}
var electronic_board_baseline: Dictionary = {}
var coordinate_toggle: CheckButton
var coordinate_panel: VBoxContainer
var column_picker: OptionButton
var row_picker: OptionButton
var coordinate_info: Label
var coordinate_action: Button
var action_feedback: Label

func _ready() -> void:
    add_theme_constant_override("separation",10)
    progress = _text(14,Chrome.GOLD)
    heading = _text(18,Chrome.GOLD)
    instruction = _text(16,Chrome.TEXT)
    action_feedback = _text(14,Chrome.TEXT)
    confirm = _action("CONFIRMAR ORDEN",_confirm,"primary")
    cancel = _action("CANCELAR ORDEN",_cancel)
    special = _action("",_special,"primary")
    next_lesson = _action("SIGUIENTE LECCIÓN",_advance,"primary")
    previous_lesson = _action("LECCIÓN ANTERIOR",_previous)
    reset = _action("REINICIAR PRÁCTICA",_reset)
    _build_coordinate_controls()

func _text(points: int, tint: Color) -> Label:
    var label := Label.new()
    label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    label.add_theme_font_size_override("font_size",points)
    label.add_theme_color_override("font_color",tint)
    add_child(label)
    return label

func _action(title: String, callback: Callable, style := "secondary") -> Button:
    var button := Button.new()
    button.text = title
    button.custom_minimum_size.y = 48
    Chrome.emphasize(button,style)
    button.pressed.connect(callback)
    add_child(button)
    return button

# Optional text-and-button input for small screens, keyboard or switch
# navigation. It uses exactly the same cell authority as a physical tap.
func _build_coordinate_controls() -> void:
    coordinate_toggle = CheckButton.new()
    coordinate_toggle.text = "CONTROL POR CASILLAS"
    coordinate_toggle.custom_minimum_size.y = 48
    coordinate_toggle.toggled.connect(_coordinate_visibility)
    add_child(coordinate_toggle)
    coordinate_panel = VBoxContainer.new()
    coordinate_panel.add_theme_constant_override("separation",6)
    add_child(coordinate_panel)
    var axes := HBoxContainer.new()
    axes.add_theme_constant_override("separation",8)
    coordinate_panel.add_child(axes)
    column_picker = _coordinate_picker(axes,"Columna",10)
    row_picker = _coordinate_picker(axes,"Fila",8)
    coordinate_info = Label.new()
    coordinate_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    coordinate_info.add_theme_font_size_override("font_size",16)
    coordinate_info.add_theme_color_override("font_color",Chrome.TEXT)
    coordinate_panel.add_child(coordinate_info)
    coordinate_action = Button.new()
    coordinate_action.text = "TOCAR CASILLA"
    coordinate_action.custom_minimum_size.y = 48
    Chrome.emphasize(coordinate_action,"secondary")
    coordinate_action.pressed.connect(_tap_coordinate)
    coordinate_panel.add_child(coordinate_action)
    coordinate_panel.hide()

func _coordinate_picker(parent: HBoxContainer, title: String, count: int) -> OptionButton:
    var group := VBoxContainer.new()
    group.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    parent.add_child(group)
    var label := Label.new()
    label.text = title
    group.add_child(label)
    var picker := OptionButton.new()
    picker.tooltip_text = title
    picker.custom_minimum_size.y = 48
    for i in range(count):
        picker.add_item(str(i+1),i)
    picker.select(0)
    picker.item_selected.connect(func(_index: int): _refresh_coordinate())
    group.add_child(picker)
    return picker

func _coordinate_visibility(enabled: bool) -> void:
    coordinate_panel.visible = enabled
    _refresh_coordinate()

func _coordinate_cell() -> Vector2i:
    return Vector2i(column_picker.selected,row_picker.selected)

func _refresh_coordinate() -> void:
    if not is_instance_valid(board) or not is_instance_valid(coordinate_panel):
        return
    coordinate_action.disabled = completed
    if not coordinate_panel.visible:
        return
    var cell: Vector2i = _coordinate_cell()
    var dims: Vector2i = board.map_dimensions()
    coordinate_info.text = "Columna %d · fila %d" % [cell.x+1,cell.y+1]
    if cell.x < 0 or cell.y < 0 or cell.x >= dims.x or cell.y >= dims.y:
        coordinate_action.disabled = true
        return
    var viewer: int = board.presentation_viewer()
    var fog: bool = Vision.enabled(board.state)
    var sight: Dictionary = Vision.sight_snapshot(board.state,viewer) if fog else {}
    var visible: bool = not fog or sight.get("visible",{}).has(cell)
    var explored: bool = not fog or sight.get("explored",{}).has(cell)
    if not visible and not explored:
        coordinate_info.text += " · Sin explorar"
        return
    var terrain: String = str(board.state["terrain"][cell.y][cell.x])
    var terrain_names := {"plain":"Llanura","road":"Camino","forest":"Bosque","mountain":"Montaña","water":"Agua"}
    coordinate_info.text += " · " + str(terrain_names.get(terrain,terrain))
    if not visible:
        coordinate_info.text += " · Fuera de visión actual"
        return
    for unit in board.state.get("units",[]):
        if unit.get("pos") != cell or int(unit.get("hp",0)) <= 0:
            continue
        var friendly: bool = int(unit.get("faction",-1)) == viewer
        if fog and not friendly and not Vision.is_unit_visible(board.state,viewer,str(unit["id"])):
            continue
        coordinate_info.text += "\n%s %s · %s" % ["Aliado" if friendly else "Rival",str(unit["id"]),Roles.label(str(unit["role"])) if unit.has("role") else "Unidad"]
    # Only currently visible ownership, no private treasury or unit fields.
    for site in board.state.get("economy",{}).get("sites",[]):
        if site.get("pos") != cell:
            continue
        var owner: int = int(site.get("owner",-1))
        var ownership := "Neutral" if owner == -1 else ("Aliada" if owner == viewer else "Rival")
        var site_names: Dictionary = preload("res://scripts/ui/SiteNames.gd").NAMES
        coordinate_info.text += "\n%s · %s" % [str(site_names.get(str(site["kind"]),"Instalación")),ownership]
    # Public movement and attack hints only. Never enumerate hidden actors.
    var hints: Dictionary = board.legal_action_hints()
    if hints.get("moves",{}).has(cell):
        coordinate_info.text += "\nDestino válido · coste %d" % int(hints["moves"][cell])
    if hints.get("attacks",{}).has(cell):
        coordinate_info.text += "\nObjetivo en alcance"
    if board.campaign_markers.has(cell):
        coordinate_info.text += "\nMarca de la práctica"

func _tap_coordinate() -> void:
    if not is_instance_valid(board) or completed or coordinate_action.disabled or not coordinate_panel.visible:
        return
    board.tap_tactical_cell(_coordinate_cell())
    _refresh()

func start(parent: Control, low_power: bool) -> void:
    if is_instance_valid(board):
        return
    board = Board.new()
    board.name = "TableroDePractica"
    board.ai_enabled = false
    board.autosave_enabled = false
    board.require_order_confirmation = true
    board.clip_contents = true
    board.custom_minimum_size.y = 384
    parent.add_child(board)
    board.set_battery_saver(low_power)
    board.gui_input.connect(_on_input)
    board.ground_tapped.connect(_refresh)
    board.tactical_action_committed.connect(_on_commit)
    lesson = MOVE
    highest_unlocked = MOVE
    coordinate_toggle.set_pressed_no_signal(false)
    coordinate_panel.hide()
    _reset()

func stop() -> void:
    if is_instance_valid(board):
        board.hide()
        board.queue_free()
        board = null
    cargo.clear()
    electronic_state.clear()
    electronic_board_baseline.clear()

func _fixture() -> void:
    cargo.clear()
    electronic_state.clear()
    electronic_board_baseline.clear()
    board.fixed_support_id = ""
    board.new_game(BRIDGES if lesson == MOVE else 0)
    board.clear_show()
    board.message = "Selecciona una unidad o instalación según la lección."
    if lesson == MOVE:
        return
    var terrain: Array = board.state["terrain"]
    var army: Array = []
    match lesson:
        COMBAT:
            army = [Roles.make_unit("A",0,Vector2i(1,2),"tank"),
                Roles.make_unit("X",1,Vector2i(3,2),"tank")]
            board.state = Session.start(army,terrain,0,false,false,true,true)
        FOG:
            army = [
                {"id":"A","faction":0,"hp":10,"pos":Vector2i(1,2),"move_points":3,"attack":5,"defense":0,"cover":0,"acted":false},
                {"id":"X","faction":1,"hp":10,"pos":Vector2i(5,2),"move_points":2,"attack":4,"defense":0,"cover":0,"acted":false}]
            board.state = Session.start(army,terrain,0,true)
        CAPTURE:
            army = [Roles.make_unit("A",0,Vector2i(2,4),"line"),
                Roles.make_unit("X",1,Vector2i(8,3),"line")]
            board.state = Session.start(army,terrain,0,false,false,true)
            board.campaign_markers = [Vector2i(3,4)]
        PRODUCTION:
            army = [Roles.make_unit("A",0,Vector2i(1,2),"line"),
                Roles.make_unit("X",1,Vector2i(8,3),"line")]
            board.state = Session.start(army,terrain,0,false,false,true)
            board.campaign_markers = [Vector2i(0,3)]
        SUPPLY:
            army = [Roles.make_unit("A",0,Vector2i(0,1),"tank"),
                Roles.make_unit("X",1,Vector2i(8,4),"line")]
            board.state = Session.start(army,terrain,0,false,false,true,true)
            board.state["units"][0]["ammo"] = 0
            board.state["units"][0]["fuel"] = 2
        CARGO:
            army = [Roles.make_unit("A",0,Vector2i(2,2),"apc"),
                Roles.make_unit("G",0,Vector2i(1,2),"line"),
                Roles.make_unit("X",1,Vector2i(8,6),"line")]
            board.state = Session.start(army,terrain,0,false,false,true,true)
        ELECTRONIC:
            electronic_state = Electronics.start(1)
            _sync_electronics_board()
    board.queue_redraw()

func _on_input(event: InputEvent) -> void:
    if event is InputEventScreenTouch or event is InputEventMouseButton:
        call_deferred("_refresh")

func _on_commit(facts: Dictionary) -> void:
    if not is_instance_valid(board) or completed:
        return
    var kind := str(facts.get("kind",""))
    if lesson == MOVE and kind == "move":
        _complete("La unidad ha llegado a destino. Las casillas y sus costes dependen del terreno.")
    elif lesson == COMBAT and kind == "attack":
        var result: Dictionary = facts.get("result",{})
        _complete("Impacto: %d PV. Contraataque: %d PV propios. El rival solo responde si puede hacerlo; la previsión no garantiza la reacción." % [int(result.get("damage",0)),int(result.get("counter_damage",0))])
    elif lesson == FOG and kind == "move" and Vision.is_unit_visible(board.state,0,"X"):
        _complete("Contacto revelado por la visión de tu unidad. Los enemigos ocultos no son objetivos válidos.")
    _refresh()

# One line about the chosen unit: the arsenal explains the rest.
func _brief(unit: Dictionary) -> String:
    var text: String = "%s · %s\nPV %d · ATQ %d · DEF %d · MOV %d" % [unit["id"],Roles.label(str(unit["role"])) if unit.has("role") else "Soldado",
        int(unit["hp"]),int(unit.get("attack",0)),int(unit.get("defense",0)),int(unit.get("move_points",0))]
    if unit.has("ammo"):
        text += " · Munición %d" % int(unit["ammo"])
    if unit.has("fuel"):
        text += " · Combustible %d" % int(unit["fuel"])
    return text

func _complete(message: String) -> void:
    completed = true
    outcome = message
    highest_unlocked = maxi(highest_unlocked,mini(lesson+1,LESSONS.size()-1))
    board.campaign_locked = true
    _refresh()

func _capture_ready() -> bool:
    return board.state["faction"] == 0 and board.pending_order.is_empty() and Field.unit(board.state, "A").get("pos") == CAPTURE_CITY

# This lesson teaches the campaign's existing cargo rules, not an
# unimplemented general skirmish transport action. Quote on copies first.
func _cargo_action() -> Dictionary:
    var state: Dictionary = board.state.duplicate(true)
    var carried: Array = cargo.duplicate(true)
    if carried.is_empty() and board.selected_id == "G":
        if Transport.embark(state,carried,"A","G",2):
            return {"state":state,"cargo":carried}
    elif not carried.is_empty() and board.selected_id == "A" and Field.unit(state,"A").get("pos") == CARRIER_TARGET:
        if Transport.unload(state,carried,"A",LANDING_TARGET):
            return {"state":state,"cargo":carried}
    return {}

# Read and jam on an isolated copy of the actual C21 mission. The local
# board adapter allows selection but rejects ordinary combat orders, while
# the mission's actual authority validates each support command.
func _sync_electronics_board() -> void:
    var field: Dictionary = electronic_state["field"]
    board.state = {"units":field["units"].duplicate(true),
        "terrain":field["terrain"].duplicate(true),"faction":0,"winner":-1}
    electronic_board_baseline = board.state.duplicate(true)
    board.fixed_support_id = Electronics.EW
    board.cancel_selection()
    board.message = "Selecciona el vehículo de interferencia para utilizar la acción de apoyo."
    board.campaign_markers.clear()
    board.campaign_markers.append(Electronics.STATIONS["north"])
    board.queue_redraw()

func _electronic_command() -> String:
    if electronic_state.is_empty() or board.state != electronic_board_baseline or not board.pending_order.is_empty():
        return ""
    if electronic_state["records"].has("north") and int(electronic_state["turn"]) == 1:
        return "end"
    if board.selected_id != Electronics.EW:
        return ""
    return "listen:north" if electronic_state["records"].is_empty() else "jam:north"

func _electronic_ready() -> bool:
    var command := _electronic_command()
    return not command.is_empty() and bool(Electronics.act(electronic_state,command).get("valid",false))

func _special() -> void:
    if not is_instance_valid(board) or completed or not board.pending_order.is_empty():
        return
    match lesson:
        CAPTURE:
            if not _capture_ready():
                return
            var before := int(board.state["economy"]["credits"][0])
            board.finish_turn()
            if int(board.state["faction"]) != 1:
                _refresh()
                return
            # Empty opponent phase in this exercise only, to show real income.
            board.finish_turn()
            if board.state["faction"] == 0 and Economy.site_at(board.state["economy"], CAPTURE_CITY).get("owner") == 0:
                var gained := int(board.state["economy"]["credits"][0])-before
                _complete("Ciudad capturada. Al comenzar tu siguiente turno recibiste %d créditos. La captura no paga de inmediato." % gained)
        PRODUCTION:
            if board.buy_selected("line"):
                _complete("Guardia producida por %d créditos. La instalación está ocupada y la unidad actuará en su próximo turno." % Economy.cost("line"))
        SUPPLY:
            var old: Dictionary = board.state["units"][0].duplicate(true)
            if board.resupply_selected():
                var fresh: Dictionary = board.state["units"][0]
                _complete("Recuperaste %d de munición y %d de combustible. El servicio consume recursos y una acción; reserva combustible para regresar." % [int(fresh["ammo"])-int(old["ammo"]),int(fresh["fuel"])-int(old["fuel"])])
        CARGO:
            var action: Dictionary = _cargo_action()
            if not action.is_empty():
                board.state = action["state"]
                cargo = action["cargo"]
                board.cancel_selection()
                board.campaign_markers.clear()
                if cargo.is_empty():
                    _complete("Escuadra desembarcada en terreno libre. En campaña solo la infantería desembarcada puede controlar un puesto; el transporte ha gastado su acción.")
                else:
                    board.campaign_markers.append(CARRIER_TARGET)
                    board.queue_redraw()
        ELECTRONIC:
            var command := _electronic_command()
            if not command.is_empty():
                var action: Dictionary = Electronics.act(electronic_state,command)
                if bool(action.get("valid",false)):
                    electronic_state = action["state"]
                    _sync_electronics_board()
                    if command == "jam:north":
                        _complete("Interferencia activa para la próxima respuesta. Has usado dos cargas reales del vehículo de interferencia; leer e interferir consumen una acción por ronda.")
    _refresh()

func _refresh() -> void:
    if not is_instance_valid(board):
        return
    progress.text = "ACADEMIA · %d / %d · %s" % [lesson+1,LESSONS.size(),LESSONS[lesson]]
    confirm.disabled = completed or board.pending_order.is_empty()
    var has_selection: bool = not board.selected_id.is_empty() or not board.pending_order.is_empty()
    has_selection = has_selection or board.selected_factory_pos != Vector2i(-1,-1)
    has_selection = has_selection or not board.inspected_enemy_id.is_empty() or board.inspected_cell != Vector2i(-1,-1)
    cancel.disabled = completed or not has_selection
    special.visible = lesson in [CAPTURE,PRODUCTION,SUPPLY,CARGO,ELECTRONIC] and not completed
    # The button that the lesson asks for comes first: with large letters the
    # last ones are out of sight.
    var asked: bool = board.pending_order.is_empty() and (lesson > CAPTURE or (lesson == CAPTURE and _capture_ready()))
    if asked != (special.get_index() < confirm.get_index()):
        var top: int = mini(special.get_index(),confirm.get_index())
        var order: Array = [special,confirm,cancel] if asked else [confirm,cancel,special]
        for i in range(3):
            move_child(order[i],top+i)
    special.disabled = true
    action_feedback.text = board.message if board.pending_order.is_empty() else ""
    var chosen: Dictionary = Field.unit(board.state,board.selected_id) if not board.selected_id.is_empty() else {}
    if not chosen.is_empty():
        action_feedback.text = _brief(chosen)
    action_feedback.visible = not completed and not action_feedback.text.is_empty()
    _refresh_coordinate()
    board.marker_text = {CAPTURE:"CIUDAD",PRODUCTION:"CUARTEL",CARGO:"DESTINO",ELECTRONIC:"ESTACIÓN"}.get(lesson,"")
    board.sync_ground()
    previous_lesson.visible = lesson > MOVE
    next_lesson.visible = lesson < LESSONS.size()-1 and lesson < highest_unlocked
    confirm.visible = not completed
    cancel.visible = not completed
    next_lesson.disabled = lesson >= highest_unlocked
    if completed:
        heading.text = "MOVIMIENTO COMPLETADO" if lesson == MOVE else "LECCIÓN COMPLETADA"
        instruction.text = outcome + ("\nHas completado las ocho prácticas. Puedes repetirlas antes de volver a tu partida." if lesson == ELECTRONIC else "\nContinúa con la siguiente lección o repite esta práctica.")
        return
    if not board.pending_order.is_empty():
        var cell: Vector2i = board.pending_order["cell"]
        heading.text = "03   CONFIRMA LA ORDEN"
        if board.pending_order.get("kind") == "attack":
            instruction.text = board.message + "\nCompara el daño y la posible respuesta antes de confirmar."
        else:
            instruction.text = "Destino de %s · columna %d, fila %d. Toca de nuevo la casilla o confirma aquí. Cancelar no gasta movimiento." % [board.selected_id,cell.x+1,cell.y+1]
        return
    match lesson:
        MOVE:
            if not board.selected_id.is_empty():
                heading.text = "02   ELIGE UN DESTINO"
                instruction.text = "Elige una casilla resaltada para mover a %s. El río solo se cruza por los puentes." % board.selected_id
            else:
                heading.text = "01   SELECCIONA UNA UNIDAD"
                instruction.text = "Selecciona una unidad aliada: A (columna 2, fila 3) o B (columna 2, fila 6). Las casillas azules muestran hasta dónde llega."
        COMBAT:
            var tank: Dictionary = Field.unit(board.state,"A")
            if bool(tank.get("moved",false)):
                var target: Vector2i = Field.unit(board.state,"X")["pos"]
                var legal: bool = Hints.for_unit(board.state,"A")["attacks"].has(target)
                if legal:
                    heading.text = "ATACA AL RIVAL"
                    var location: Vector2i = tank["pos"]
                    instruction.text = ("Selecciona A (col. %d, fila %d). " % [location.x+1,location.y+1]) if board.selected_id != "A" else ""
                    instruction.text += "Toca X (col. 4, fila 3) y confirma. Observa la previsión de daño y posible contraataque."
                else:
                    heading.text = "FUERA DE ALCANCE"
                    instruction.text = "A ya se desplazó, pero X no está a su alcance. Reinicia para practicar el ataque después del movimiento."
            else:
                heading.text = "ACÉRCATE Y ATACA"
                instruction.text = "Selecciona A (col. 2, fila 3) y muévelo a col. 3, fila 3. Después podrás atacar. La respuesta depende del alcance, arma y munición."
        FOG:
            heading.text = "RECONOCE EL TERRENO"
            if bool(Field.unit(board.state,"A").get("moved",false)):
                instruction.text = "La unidad ya se desplazó sin revelar el contacto. Reinicia y avanza por la ruta indicada."
            else:
                instruction.text = "Selecciona A (col. 2, fila 3) y avanza a col. 5, fila 3. La niebla limita los objetivos disponibles."
        CAPTURE:
            heading.text = "ASEGURA LA CIUDAD"
            special.text = "CERRAR TURNO"
            special.disabled = not _capture_ready()
            if not special.disabled:
                heading.text = "CIERRA EL TURNO"
                var site: Dictionary = Economy.site_at(board.state["economy"], CAPTURE_CITY)
                var left := Economy.capture_left(site, 0, "A")
                var strength := Economy.capture_strength(Field.unit(board.state, "A"))
                instruction.text = "Quedan %d de %d puntos. A aporta %d al cerrar su turno. Mantén la posición hasta completar la captura." % [left, Economy.CAPTURE_POINTS, strength]
                if left <= strength:
                    special.text = "COMPLETAR CAPTURA"
            elif bool(Field.unit(board.state,"A").get("moved",false)):
                instruction.text = "A ya se movió a otra casilla. Reinicia para ocupar la ciudad marcada."
            else:
                instruction.text = "Selecciona A (col. 3, fila 5) y muévela a la ciudad neutral (col. 4, fila 5). Confirma la orden."
        PRODUCTION:
            heading.text = "REFUERZA EL EJÉRCITO"
            instruction.text = "Toca el cuartel aliado (col. 1, fila 4) y produce una Guardia por %d créditos. Disponibles: %d. Necesitas fondos y una casilla libre." % [Economy.cost("line"),int(board.state["economy"]["credits"][0])]
            special.text = "PRODUCIR GUARDIA"
            special.disabled = not board.can_purchase_selected("line")
            if not special.disabled:
                heading.text = "CUARTEL SELECCIONADO"
                instruction.text = "Pulsa PRODUCIR GUARDIA. Coste: %d créditos; saldo: %d. El recluta no actúa hasta el siguiente turno." % [Economy.cost("line"),int(board.state["economy"]["credits"][0])]
            elif board.selected_factory_pos == Vector2i(-1,-1) and bool(Field.unit(board.state,"A").get("moved",false)):
                instruction.text += " Si ocupaste el cuartel con A, reinicia para liberarlo."
        SUPPLY:
            heading.text = "REPÓN LOS RECURSOS"
            instruction.text = "Selecciona el tanque A (col. 1, fila 2) en la instalación aliada. Reabastece antes de salir: moverte consume combustible y disparar consume munición."
            special.text = "REABASTECER TANQUE"
            special.disabled = not board.can_resupply_selected()
            if not special.disabled:
                heading.text = "SERVICIO DISPONIBLE"
                instruction.text = "Pulsa REABASTECER TANQUE. Comprueba la munición y el combustible recuperados."
            elif bool(Field.unit(board.state,"A").get("moved",false)):
                instruction.text = "El tanque salió de la instalación. Reinicia para practicar el servicio antes de moverte."
        CARGO:
            heading.text = "EMBARQUE Y DESEMBARQUE"
            if cargo.is_empty():
                instruction.text = "Selecciona G (col. 2, fila 3) junto al transporte A y pulsa EMBARCAR. La infantería debe estar adyacente y disponible."
                special.text = "EMBARCAR"
            elif Field.unit(board.state,"A").get("pos") != CARRIER_TARGET:
                if bool(Field.unit(board.state,"A").get("moved",false)):
                    instruction.text = "La escuadra está a bordo, pero el transporte ya se desplazó a otra casilla. Reinicia y sigue la marca de destino."
                else:
                    instruction.text = "Carga: 1 escuadra. Selecciona A (col. 3, fila 3) y muévelo a col. 5, fila 3. Confirma la orden."
                special.text = "DESEMBARCAR"
            else:
                instruction.text = "Carga: 1 escuadra. Selecciona A (col. 5, fila 3) y pulsa DESEMBARCAR. La escuadra ocupará la casilla libre a la derecha."
                special.text = "DESEMBARCAR"
            special.disabled = _cargo_action().is_empty()
        ELECTRONIC:
            heading.text = "APOYO ELECTRÓNICO · CAMPAÑA"
            var charges := int(electronic_state["charge"])
            if board.state != electronic_board_baseline:
                instruction.text = "Esta práctica usa una posición fija del capítulo 21. Reinicia si moviste alguna unidad."
                special.text = "APOYO"
            elif electronic_state["records"].is_empty():
                instruction.text = "Selecciona E (guerra electrónica, col. 8, fila 4) y pulsa ESCUCHAR. El apoyo funciona hasta dos casillas y consume una carga. Disponibles: %d." % charges
                special.text = "ESCUCHAR"
            elif int(electronic_state["turn"]) == 1:
                instruction.text = "Contrato recuperado. Cargas restantes: %d. La acción se ha gastado. Cierra la ronda para volver a usar el vehículo de interferencia." % charges
                special.text = "CERRAR RONDA"
            else:
                instruction.text = "Selecciona E de nuevo y pulsa INTERFERIR. La estación no avisará durante la próxima respuesta. Disponibles: %d." % charges
                special.text = "INTERFERIR"
            special.disabled = not _electronic_ready()

func _confirm() -> void:
    if is_instance_valid(board) and not completed:
        board.confirm_pending_order()
        _refresh()

func _cancel() -> void:
    if is_instance_valid(board) and not completed:
        if board.pending_order.is_empty():
            board.cancel_selection()
        else:
            board.cancel_prepared_order()
        _refresh()

func _advance() -> void:
    if is_instance_valid(board) and lesson < highest_unlocked:
        lesson += 1
        _reset()

func _previous() -> void:
    if is_instance_valid(board) and lesson > MOVE:
        lesson -= 1
        _reset()

func _reset() -> void:
    if is_instance_valid(board):
        completed = false
        outcome = ""
        column_picker.select(0)
        row_picker.select(0)
        _fixture()
        _refresh()
