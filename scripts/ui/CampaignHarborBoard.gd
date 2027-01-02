extends "res://scripts/ui/CampaignReconBoard.gd"

const Harbor = preload("res://scripts/core/CampaignHarborMission.gd")

func _chapter() -> String:
    return "C07"

func _native_configuration() -> Dictionary:
    var labels: Dictionary = {}
    for cell in Maps.at(view,Harbor.COURSE):
        _append_label(labels,cell,"·")
    _append_label(labels,Maps.at(view,Harbor.PORT),"MUELLE")
    _append_label(labels,Maps.at(view,Harbor.BREACH),"PASO")
    var convoy: Vector2i = Harbor.convoy_cell(view)
    if convoy!=Maps.at(view,Harbor.PORT):
        _append_label(labels,convoy,"CARGA" if not view["inspector"].is_empty() else "?")
    var field: Dictionary = view["field"].duplicate(true)
    if not view.get("confirmed",false):
        var allies: Array = []
        for unit in field["units"]:
            if unit["faction"]==0:
                allies.append(unit)
            elif unit["hp"]>0:
                _append_label(labels,unit["pos"],"?")
        field["units"] = allies
    return {"labels":labels,"faction":6,"biome":NativeBiome.COASTAL,"field":field}

func _draw() -> void:
    draw_rect(Rect2(Vector2.ZERO,size),Chrome.BACKGROUND)
    if view.is_empty():
        return
    var tile_size: float = _tile_size()
    var font_size: int = clampi(int(tile_size*0.32),12,24)
    var terrain: Array = view["field"]["terrain"]
    for y in range(terrain.size()):
        for x in range(terrain[y].size()):
            var cell := Vector2i(x,y)
            var tile := Rect2(_origin()+Vector2(cell)*tile_size,Vector2.ONE*(tile_size-1))
            draw_rect(tile,Style.terrain_color(terrain[y][x],x,y))
            if reachable.has(cell):
                draw_rect(tile,Style.movement_fill())
                draw_rect(tile,Color("#6CBFFA"),false,1.5)
            if cell == pending:
                draw_rect(tile.grow(-2),Chrome.GOLD,false,3.0)
    for cell in Maps.at(view,Harbor.COURSE):
        draw_circle(_center(cell),maxf(2,tile_size*0.06),Color("#89DECF"))
    _marker(Maps.at(view,Harbor.PORT),"MUELLE",Color("#89DECF"),tile_size,font_size)
    _marker(Maps.at(view,Harbor.BREACH),"PASO",Chrome.GOLD,tile_size,font_size)
    var convoy: Vector2i = Harbor.convoy_cell(view)
    if convoy != Maps.at(view,Harbor.PORT):
        _marker(convoy,"CARGA" if not view["inspector"].is_empty() else "?",Color("#D8F4EC"),tile_size,font_size)
    for unit in view["field"]["units"]:
        if unit["hp"] <= 0:
            continue
        var center: Vector2 = _center(unit["pos"])
        var friendly: bool = unit["faction"] == 0
        var color: Color = Style.faction_color(6) if friendly else (Color("#F1AA75") if view["confirmed"] else Chrome.MUTED)
        draw_circle(center,tile_size*0.30,Color("#121B26"))
        draw_arc(center,tile_size*0.30,0,TAU,28,color,2.5,true)
        if unit["id"] == selected:
            draw_arc(center,tile_size*0.39,0,TAU,28,Chrome.GOLD,3.0,true)
        var name: String = unit["id"] if friendly else ("C" if view["confirmed"] else "?")
        _label_at(name,center,color,font_size)
        if friendly:
            _label_at(str(unit["hp"]),center+Vector2(0,tile_size*0.37),Color.WHITE,maxi(10,font_size-4))

func _marker(cell: Vector2i, value: String, color: Color, tile_size: float, font_size: int) -> void:
    var center: Vector2 = _center(cell)
    draw_rect(Rect2(center-Vector2.ONE*tile_size*0.39,Vector2.ONE*tile_size*0.78),color,false,2.0)
    _label_at(value,center,color,maxi(9,font_size-6))
