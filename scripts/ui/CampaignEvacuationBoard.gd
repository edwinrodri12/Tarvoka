extends "res://scripts/ui/CampaignReconBoard.gd"
class_name TarvokaEvacuationBoard

var escort_group := ""

func set_escort_group(id: String) -> void:
    escort_group = id
    queue_redraw()

func _chapter() -> String:
    return "C05"

func _native_configuration() -> Dictionary:
    var labels: Dictionary = {}
    var props: Array = []
    for cell in view.get("obstructions",[]):
        _append_label(labels,cell,"OBSTRUCCIÓN")
        props.append({"kind":"rubble","cell":cell})
    for id in view.get("sites",{}):
        var held: bool = bool(view.get("held",{}).get(id,false))
        _append_label(labels,view["sites"][id],("NORTE" if id=="north" else "SUR")+(" ✓" if held else ""))
    _append_label(labels,view["exit"],"SALIDA")
    for group in view.get("groups",[]):
        props.append({"kind":"civilians","cell":group["pos"],"id":group["id"],"group":int(str(group["id"]).right(1))-1,"toward":view["exit"],"leaving":group["arrived"]})
        if not group["arrived"]:
            _append_label(labels,group["pos"],"CIVILES "+str(group["id"]).right(1)+(" · ESCOLTA" if group["id"]==escort_group else ""))
    # Rival contacts were anonymous in the original C05 UI.
    var field: Dictionary = view["field"].duplicate(true)
    var allies: Array = []
    for unit in field["units"]:
        if unit["faction"]==0:
            allies.append(unit)
        elif unit["hp"]>0:
            _append_label(labels,unit["pos"],"?")
    field["units"] = allies
    return {"labels":labels,"faction":2,"field":field,"props":props}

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
            if terrain[y][x] == "road":
                draw_line(tile.position+Vector2(0,t*0.5),tile.position+Vector2(t,t*0.5),Color("#C9AE7366"),2)
            if terrain[y][x] == "forest":
                draw_circle(tile.get_center(),t*0.17,Color("#203B2F"))
            if cell in view["obstructions"]:
                draw_rect(tile,Color("#593E34"))
                draw_rect(tile.grow(-2),Color("#D9A57F"),false,2)
                _label_at("X",tile.get_center(),Color("#F2CFAE"),font_size)
            if reachable.has(cell):
                var color := Color("#62D5B9") if not escort_group.is_empty() else Color("#6CBFFA")
                draw_rect(tile,Color(color.r,color.g,color.b,0.30))
                draw_rect(tile,color,false,1.5)
            if pending == cell:
                draw_rect(tile.grow(-2),Chrome.GOLD,false,3)
    for site in view["sites"]:
        var center: Vector2 = _center(view["sites"][site])
        var captured: bool = site in view["captured"]
        var held: bool = view["held"][site]
        var color := Color("#83E3AB") if captured and held else (Color("#E2BF77") if captured else Chrome.GOLD)
        draw_arc(center,t*0.40,0,TAU,32,color,2.5,true)
        _label_at("PN" if site == "north" else "PS",center+Vector2(0,-t*0.30),color,maxi(12,int(t*0.23)))
    var exit_center: Vector2 = _center(view["exit"])
    draw_rect(Rect2(exit_center-Vector2.ONE*t*0.40,Vector2.ONE*t*0.80),Color("#86E5BE"),false,2.5)
    _label_at("E",exit_center+Vector2(0,-t*0.29),Color("#B6FFE0"),maxi(12,int(t*0.24)))
    for group in view["groups"]:
        if group["arrived"]:
            continue
        var center: Vector2 = _center(group["pos"])
        var color := Chrome.GOLD if group["id"] == escort_group else Color("#83E3AB")
        draw_rect(Rect2(center-Vector2.ONE*t*0.31,Vector2.ONE*t*0.62),Color("#152A2F"))
        draw_rect(Rect2(center-Vector2.ONE*t*0.31,Vector2.ONE*t*0.62),color,false,2.5)
        _label_at("C"+str(group["id"]).right(1),center,color,font_size)
    for unit in view["field"]["units"]:
        if int(unit.get("hp",0)) <= 0:
            continue
        var center: Vector2 = _center(unit["pos"])
        var friendly: bool = unit["faction"] == 0
        var used: bool = bool(unit.get("acted",false))
        var fill: Color = Style.faction_color(2) if friendly else Color("#C9B28E")
        draw_circle(center,t*0.28,Color("#121B26"))
        draw_arc(center,t*0.28,0,TAU,28,fill.darkened(0.40) if used else fill,2.5,true)
        if unit["id"] == selected:
            draw_arc(center,t*0.35,0,TAU,28,Chrome.GOLD,3,true)
        var symbol: String = "?" if not friendly else ("V1" if unit["id"] == "V1" else "R" if unit["role"] == "scout" else ("U" if unit["role"] == "assault" else "G"))
        _label_at(symbol,center,fill.darkened(0.15) if used else Color.WHITE,font_size)
        if friendly and unit.get("moved",false):
            draw_circle(center+Vector2(t*0.23,t*0.23),maxf(2,t*0.05),Color("#8AA7BA"))
        if friendly and used:
            draw_circle(center+Vector2(-t*0.23,t*0.23),maxf(2,t*0.05),Color("#D3A65E"))
