extends RefCounted
class_name TarvokaCampMapOverlay

# Public, read-only markers for the existing classic/isometric maps and radar.
# Camps are removable structures, not permanent landmarks or selectable units.
const Camps=preload("res://scripts/core/CampTactics.gd")
const Rules=preload("res://scripts/core/Rules.gd")
const Visibility=preload("res://scripts/core/Visibility.gd")
const Review=preload("res://scripts/ui/BattleReviewVisibility.gd")
const Identity=preload("res://scripts/ui/FactionIdentity.gd")
const SYMBOLS={"defensivo":"D","reconocimiento":"R","suministros":"S","medico":"M"}

static func snapshots(state:Dictionary,viewer:int=0,visible_override:Variant=null) -> Array:
    var result:Array=[]
    if viewer not in [0,1] or not state.get("camps",[]) is Array or state.get("camps",[]).is_empty():
        return result
    if not state.get("terrain") is Array:
        return result
    var terrain:Array=state["terrain"]
    # Rules.inside([], cell) has a legacy default map size. A public
    # marker must never appear on a missing or invalid map instead.
    if not Rules.supported_size(Rules.map_size(terrain)):
        return result
    var fog:bool=Review.fog_active(state)
    var visible:Dictionary={}
    if fog:
        visible=visible_override if visible_override is Dictionary else Visibility.visible_cells(state,viewer)
    for camp in state["camps"]:
        if not camp is Dictionary or not camp.get("pos") is Vector2i:
            continue
        # Do not coerce untrusted owner/HP values: a string "0" must not
        # make an enemy or invalid marker look like a friendly structure.
        if not camp.get("owner") is int or camp["owner"] not in [0,1] or not camp.get("kind") is String or camp["kind"] not in Camps.KINDS:
            continue
        if not camp.get("hp") is int or not camp.get("max_hp") is int or camp["hp"]<=0 or camp["hp"]>camp["max_hp"] or camp["max_hp"]>Camps.MAX_HP:
            continue
        var cell:Vector2i=camp["pos"]
        var owner:int=camp["owner"]
        var kind:String=camp["kind"]
        if not Rules.inside(cell,terrain) or not terrain[cell.y] is Array or cell.x>=terrain[cell.y].size():
            continue
        var tile:Variant=terrain[cell.y][cell.x]
        if not tile is String or Rules.movement_cost(tile)<0:
            continue
        if fog and owner!=viewer and not visible.has(cell):
            continue
        # Never disclose a hidden enemy camp from explored terrain. The
        # renderer does not need its HP, service price, inventory or builder.
        result.append({"pos":cell,"owner":owner,"kind":kind})
    return result

static func _diamond(center:Vector2,radius:float) -> PackedVector2Array:
    return PackedVector2Array([center+Vector2(0,-radius),center+Vector2(radius,0),
        center+Vector2(0,radius),center+Vector2(-radius,0)])

static func _badge(canvas:CanvasItem,marker:Dictionary,center:Vector2,radius:float,tint:Color) -> void:
    if radius<=0.0:
        return
    var vertices:PackedVector2Array=_diamond(center,radius)
    canvas.draw_colored_polygon(vertices,Color("#10212A"))
    vertices.append(vertices[0])
    canvas.draw_polyline(vertices,tint,maxf(1.0,radius*0.12),true)
    if radius>=5.0:
        var font:Font=ThemeDB.fallback_font
        var font_size:int=clampi(int(radius*1.20),8,18)
        var letter:String=str(SYMBOLS.get(marker["kind"],"?"))
        var width:float=font.get_string_size(letter,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x
        var baseline:float=(font.get_ascent(font_size)-font.get_descent(font_size))*0.5
        canvas.draw_string(font,center+Vector2(-width*0.5,baseline),letter,
            HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,Color.WHITE)

static func draw_classic(canvas:CanvasItem,markers:Array,state:Dictionary,origin:Vector2,tile:float) -> void:
    if tile<=0.0:
        return
    for marker in markers:
        var center:Vector2=origin+(Vector2(marker["pos"])+Vector2(0.80,0.80))*tile
        _badge(canvas,marker,center,tile*0.16,Identity.color_for(state,int(marker["owner"])))

static func draw_iso_marker(canvas:CanvasItem,marker:Dictionary,state:Dictionary,center:Vector2,hw:float) -> void:
    # In the right corner of the diamond, outside the ground unit center.
    _badge(canvas,marker,center+Vector2(hw*0.62,0),hw*0.22,
        Identity.color_for(state,int(marker["owner"])))

static func draw_radar(canvas:CanvasItem,markers:Array,state:Dictionary,bounds:Rect2,dims:Vector2i) -> void:
    if dims.x<=0 or dims.y<=0 or bounds.size.x<=0.0:
        return
    var tile:Vector2=bounds.size/Vector2(dims)
    var radius:float=minf(tile.x,tile.y)*0.43
    for marker in markers:
        var center:Vector2=bounds.position+(Vector2(marker["pos"])+Vector2(0.5,0.5))*tile
        var vertices:PackedVector2Array=_diamond(center,radius)
        vertices.append(vertices[0])
        # Hollow marker leaves an occupying unit's existing dot readable.
        canvas.draw_polyline(vertices,Identity.color_for(state,int(marker["owner"])),1.0,true)
