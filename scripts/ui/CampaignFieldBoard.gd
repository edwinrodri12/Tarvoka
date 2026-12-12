extends "res://scripts/ui/CampaignReconBoard.gd"

const Domains = preload("res://scripts/core/Domains.gd")
const Weather = preload("res://scripts/core/Weather.gd")

var night := false
var markers: Dictionary = {}
var player_faction := 0
var attack_tiles: Dictionary = {}

func _draw() -> void:
    draw_rect(Rect2(Vector2.ZERO,size),Chrome.BACKGROUND)
    if view.is_empty():
        return
    var tile_size: float = _tile_size()
    var font_size: int = clampi(int(tile_size*0.31),12,24)
    var terrain: Array = view["field"]["terrain"]
    var climate: String = Weather.from_state(view["field"])
    var explored: Dictionary = view.get("explored",{})
    var visible: Dictionary = view.get("visible",{})
    for y in range(terrain.size()):
        for x in range(terrain[y].size()):
            var cell := Vector2i(x,y)
            var kind: String = terrain[y][x]
            var tile := Rect2(_origin()+Vector2(cell)*tile_size,Vector2.ONE*(tile_size-1))
            var shade: Color = Weather.terrain_tint(Style.terrain_color(kind,x,y),climate)
            if night:
                shade = shade.lerp(Color("#121D35"),0.43)
            if view.has("explored"):
                if not explored.has(cell):
                    shade = Color("#152330")
                elif not visible.has(cell):
                    shade = shade.darkened(0.38)
            draw_rect(tile,shade)
            if kind == "road":
                draw_line(tile.position+Vector2(0,tile_size*0.5),tile.end-Vector2(0,tile_size*0.5),Color("#F3DE9455"),2.0)
            elif kind == "forest":
                draw_circle(tile.get_center(),tile_size*0.14,Color("#203B2F"))
            if reachable.has(cell):
                draw_rect(tile,Style.movement_fill())
                draw_rect(tile,Color("#6CBFFA"),false,1.5)
            if attack_tiles.has(cell):
                draw_rect(tile.grow(-4),Color("#FFB88E"),false,1.5)
            if markers.has(cell):
                var owner: int = view.get("ownership",{}).get(cell,-1)
                var marker_color := Color("#F6A482") if owner == 1 else (Color("#B5FAC8") if owner == 0 else Chrome.GOLD)
                draw_rect(tile.grow(-2),marker_color,false,2.5)
                _label_at(markers[cell],tile.get_center()+Vector2(0,-tile_size*0.31),marker_color,maxi(9,font_size-7))
            if pending == cell:
                draw_rect(tile.grow(-5),Chrome.GOLD,false,2.0)
    for unit in view["field"]["units"]:
        if unit["hp"] <= 0:
            continue
        var center: Vector2 = _center(unit["pos"])
        if Domains.domain(unit) == Domains.AIR:
            center += Vector2(tile_size*0.15,-tile_size*0.15)
        var ally: bool = unit["faction"] == 0
        var color: Color = Style.faction_color(player_faction) if ally else Color("#F1AA75")
        draw_circle(center,tile_size*0.27,Color("#121B26"))
        draw_arc(center,tile_size*0.27,0,TAU,28,color.darkened(0.42) if unit["acted"] else color,2.5,true)
        if unit["id"] == selected:
            draw_arc(center,tile_size*0.34,0,TAU,28,Chrome.GOLD,3.0,true)
        _label_at(str(unit["id"]),center,Color.WHITE,font_size)
        _label_at(str(unit["hp"]),center+Vector2(0,tile_size*0.35),Color.WHITE,maxi(9,font_size-5))
