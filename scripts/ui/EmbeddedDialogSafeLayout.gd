extends RefCounted

# Only Godot's embedded Window coordinate space is supported. A native
# external OS window is never moved using the game's logical safe rect.
const ORIGINAL := &"tarvoka_safe_dialog_original"
const APPLIED := &"tarvoka_safe_dialog_applied"
const BORDER_GUARD := 8

# The window's position describes its content, so reserve the title and
# decoration allowance above/around it. Round the safe edges inward.
static func fit(safe: Rect2, preferred: Vector2i, minimum: Vector2i, title: int, border: int=BORDER_GUARD) -> Rect2i:
    if not safe.position.is_finite() or not safe.size.is_finite() or not safe.has_area():
        return Rect2i()
    if title<0 or border<0 or preferred.x<=0 or preferred.y<=0 or minimum.x<=0 or minimum.y<=0:
        return Rect2i()
    var start:=Vector2i(ceili(safe.position.x)+border,ceili(safe.position.y)+border+title)
    var finish:=Vector2i(floori(safe.end.x)-border,floori(safe.end.y)-border)
    var space: Vector2i=finish-start
    if space.x<minimum.x or space.y<minimum.y:
        return Rect2i()
    var extent:=Vector2i(clampi(preferred.x,minimum.x,space.x),clampi(preferred.y,minimum.y,space.y))
    return Rect2i(start+Vector2i((space-extent)/2),extent)

static func apply(dialog: Window,safe: Rect2) -> bool:
    if not is_instance_valid(dialog) or not dialog.visible or not dialog.is_embedded():
        return false
    var parent: Node=dialog.get_parent()
    if parent==null:
        return false
    var viewport: Viewport=parent.get_viewport()
    if viewport==null or not viewport.get_visible_rect().grow(0.01).encloses(safe):
        return false
    var original: Rect2i=dialog.get_meta(ORIGINAL) if dialog.has_meta(ORIGINAL) else Rect2i(dialog.position,dialog.size)
    var min_content: Vector2=dialog.get_contents_minimum_size()
    var minimum:=Vector2i(maxi(1,maxi(dialog.min_size.x,ceili(min_content.x))),maxi(1,maxi(dialog.min_size.y,ceili(min_content.y))))
    var title: int=0 if dialog.borderless else maxi(0,dialog.get_theme_constant("title_height"))
    var target: Rect2i=fit(safe,original.size,minimum,title)
    if not target.has_area():
        # No clipping or hiding of a live confirmation to fake a fit.
        return false
    if dialog.has_meta(APPLIED) and dialog.get_meta(APPLIED)==target and Rect2i(dialog.position,dialog.size)==target:
        return true
    var prior:=Rect2i(dialog.position,dialog.size)
    if dialog.size!=target.size:
        dialog.size=target.size
    if dialog.size!=target.size:
        dialog.size=prior.size
        dialog.position=prior.position
        return false
    dialog.position=target.position
    if dialog.position!=target.position:
        dialog.size=prior.size
        dialog.position=prior.position
        return false
    if not dialog.has_meta(ORIGINAL):
        dialog.set_meta(ORIGINAL,original)
    dialog.set_meta(APPLIED,target)
    return true

static func clear(dialog: Window) -> void:
    if not is_instance_valid(dialog) or not dialog.has_meta(ORIGINAL):
        return
    var original: Rect2i=dialog.get_meta(ORIGINAL)
    dialog.remove_meta(ORIGINAL)
    if dialog.has_meta(APPLIED):
        dialog.remove_meta(APPLIED)
    # Restore the original preference even after hide, without reopening,
    # invoking any signal handlers or changing quote state.
    dialog.size=original.size
    dialog.position=original.position
