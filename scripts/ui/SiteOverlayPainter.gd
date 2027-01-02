extends RefCounted
class_name TarvokaSiteOverlayPainter
const Language = preload("res://scripts/lang/Language.gd")

const VisualStyle = preload("res://scripts/ui/VisualStyle.gd")
const Identity = preload("res://scripts/ui/FactionIdentity.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")

# Map-first graphic affordances. Small badges indicate ownership and current
# ACTIONABLE status, not progress or made-up income ticks. No hitboxes, no
# textures or repeated labels on zoomed-out maps; touches keep their tiles.

static func owner_tint(owner: int, state: Dictionary = {}) -> Color:
    if owner in Identity.SEATS:
        return Identity.color_for(state,owner)
    if owner == -1:
        return Color("#DECA81") # Confirmed neutral.
    return Color("#778895") # Unconfirmed owner under fog.

# A marker is presentation input, not a new source of ownership truth.
# Unknown or malformed fields cannot acquire a faction flag by coercion.
static func marker_owner(marker: Dictionary) -> int:
    var known: Variant=marker.get("owner_known")
    var owner: Variant=marker.get("owner")
    return owner if known is bool and known and owner is int and owner in [-1,0,1] else -2

static func visual_tier(marker: Dictionary) -> int:
    var tier: Variant=marker.get("visual_level")
    return clampi(tier,1,3) if tier is int else 1

static func _phase(marker: Dictionary) -> String:
    var phase: Variant=marker.get("action_phase")
    return phase if phase is String and phase in ["active","review"] else "unavailable"

static func _status(marker: Dictionary) -> String:
    if _phase(marker)!="active":
        return "unknown"
    var status: Variant=marker.get("status")
    var pending: Variant=marker.get("capture_pending")
    var kind: Variant=marker.get("kind")
    if not status is String or not pending is bool or not kind is String:
        return "unknown"
    if kind!="city" and kind not in Economy.MODERN_PRODUCERS:
        return "unknown"
    if status=="capture":
        # A capture badge must not disclose unconfirmed ownership.
        return "capture" if pending and marker_owner(marker)!=-2 else "unknown"
    if pending:
        return "unknown"
    if marker.get("kind")=="city":
        return "city" if status=="city" else "unknown"
    if marker_owner(marker) not in [0,1]:
        return "unknown"
    return status if status in ["ready","used","funds","blocked","wait"] else "unknown"

static func status_tint(marker: Dictionary) -> Color:
    match _status(marker):
        "capture":
            return Color("#FFD45E")
        "ready":
            return Color("#6FE0A2")
        "used":
            return Color("#82909B")
        "funds":
            return Color("#E9A555")
        "blocked":
            return Color("#ED807A")
        "wait":
            return Color("#A2B4BE")
        _:
            return Color("#B8C3CF")

static func status_symbol(marker: Dictionary) -> String:
    match _status(marker):
        "city":
            return "$"
        "capture":
            return "!"
        "ready":
            return "+"
        "used":
            return "-"
        "funds":
            return "$"
        "blocked":
            return "x"
        "wait":
            return "."
        _:
            return ""

static func selected_caption(marker: Dictionary) -> String:
    var phase: String = _phase(marker)
    if phase!="active":
        return "Solo revisión" if phase=="review" else "Acciones no disponibles"
    var status: String = _status(marker)
    if status=="capture":
        return "Captura en curso · 20 puntos"
    if status=="city":
        var income: Variant=marker.get("income")
        return "+%d / turno" % income if Economy.valid_city_income(income) else "Ciudad"
    # Derive the caption from the same validated state as the glyph.
    # Never display stale caller-provided action text.
    match status:
        "ready": return "Producción disponible"
        "used": return "Ya produjo este turno"
        "wait": return "Esperando turno"
        "funds": return "Fondos insuficientes"
        "blocked": return "Producción bloqueada"
        _: return "Instalación"

# Compact tactical 2D projection of the *same* approved V11 barracks.
# A legible roof/front/tower silhouette, not a second invented building.
# Read-only graphics: the site's economy and hit testing are unchanged.
static func _draw_barracks_classic(canvas: CanvasItem,
        marker: Dictionary,at: Vector2,tile: float,
        tint: Color) -> void:
    if str(marker.get("kind",""))!="factory" or tile<23.0:
        return
    var tier: int=visual_tier(marker)
    var left: float=at.x+tile*0.275
    var top: float=at.y+tile*0.41
    var width: float=tile*0.43
    var height: float=tile*(0.19+0.055*float(tier-1))
    canvas.draw_rect(Rect2(Vector2(left,top),Vector2(width,height)),
        Color("#52666E"),true)
    canvas.draw_rect(Rect2(Vector2(left-tile*0.018,top-tile*0.048),
        Vector2(width+tile*0.036,tile*0.083)),Color("#2B414A"),true)
    canvas.draw_rect(Rect2(Vector2(left+width*0.15,top+height*0.34),
        Vector2(width*0.19,height*0.47)),Color("#273B45"))
    canvas.draw_rect(Rect2(Vector2(left+width*0.48,top+height*0.30),
        Vector2(width*0.31,height*0.19)),Color("#84A6B0"))
    canvas.draw_rect(Rect2(Vector2(left,top+height*0.75),
        Vector2(width,tile*0.027)),tint)
    if tier>=2 and tile>=35.0:
        canvas.draw_rect(Rect2(Vector2(left+width*0.84,top-tile*0.11),
            Vector2(tile*0.095,tile*0.11)),Color("#253842"))
    if tier==3 and tile>=42.0:
        canvas.draw_rect(Rect2(Vector2(left+width*0.04,top-tile*0.14),
            Vector2(tile*0.078,tile*0.14)),Color("#253842"))

