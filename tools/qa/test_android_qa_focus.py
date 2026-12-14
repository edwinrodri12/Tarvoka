"""Host-only checks for foreground ownership."""
import unittest
from android_qa_focus import PACKAGE, foreground_component


COMPONENT = PACKAGE + '/com.godot.game.GodotApp'
ACTIVITY = 'topResumedActivity=ActivityRecord{1 u0 ' + COMPONENT + '} t9}'
WINDOW = 'mCurrentFocus=Window{2 u0 ' + COMPONENT + '}'


class FocusTests(unittest.TestCase):
    def test_duplicate_agreeing_activity_aliases_are_valid(self):
        activities = ACTIVITY + '\nResumedActivity: ActivityRecord{1 u0 ' + COMPONENT + '} t9}'
        self.assertEqual(foreground_component(activities, WINDOW), COMPONENT)

    def test_stale_or_foreign_activity_rejected(self):
        for raw in (ACTIVITY + '\ntopResumedActivity=other/.Home',
                    'not_topResumedActivity=' + COMPONENT,
                    'topResumedActivity=null',
                    ACTIVITY + '\nResumedActivity: ' + PACKAGE + '/.Other',
                    ACTIVITY.replace(PACKAGE, 'other.' + PACKAGE)):
            with self.subTest(raw=raw), self.assertRaisesRegex(ValueError, 'Game not resumed'):
                foreground_component(raw, WINDOW)

    def test_overlay_with_package_substring_is_not_focus(self):
        for name in ('Application Not Responding:', 'Application Error:', 'Splash Screen',
                     'Starting Window', 'ImmersiveModeConfirmation', 'Keyguard'):
            with self.subTest(name=name), self.assertRaisesRegex(ValueError, 'Game not focused'):
                foreground_component(ACTIVITY, f'mCurrentFocus=Window{{{name} {COMPONENT}}}')

    def test_multiple_focus_and_wrong_component_rejected(self):
        for raw in (WINDOW + '\n' + WINDOW, WINDOW + '\nmCurrentFocus=Window{other/.Home}',
                    'mCurrentFocus=null', WINDOW.replace('com.godot.game.GodotApp', '.Other'),
                    WINDOW.replace(PACKAGE, 'other.' + PACKAGE), 'not_mCurrentFocus=' + WINDOW):
            with self.subTest(raw=raw), self.assertRaisesRegex(ValueError, 'Game not focused'):
                foreground_component(ACTIVITY, raw)

    def test_existing_mock_format(self):
        self.assertEqual(foreground_component('mResumedActivity: ' + PACKAGE + '/.Game',
                                              'mCurrentFocus=Window{ ' + PACKAGE + '/.Game}'),
                         PACKAGE + '/.Game')


if __name__ == '__main__':
    unittest.main(verbosity=2)
