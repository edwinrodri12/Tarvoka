"""Textual assembly fixtures, not native Godot execution."""
import unittest
from patch_studio_sfx_overlay import patch

BASE = '''extends Control
const TankRig = preload("res://scripts/ui/TankVisualRig3D.gd")
var _v31_preview := false
func _ready():
    _construct()
    _display_role("tank")
func _title():
    pass
func _display_role(role: String) -> void:
    pass
func _set_damage(stage: int) -> void:
    TankDamage.apply_stage(model_root,stage)
func _play(kind):
    _animation = kind
    _animation_time = 0.0
    TankRig.pose(model_root,kind,0.0,Vector2i(1,-1))
func _process(ratio):
    TankRig.pose(model_root,_animation,ratio,Vector2i(1,-1))
func _construct():
    _pair("Mover",_play,
        "Detener",_stop_animation)
'''
HOOK = '    visibility_changed.connect(_sfx_preview_visibility_changed)\n'
HELPER = '''func _sfx_preview_visibility_changed() -> void:
    if not is_visible_in_tree():
        _sfx_preview_cancel()

'''
SOURCE = '''extends Control
const StudioSfxPlayer = preload("res://scripts/audio/SfxPlayerV1.gd")
var _studio_sfx_clock
var model_root
func _ready():
''' + HOOK + '''func _sfx_preview_begin(role,kind,seconds):
    pass
func _sfx_preview_tick(progress):
    pass
''' + HELPER + '''func _sfx_preview_cancel() -> void:
    pass
func _title():
    pass
'''


class VisibilityOverlayTest(unittest.TestCase):
    def test_hook_and_helper_exactly_once(self):
        out = patch(BASE, SOURCE)
        self.assertEqual(out.count(HOOK), 1)
        self.assertEqual(out.count(HELPER), 1)
        self.assertIn('    add_child(_studio_sfx_player)\n' + HOOK + '    _construct()', out)
        self.assertIn('    TankDamage.apply_stage(model_root,stage)', out)
        self.assertIn('    TankRig.pose(model_root,_animation,ratio,Vector2i(1,-1))\n    _sfx_preview_tick(ratio)', out)

    def test_missing_signal_hook(self):
        with self.assertRaisesRegex(ValueError, 'visibility contract incomplete'):
            patch(BASE, SOURCE.replace(HOOK, ''))

    def test_missing_helper(self):
        with self.assertRaisesRegex(ValueError, 'visibility contract incomplete'):
            patch(BASE, SOURCE.replace(HELPER, ''))

    def test_duplicate_source_contract(self):
        for invalid in (SOURCE.replace(HOOK, HOOK*2), SOURCE.replace(HELPER, HELPER*2)):
            with self.subTest(invalid=invalid), self.assertRaisesRegex(ValueError, 'visibility contract incomplete'):
                patch(BASE, invalid)

    def test_existing_hook_rejected(self):
        with self.assertRaisesRegex(ValueError, 'already has a visibility SFX hook'):
            patch(BASE.replace('func _ready():\n', 'func _ready():\n'+HOOK), SOURCE)

    def test_legacy_contract_preserved(self):
        out = patch(BASE, SOURCE.replace(HOOK, '').replace(HELPER, ''))
        self.assertNotIn('_sfx_preview_visibility_changed', out)
        self.assertIn('    _sfx_preview_tick(ratio)', out)

    def test_second_overlay_rejected(self):
        with self.assertRaisesRegex(ValueError, 'already contains an SFX contract'):
            patch(patch(BASE, SOURCE), SOURCE)


if __name__ == '__main__':
    unittest.main()
