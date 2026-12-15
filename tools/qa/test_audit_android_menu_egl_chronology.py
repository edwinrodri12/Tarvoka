"""Synthetic cumulative Android log fixtures."""
import unittest
from audit_android_menu_egl_chronology import cycles


def line(kind, pid='123'):
    tag, message = {'resume': ('Godot', 'OnResume: instance'), 'pause': ('Godot', 'OnPause: instance'),
                    'egl': ('GLThread', 'eglSwapBuffers failed: EGL_BAD_SURFACE')}[kind]
    return f'V/{tag}( {pid}): {message}\n'.encode()


def logs():
    a = line('resume')+line('pause')+line('egl')+line('resume')
    b = a+line('pause')+line('resume')+line('egl')
    c = b+line('pause')+line('egl')+line('resume')
    return [a, b, c]


class MenuChronologyTests(unittest.TestCase):
    def test_cumulative_events_count_once(self):
        row = cycles(logs(), '123')
        self.assertEqual(row['total_egl'], 3)
        self.assertEqual(row['cycles'], [dict(cycle=1, paused=1, after_resume=0),
                                         dict(cycle=2, paused=0, after_resume=1),
                                         dict(cycle=3, paused=1, after_resume=0)])

    def test_foreign_pid_ignored(self):
        self.assertEqual(cycles([line('egl', '456')+r for r in logs()], '123')['total_egl'], 3)

    def test_wrong_cycle_count(self):
        with self.assertRaisesRegex(ValueError, 'Expected three logs'):
            cycles(logs()[:2], '123')

    def test_missing_pause(self):
        a,b,c = logs()
        with self.assertRaisesRegex(ValueError, 'Unexpected lifecycle'):
            cycles([a,b,c.replace(line('pause'), b'', 1)], '123')

    def test_truncated_history(self):
        a,b,c = logs()
        with self.assertRaisesRegex(ValueError, 'history changed'):
            cycles([a,b,c.replace(line('egl'), b'', 1)], '123')

    def test_late_error_counted_in_previous_cycle(self):
        a,b,c = logs()
        b = a+line('egl')+b[len(a):]
        c = a+line('egl')+c[len(a):]
        row=cycles([a,b,c], '123')
        self.assertEqual(row['cycles'][0]['after_resume'], 1)
        self.assertEqual(row['total_egl'], 4)


if __name__ == '__main__':
    unittest.main()
