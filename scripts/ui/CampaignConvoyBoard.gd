extends "res://scripts/ui/CampaignReconBoard.gd"
class_name TarvokaConvoyBoard

# Same touch coordinates, selection and order staging as the earlier
# missions. Draw only the public C04 projection, never raw combat state.
var escort_mode := false

func set_escort_mode(enabled: bool) -> void:
    escort_mode = enabled
    queue_redraw()

func _chapter() -> String:
    return "C04"

func _native_configuration() -> Dictionary:
    var labels: Dictionary = {}
    var props: Array = []
    for cell in view.get("obstructions",[]):
        _append_label(labels,cell,"OBSTRUCCIÓN")
        props.append({"kind":"rubble","cell":cell})
    for id in view.get("sites",{}):
        _append_label(labels,view["sites"][id],("C1" if id=="truck" else "C2")+(" ✓" if id in view.get("inspected",[]) else ""))
    _append_label(labels,view["exit"],"SALIDA")
    for contact in view.get("contacts",[]):
        _append_label(labels,contact["pos"],"NEUTRAL" if contact["kind"]=="neutral" else "?")
    _append_label(labels,view["convoy"]["pos"],"CONVOY"+(" ✓" if view.get("record",false) else ""))
    props.append({"kind":"convoy","cell":view["convoy"]["pos"],"id":view["convoy"]["id"],"toward":view["exit"]})
    return {"labels":labels,"faction":1,"props":props}

func _draw() -> void:
    draw_rect(Rect2(Vector2.ZERO,size),Chrome.BACKGROUND)
    if view.is_empty():
        return
    var t: float = _tile_size()
    var font_size: int = clampi(int(t*0.30),12,24)
    var terrain: Array = view["field"]["terrain"]
    for y in range(grid().y):
        for x in range(grid().x):
            var cell := Vector2i(x,y)
            var tile := Rect2(_origin()+Vector2(cell)*t,Vector2(t-1,t-1))
            draw_rect(tile,Style.terrain_color(str(terrain[y][x]),x,y))
            if terrain[y][x] == "forest":
                draw_circle(tile.get_center(),t*0.16,Color("#203B2F"))
            if cell in view["obstructions"]:
                draw_rect(tile,Color("#564735"))
                draw_rect(tile.grow(-2),Color("#C9A97D"),false,2.0)
                _label_at("X",tile.get_center(),Color("#EAD4B6"),font_size)
            if reachable.has(cell):
                var color := Color("#62D5B9") if escort_mode else Color("#6CBFFA")
                draw_rect(tile,Color(color.r,color.g,color.b,0.30))
                draw_rect(tile,color,false,1.5)
            if pending == cell:
                draw_rect(tile.grow(-2),Chrome.GOLD,false,3)
    for id in view["sites"]:
        var center: Vector2 = _center(view["sites"][id])
        var color: Color = Color("#83E3AB") if id in view["inspected"] else Chrome.GOLD
        draw_arc(center,t*0.40,0,TAU,32,color,2.5,true)
        _label_at("C1" if id == "truck" else "C2",center+Vector2(0,-t*0.30),color,maxi(12,int(t*0.23)))
    var exit_center: Vector2 = _center(view["exit"])
    draw_rect(Rect2(exit_center-Vector2.ONE*t*0.40,Vector2.ONE*t*0.80),Color("#86E5BE"),false,2.5)
    _label_at("E",exit_center+Vector2(0,-t*0.29),Color("#B6FFE0"),maxi(12,int(t*0.24)))
    for contact in view["contacts"]:
        var center: Vector2 = _center(contact["pos"])
        var neutral: bool = contact["kind"] == "neutral"
        var color := Color("#82D7D7") if neutral else Color("#E6CF8C")
        draw_circle(center,t*0.30,Color("#1B222D"))
        draw_arc(center,t*0.30,0,TAU,24,color,2.5,true)
        _label_at("N" if neutral else "?",center,color,font_size)
    var convoy_center: Vector2 = _center(view["convoy"]["pos"])
    var convoy_color := Color("#83E3AB") if view["record"] else Color("#E0C68D")
    draw_rect(Rect2(convoy_center-Vector2.ONE*t*0.31,Vector2.ONE*t*0.62),Color("#152A2F"))
    draw_rect(Rect2(convoy_center-Vector2.ONE*t*0.31,Vector2.ONE*t*0.62),convoy_color,false,2.5)
    _label_at("CV",convoy_center,convoy_color,font_size)
    for unit in view["field"]["units"]:
        if int(unit.get("hp",0)) <= 0:
            continue
        var center: Vector2 = _center(unit["pos"])
        var friendly: bool = unit["faction"] == 0
        var used: bool = bool(unit.get("acted",false))
        var fill: Color = Style.faction_color(1) if friendly else Color("#F1AA75")
        draw_circle(center,t*0.28,Color("#121B26"))
        draw_arc(center,t*0.28,0,TAU,28,fill.darkened(0.40) if used else fill,2.5,true)
        if unit["id"] == selected:
            draw_arc(center,t*0.35,0,TAU,28,Chrome.GOLD,3,true)
        var symbol: String = "B" if not friendly else ("V1" if unit["id"] == "V1" else "P" if unit["role"] == "piercer" else "G"+str(unit["id"]).right(1))
        _label_at(symbol,center,fill.darkened(0.15) if used else Color.WHITE,font_size)
        if friendly and unit.get("moved",false):
            draw_circle(center+Vector2(t*0.23,t*0.23),maxf(2,t*0.05),Color("#8AA7BA"))
        if friendly and used:
            draw_circle(center+Vector2(-t*0.23,t*0.23),maxf(2,t*0.05),Color("#D3A65E"))
