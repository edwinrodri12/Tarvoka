extends "res://scripts/ui/CampaignReconBoard.gd"
class_name TarvokaRescueBoard

# Reuse exact touch geometry, selection and order overlays of C02. This
# view receives only the C03 mission's detached public projection.
const SITE_LABELS := {"substation":"S","hospital":"H","archive":"A","evacuation":"E"}
const SITE_NAMES := {"substation":"SUBESTACIÓN","hospital":"HOSPITAL","archive":"ARCHIVO","evacuation":"EVACUACIÓN"}

func _chapter() -> String:
    return "C03"

func _native_configuration() -> Dictionary:
    var labels: Dictionary = {}
    var props: Array = []
    for cell in view.get("rubble",[]):
        _append_label(labels,cell,"ESCOMBROS")
        props.append({"kind":"rubble","cell":cell})
    for id in view.get("sites",{}):
        var done: bool = id in view.get("repaired",[]) or (id=="archive" and view.get("archive_recovered",false)) or (id=="evacuation" and view.get("status")=="completed")
        _append_label(labels,view["sites"][id],SITE_NAMES[id]+(" ✓" if done else ""))
    return {"labels":labels,"faction":4,"props":props,"biome":NativeBiome.URBAN}

func _draw() -> void:
    draw_rect(Rect2(Vector2.ZERO,size),Chrome.BACKGROUND)
    if view.is_empty():
        return
    var t: float = _tile_size()
    var font_size: int = clampi(int(t*0.32),12,24)
    var terrain: Array = view["field"]["terrain"]
    for y in range(grid().y):
        for x in range(grid().x):
            var cell := Vector2i(x,y)
            var tile := Rect2(_origin()+Vector2(cell)*t,Vector2(t-1,t-1))
            draw_rect(tile,Style.terrain_color(str(terrain[y][x]),x,y))
            if terrain[y][x] == "road":
                draw_line(tile.position+Vector2(0,t*0.5),tile.position+Vector2(t,t*0.5),Color("#C9AE7366"),2.0)
            if cell in view["rubble"]:
                draw_rect(tile,Color("#573D31"))
                draw_rect(tile.grow(-2),Color("#E6A56E"),false,2.0)
                var pad: float = t*0.23
                draw_line(tile.position+Vector2.ONE*pad,tile.end-Vector2.ONE*pad,Color("#FFC392"),3,true)
                draw_line(tile.position+Vector2(pad,t-pad),tile.position+Vector2(t-pad,pad),Color("#FFC392"),3,true)
            if reachable.has(cell):
                draw_rect(tile,Style.movement_fill())
                draw_rect(tile,Color("#6CBFFA"),false,1.5)
            if pending == cell:
                draw_rect(tile.grow(-2),Chrome.GOLD,false,3)
    for id in view["sites"]:
        var center: Vector2 = _center(view["sites"][id])
        var done: bool = id in view["repaired"] or (id == "archive" and view["archive_recovered"]) or (id == "evacuation" and view["status"] == "completed")
        var color: Color = Color("#83E3AB") if done else (Color("#80C8E4") if id == "archive" else Chrome.GOLD)
        draw_rect(Rect2(center-Vector2.ONE*t*0.39,Vector2.ONE*t*0.78),color,false,2.5)
        _label_at(SITE_LABELS[id],center+Vector2(0,-t*0.28),color,maxi(12,int(t*0.23)))
    for unit in view["field"]["units"]:
        if int(unit["hp"]) <= 0:
            continue
        var center: Vector2 = _center(unit["pos"])
        var acted: bool = unit["acted"]
        var moved: bool = bool(unit.get("moved",false))
        var fill: Color = Style.faction_color(4)
        draw_circle(center,t*0.28,Color("#121B26"))
        draw_arc(center,t*0.28,0,TAU,28,fill.darkened(0.45) if acted else fill,2.5,true)
        if unit["id"] == selected:
            draw_arc(center,t*0.35,0,TAU,28,Chrome.GOLD,3,true)
        var symbol: String = {"engineer":"I","line":"G"}.get(unit["role"],"V")+str(unit["id"]).right(1)
        _label_at(symbol,center,fill.darkened(0.15) if acted else Color.WHITE,font_size)
        if moved:
            draw_circle(center+Vector2(t*0.23,t*0.23),maxf(2,t*0.055),Color("#8AA7BA"))
        if acted:
            draw_circle(center+Vector2(-t*0.23,t*0.23),maxf(2,t*0.055),Color("#D3A65E"))
