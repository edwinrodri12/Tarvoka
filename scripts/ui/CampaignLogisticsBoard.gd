extends "res://scripts/ui/CampaignReconBoard.gd"
class_name TarvokaLogisticsBoard

const Mission = preload("res://scripts/core/CampaignLogisticsMission.gd")
var supply_mode := false

func set_supply_mode(enabled: bool) -> void:
    supply_mode = enabled
    queue_redraw()

func _chapter() -> String:
    return "C06"

func _native_configuration() -> Dictionary:
    var labels: Dictionary = {}
    _append_label(labels,view["base"],"BASE")
    for id in view.get("sites",{}):
        _append_label(labels,view["sites"][id],("A" if id==Mission.RECIPIENTS[0] else "B")+(" ✓" if id in view.get("delivered",[]) else ""))
    var attacks: Dictionary = {}
    for unit in view["field"]["units"]:
        if unit["id"]==Mission.TRUCK and unit["hp"]>0:
            _append_label(labels,unit["pos"],"COMBUSTIBLE %d"%unit["fuel"])
        if unit["id"]!=Mission.HOSTILE or unit["hp"]<=0:
            continue
        var terrain: Array = view["field"]["terrain"]
        for y in range(terrain.size()):
            for x in range(terrain[y].size()):
                var distance: int = absi(x-unit["pos"].x)+absi(y-unit["pos"].y)
                if distance>=unit["attack_min_range"] and distance<=unit["attack_range"]:
                    attacks[Vector2i(x,y)] = true
    return {"labels":labels,"faction":3,"attacks":attacks}

func _draw() -> void:
    draw_rect(Rect2(Vector2.ZERO,size),Chrome.BACKGROUND)
    if view.is_empty():
        return
    var t: float = _tile_size()
    var font_size: int = clampi(int(t*0.30),12,24)
    var terrain: Array = view["field"]["terrain"]
    var hostile: Dictionary = {}
    for unit in view["field"]["units"]:
        if unit["id"] == Mission.HOSTILE and unit["hp"] > 0:
            hostile = unit
    for y in range(grid().y):
        for x in range(grid().x):
            var cell := Vector2i(x,y)
            var tile := Rect2(_origin()+Vector2(cell)*t,Vector2(t-1,t-1))
            draw_rect(tile,Style.terrain_color(str(terrain[y][x]),x,y))
            if terrain[y][x] == "road":
                draw_line(tile.position+Vector2(0,t*0.5),tile.position+Vector2(t,t*0.5),Color("#C9AE7366"),2)
            if terrain[y][x] == "forest":
                draw_circle(tile.get_center(),t*0.17,Color("#203B2F"))
            if reachable.has(cell):
                var color := Color("#62D5B9") if supply_mode else Color("#6CBFFA")
                draw_rect(tile,Color(color.r,color.g,color.b,0.30))
                draw_rect(tile,color,false,1.5)
            if not hostile.is_empty():
                var distance: int = absi(cell.x-hostile["pos"].x)+absi(cell.y-hostile["pos"].y)
                if distance >= hostile["attack_min_range"] and distance <= hostile["attack_range"]:
                    draw_rect(tile.grow(-3),Color("#E5A582"),false,2.0)
            if pending == cell:
                draw_rect(tile.grow(-2),Chrome.GOLD,false,3)
    var base_center: Vector2 = _center(view["base"])
    draw_rect(Rect2(base_center-Vector2.ONE*t*0.42,Vector2.ONE*t*0.84),Color("#86E5BE"),false,2.5)
    _label_at("BASE",base_center+Vector2(0,-t*0.31),Color("#B6FFE0"),maxi(11,int(t*0.20)))
    for id in view["sites"]:
        var center: Vector2 = _center(view["sites"][id])
        var color := Color("#83E3AB") if id in view["delivered"] else Chrome.GOLD
        draw_rect(Rect2(center-Vector2.ONE*t*0.40,Vector2.ONE*t*0.80),color,false,2.5)
        _label_at("A" if id == Mission.RECIPIENTS[0] else "B",center+Vector2(0,-t*0.32),color,maxi(12,int(t*0.23)))
    for unit in view["field"]["units"]:
        if int(unit.get("hp",0)) <= 0:
            continue
        var center: Vector2 = _center(unit["pos"])
        var friendly: bool = unit["faction"] == 0
        var used: bool = bool(unit.get("acted",false))
        var fill: Color = Style.faction_color(3) if friendly else Color("#F1AA75")
        draw_circle(center,t*0.28,Color("#121B26"))
        draw_arc(center,t*0.28,0,TAU,28,fill.darkened(0.40) if used else fill,2.5,true)
        if unit["id"] == selected:
            draw_arc(center,t*0.35,0,TAU,28,Chrome.GOLD,3,true)
        var symbol: String = "H" if not friendly else ("T" if unit["id"] == Mission.TRUCK else ("E" if unit["id"] in Mission.RECIPIENTS else "G"+str(unit["id"]).right(1)))
        _label_at(symbol,center,fill.darkened(0.15) if used else Color.WHITE,font_size)
        if unit["id"] == Mission.TRUCK:
            _label_at("F%d" % unit["fuel"],center+Vector2(0,t*0.35),Color("#D8F0E8"),maxi(11,int(t*0.19)))
        elif friendly and used:
            draw_circle(center+Vector2(-t*0.23,t*0.23),maxf(2,t*0.05),Color("#D3A65E"))
