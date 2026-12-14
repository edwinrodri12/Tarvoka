import unittest
from unittest.mock import Mock

from android_pending_back_action import BACK, EDGE, SWIPE, action_record, contract, dispatch, validate_contract, verify_edge_callback


class BackActionTests(unittest.TestCase):
    def test_legacy_touch_contract_unchanged(self):
        action = action_record('cancel_a', [.5, .5], '111')
        self.assertEqual(action, dict(name='cancel_a', physical=[1140, 540], pid='111'))
        adb = Mock(); dispatch(action, adb, lambda: '111')
        adb.assert_called_once_with('shell', 'input', 'tap', '1140', '540')
        self.assertEqual(contract(14), dict(schema=4, taps=14))
        validate_contract(dict(schema=4, taps=14, status='PASS'), 14)

    def test_back_only_replaces_cancel_a(self):
        action = action_record('cancel_a', [.5, .5], '111', True)
        self.assertEqual(action, dict(name='cancel_a', physical=None, pid='111', method=BACK))
        adb = Mock(); dispatch(action, adb, lambda: '111')
        adb.assert_called_once_with('shell', 'input', 'keyevent', 'KEYCODE_BACK')
        self.assertEqual(action_record('confirm_a', [.5, .5], '111', True),
                         action_record('confirm_a', [.5, .5], '111'))
        self.assertEqual(contract(14, True), dict(schema=5, taps=13, back_events=1, cancel_method=BACK))

    def test_mode_downgrade_and_count_mutation_refused(self):
        old, new = contract(14), contract(14, True)
        validate_contract(new, 14, True)
        for receipt, mode in [(old, True), (new, False), (dict(new, taps=14), True),
                              (dict(new, back_events=True), True), (dict(new, cancel_method='tap'), True),
                              (dict(old, back_events=0), False)]:
            with self.subTest(receipt=receipt, mode=mode), self.assertRaises(ValueError):
                validate_contract(receipt, 14, mode)

    def test_exact_edge_action(self):
        a=action_record("cancel_a",[.5,.5],"111",True,edge=True)
        self.assertEqual(a,dict(name="cancel_a",physical=None,pid="111",method=EDGE,swipe=list(SWIPE)))
        adb=Mock();dispatch(a,adb,lambda:"111")
        adb.assert_called_once_with("shell","input","touchscreen","swipe","1","540","340","540","450")
        self.assertEqual(contract(14,True,edge=True),dict(schema=6,taps=13,back_events=1,cancel_method=EDGE))
        for bad in (dict(a,swipe=[1,540,340,540,451]),dict(a,name="confirm_a"),dict(a,method=BACK)):
            adb=Mock()
            with self.assertRaises(ValueError):dispatch(bad,adb,lambda:"111")
            adb.assert_not_called()
        with self.assertRaises(ValueError):validate_contract(contract(14,True),14,True,edge=True)
        with self.assertRaises(ValueError):contract(14,False,edge=True)

    def test_edge_callback_exact(self):
        row="I/TARVOKA_BACK_BRIDGE( 111): committed"
        self.assertEqual(verify_edge_callback(row,"111"),1)
        for bad in ("",row+"\n"+row,row.replace("111","222"),row.replace("committed","cancelled")):
            with self.assertRaises(ValueError):verify_edge_callback(bad,"111")

    def test_wrong_pid_prevents_dispatch(self):
        for mode in (False, True):
            adb = Mock()
            with self.assertRaisesRegex(ValueError, 'Process changed'):
                dispatch(action_record('cancel_a', [.5, .5], '111', mode), adb, lambda: '222')
            adb.assert_not_called()

    def test_injected_method_or_non_cancel_action_rejected(self):
        expected = action_record('cancel_a', [.5, .5], '111', True)
        for action in (dict(expected, name='confirm_a'), dict(expected, method='KEYCODE_HOME'),
                       dict(expected, physical=[1, 2]), dict(expected, extra=True),
                       dict(action_record('confirm_a', [.5, .5], '111'), physical=[-1, 0])):
            adb = Mock()
            with self.subTest(action=action), self.assertRaises(ValueError):
                dispatch(action, adb, lambda: '111')
            adb.assert_not_called()

    def test_invalid_mode_and_points(self):
        for point, pid, mode in (([.5, .5], '0', True), ([0, .5], '111', True),
                                 ([True, .5], '111', False), ([.5, .5], '111', 1)):
            with self.subTest(point=point, pid=pid, mode=mode), self.assertRaises(ValueError):
                action_record('cancel_a', point, pid, mode)


if __name__ == '__main__':
    unittest.main(verbosity=2)