static func _draw_barracks_iso(canvas: CanvasItem,
        marker: Dictionary,center: Vector2,hw: float,
        tint: Color) -> void:
    if str(marker.get("kind",""))!="factory" or hw<14.0:
        return
    var tier: int=visual_tier(marker)
    var c: Vector2=center+Vector2(0,-hw*0.10)
    var w: float=hw*0.31
    var h: float=hw*(0.16+0.045*float(tier-1))
    var roof:=PackedVector2Array([
        c+Vector2(-w,-h*0.8),c+Vector2(0,-h*1.38),
        c+Vector2(w,-h*0.8),c+Vector2(0,-h*0.22)])
    var wall_left:=PackedVector2Array([
        c+Vector2(-w,-h*0.8),c+Vector2(0,-h*0.22),
        c+Vector2(0,h*0.88),c+Vector2(-w,h*0.30)])
    var wall_right:=PackedVector2Array([
        c+Vector2(0,-h*0.22),c+Vector2(w,-h*0.8),
        c+Vector2(w,h*0.30),c+Vector2(0,h*0.88)])
    canvas.draw_colored_polygon(wall_left,Color("#6B858A"))
    canvas.draw_colored_polygon(wall_right,Color("#3E575E"))
    canvas.draw_colored_polygon(roof,Color("#243B42"))
    canvas.draw_line(c+Vector2(-w,h*0.32),c+Vector2(0,h*0.90),
        tint,maxf(1.0,hw*0.065))
    if tier>=2 and hw>=20.0:
        canvas.draw_rect(Rect2(c+Vector2(w*0.60,-h*1.48),
            Vector2(hw*0.065,h*0.71)),Color("#263A43"))

static func draw_classic(canvas: CanvasItem, marker: Dictionary, top_left: Vector2, tile: float, selected: bool, state: Dictionary = {}) -> void:
    if tile < 16.0:
        return
    var tint: Color = owner_tint(int(marker.get("seat",marker_owner(marker))),state)
    _draw_barracks_classic(canvas,marker,top_left,tile,tint)
    # Small owner flag is always in a consistent corner; separate from
    # player unit's ammo badges and from the symbol at tile center.
    var flag := Rect2(top_left+Vector2(tile*0.07,tile*0.07),
        Vector2(maxf(2.0,tile*0.20),maxf(3.0,tile*0.11)))
    canvas.draw_rect(flag,Color("#091521"))
    canvas.draw_rect(flag.grow(-maxf(0.7,tile*0.015)),tint)
    var symbol: String = status_symbol(marker)
    if not symbol.is_empty() and tile >= 30.0:
        var box_size: float = clampf(tile*0.24,10.0,22.0)
        var pos := top_left + Vector2(tile-box_size-tile*0.06,tile*0.06)
        canvas.draw_rect(Rect2(pos,Vector2.ONE*box_size),Color("#0A1520"))
        canvas.draw_rect(Rect2(pos,Vector2.ONE*box_size),status_tint(marker),false,maxf(1.0,tile*0.025))
        canvas.draw_string(ThemeDB.fallback_font,pos+Vector2(box_size*0.28,box_size*0.78),
            symbol,HORIZONTAL_ALIGNMENT_LEFT,-1,int(clampf(box_size*0.75,10.0,17.0)),status_tint(marker))
    if selected and tile >= 34.0:
        # Contextual text is shown only for one selected site, never on
        # all cities, so the units and movement hints remain readable.
        var label: String = selected_caption(marker)
        var font_size: int = int(clampf(tile*0.15,10.0,13.0))
        var text_position: Vector2 = top_left+Vector2(tile*0.06,-tile*0.08)
        canvas.draw_string(ThemeDB.fallback_font,text_position,
            Language.say(label),HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,Color("#FFE7AB"))

static func draw_iso(canvas: CanvasItem, marker: Dictionary, center: Vector2, hw: float, selected: bool, battery_saver: bool = false, state: Dictionary = {}) -> void:
    if hw < 9.0:
        return
    var tint: Color = owner_tint(int(marker.get("seat",marker_owner(marker))),state)
    _draw_barracks_iso(canvas,marker,center,hw,tint)
    var anchor: Vector2 = center+Vector2(-hw*0.32,-hw*0.23)
    var flag_len: float = clampf(hw*0.30,4.0,16.0)
    canvas.draw_line(anchor,anchor+Vector2(flag_len,0),Color("#08131D"),maxf(3.0,hw*0.12))
    canvas.draw_line(anchor,anchor+Vector2(flag_len,0),tint,maxf(2.0,hw*0.075))
    if battery_saver or hw < 18.0:
        return
    var symbol: String = status_symbol(marker)
    if not symbol.is_empty():
        var badge: Vector2 = center+Vector2(hw*0.43,-hw*0.26)
        var radius: float = clampf(hw*0.13,4.0,10.0)
        canvas.draw_circle(badge,radius+1.0,Color("#091621"))
        canvas.draw_circle(badge,radius,status_tint(marker))
        canvas.draw_string(ThemeDB.fallback_font,badge+Vector2(-radius*0.42,radius*0.42),
            symbol,HORIZONTAL_ALIGNMENT_LEFT,-1,int(maxf(9.0,radius*1.3)),Color("#081521"))
    if selected and hw >= 24.0:
        var label: String = selected_caption(marker)
        canvas.draw_string(ThemeDB.fallback_font,center+Vector2(-hw*0.25,-hw*0.73),
            Language.say(label),HORIZONTAL_ALIGNMENT_LEFT,-1,int(clampf(hw*0.25,11.0,15.0)),Color("#FFE7AB"))
