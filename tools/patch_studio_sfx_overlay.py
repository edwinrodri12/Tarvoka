#!/usr/bin/env python3
"""Integrate the SFX helper contract into the approved pinned G09 inspector.
Do not replace tank geometry, building adapters, animation logic or menus.
"""
import argparse
from pathlib import Path

def replace_once(text, old, new):
    if text.count(old) != 1:
        raise ValueError("SFX pinned overlay anchor changed: " + old[:100])
    return text.replace(old, new, 1)

def patch(base, source):
    if "const StudioSfxPlayer" in base:
        raise ValueError("Pinned inspector already contains an SFX contract")
    declarations = source[source.index("const StudioSfxPlayer"):source.index("var model_root")]
    helpers = source[source.index("func _sfx_preview_begin"):source.index("func _title")]
    if not all(name in declarations + helpers for name in ("_studio_sfx_clock", "_sfx_preview_begin", "_sfx_preview_tick", "_sfx_preview_cancel")):
        raise ValueError("Source SFX contract incomplete")
    # New naval pause/resume requires a complete additive contract; old
    # historical art snapshots without this feature remain supported.
    pause_contract = ("var _studio_sfx_paused", "func _sfx_preview_pause(", "func _sfx_preview_resume(")
    if any(name in source for name in pause_contract):
        if not all(name in declarations + helpers for name in pause_contract):
            raise ValueError("Source naval pause/resume SFX contract incomplete")
    anchor = 'const TankRig = preload("res://scripts/ui/TankVisualRig3D.gd")'
    base = replace_once(base, anchor, anchor + "\n" + declarations.rstrip())
    anchor = '    _construct()\n    _display_role("tank")'
    init = '    _studio_sfx_player=StudioSfxPlayer.new()\n    add_child(_studio_sfx_player)\n'
    # The visibility helper alone is not enough: the assembled inspector
    # must receive the actual native signal, exactly once.
    visibility_helper = 'func _sfx_preview_visibility_changed() -> void:'
    visibility_hook = '    visibility_changed.connect(_sfx_preview_visibility_changed)\n'
    if '_sfx_preview_visibility_changed' in source:
        if helpers.count(visibility_helper) != 1 or source.count(visibility_hook) != 1:
            raise ValueError("Source SFX visibility contract incomplete")
        if '_sfx_preview_visibility_changed' in base:
            raise ValueError("Pinned inspector already has a visibility SFX hook")
        init += visibility_hook
    base = replace_once(base, anchor, init + anchor)
    anchor = "func _title("
    if base.count(anchor) != 1:
        raise ValueError("Pinned inspector title anchor changed")
    base = replace_once(base, anchor, helpers + anchor)
    anchor = "func _display_role(role: String) -> void:\n"
    base = replace_once(base, anchor, anchor + "    _sfx_preview_cancel()\n")
    anchor = "func _set_damage(stage: int) -> void:\n"
    base = replace_once(base, anchor, anchor + "    _sfx_preview_cancel()\n")
    anchor = '    _animation = kind\n    _animation_time = 0.0\n    TankRig.pose(model_root,kind,0.0,Vector2i(1,-1))'
    base = replace_once(base, anchor,
        '    _animation = kind\n    _animation_time = 0.0\n'
        '    var sfx_seconds: float=TankRig.MOVE_DURATION if kind=="move" else (HitV30.duration(kind) if kind in [HitV30.BULLET,HitV30.EXPLOSIVE] else TankRig.SHOT_DURATION)\n'
        '    _sfx_preview_begin(_role,kind,sfx_seconds)\n'
        '    TankRig.pose(model_root,kind,0.0,Vector2i(1,-1))')
    anchor = "    TankRig.pose(model_root,_animation,ratio,Vector2i(1,-1))"
    base = replace_once(base, anchor, anchor + "\n    _sfx_preview_tick(ratio)")
    anchor = '        "Detener",_stop_animation)'
    base = replace_once(base, anchor,
        '        "Detener",func():\n            _sfx_preview_cancel()\n            _stop_animation())')
    return base

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--base", type=Path, required=True)
    parser.add_argument("--source", type=Path, required=True)
    args = parser.parse_args()
    original = args.base.read_text(encoding="utf-8")
    source = args.source.read_text(encoding="utf-8")
    output = patch(original, source)
    for preserved in ("var _v31_preview := false", "TankHitReactionV30", "TankRig.pose", "TankDamage.apply_stage"):
        if preserved not in output:
            raise ValueError("Lost approved G09 feature: " + preserved)
    args.base.write_text(output, encoding="utf-8")
    print("PASS SFX overlay: additive helpers in pinned G09 V32 inspector")

if __name__ == "__main__":
    main()
