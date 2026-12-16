"""Bring the approved G09 controls into a disposable Pages staging tree.

Preserve the live inspector's audio hooks, shared naval ownership and G13 LOD.
Reject drift before writing anything. Run from the staged project root.
"""
from pathlib import Path
import sys


def replace_once(source, anchor, value):
    if source.count(anchor) != 1:
        raise ValueError("Unexpected inspector revision at " + anchor)
    return source.replace(anchor, value, 1)


def between(source, start, end):
    if source.count(start) != 1 or source.count(end) != 1:
        raise ValueError("Missing or ambiguous inspector block " + start)
    return source[source.index(start):source.index(end, source.index(start))]


def merge(current, approved):
    if "_sfx_preview_begin" in approved or "var _v31_preview" not in approved:
        raise ValueError("Review the upstream G09 audio integration")
    for start, end in (
        ("const StudioSfxPlayer =", "var model_root: Node3D"),
        ("    _studio_sfx_player=StudioSfxPlayer.new()", "    _construct()"),
        ("func _sfx_preview_begin(", "func _title("),
    ):
        approved = replace_once(approved, end, between(current, start, end) + end)
    start, end = "    _role = role\n", "    preview.add_child(model_root)"
    builder = between(current, start, end).removeprefix(start)
    builder = replace_once(builder, '_final_detail,9 if _previous_version else (31 if _role == "tank" else 10))', "_final_detail,art_level)")
    old = between(approved, "    model_root = Models.build(_role,", "    if _v17_preview or _v18_preview")
    approved = replace_once(approved, old, builder)
    approved = replace_once(approved, '    faction_picker.visible = (_role == "tank")',
                            '    faction_picker.visible = native_ship or _role in ["tank","mobile_aa"]')
    duration = between(approved, "    var duration: float = TankRig.MOVE_DURATION", "    var ratio: float = minf(_animation_time")
    for anchor, addition in (
        ("    _animation = kind\n", duration + "    _sfx_preview_begin(_role,kind,duration)\n"),
        ("func _stop_animation() -> void:\n", "    _sfx_preview_cancel()\n"),
        ("    TankRig.pose(model_root,_animation,ratio,Vector2i(1,-1))\n", "    _sfx_preview_tick(ratio)\n"),
    ):
        approved = replace_once(approved, anchor, anchor + addition)
    return approved


if __name__ == "__main__":
    out = Path("scripts/ui/UnitArtStudioWeb.gd")
    result = merge(out.read_text(encoding="utf-8"), Path(sys.argv[1]).read_text(encoding="utf-8"))
    out.write_text(result, encoding="utf-8")
