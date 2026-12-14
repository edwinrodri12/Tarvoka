import unittest

from android_16k_device_preflight import PACKAGE, adb_reader, inspect


def fake(**overrides):
    rows = {
        ('get-state',): 'device',
        ('shell', 'getconf', 'PAGE_SIZE'): '16384',
        ('shell', 'getprop', 'ro.build.version.sdk'): '35',
        ('shell', 'getprop', 'ro.product.cpu.abilist'): 'arm64-v8a,armeabi-v7a',
        ('shell', 'uname', '-m'): 'aarch64',
        ('shell', 'getprop', 'ro.kernel.qemu'): '',
        ('shell', 'getprop', 'ro.boot.qemu'): '0',
        ('shell', 'am', 'get-current-user'): '0',
        ('shell', 'pm', 'list', 'users'): 'Users:\n UserInfo{0:Owner:13} running\n UserInfo{10:Work:30}',
        ('shell', 'pm', 'list', 'packages', '--user', '0', '-u', PACKAGE): '',
        ('shell', 'pm', 'list', 'packages', '--user', '10', '-u', PACKAGE): '',
    }
    aliases = {'page': ('shell', 'getconf', 'PAGE_SIZE'), 'machine': ('shell', 'uname', '-m'),
               'sdk': ('shell', 'getprop', 'ro.build.version.sdk'), 'abi': ('shell', 'getprop', 'ro.product.cpu.abilist'),
               'user': ('shell', 'am', 'get-current-user'), 'state': ('get-state',),
               'work': ('shell', 'pm', 'list', 'packages', '--user', '10', '-u', PACKAGE),
               'qemu': ('shell', 'getprop', 'ro.kernel.qemu')}
    for key, value in overrides.items():
        rows[aliases[key]] = value
    return lambda *args: rows[args]


class DevicePreflightTests(unittest.TestCase):
    def test_eligible_is_not_runtime(self):
        r = inspect(fake())
        self.assertTrue(r['eligible_for_separate_lab_review'])
        self.assertFalse(r['runtime_certified'])
        self.assertFalse(r['device_modified'])

    def test_4k_or_wrong_arch_or_old_sdk(self):
        r = inspect(fake(page='4096', machine='x86_64', abi='x86_64', sdk='34'))
        self.assertEqual(set(r['blockers']), {'device_page_size_not_16k', 'device_not_native_arm64', 'device_below_api35_lab_policy'})

    def test_package_on_secondary_user_blocks(self):
        r = inspect(fake(work='package:'+PACKAGE))
        self.assertEqual(r['package_registered_user_ids'], [10])
        self.assertFalse(r['eligible_for_separate_lab_review'])

    def test_similar_package_does_not_block(self):
        self.assertTrue(inspect(fake(work='package:'+PACKAGE+'.other'))['eligible_for_separate_lab_review'])

    def test_malformed_responses_fail_closed(self):
        for changes in ({'page':'unknown'}, {'user':'42'}, {'state':'offline'}, {'work':'error: permission denied'}, {'qemu':'unknown'}):
            with self.subTest(changes=changes), self.assertRaises(ValueError):
                inspect(fake(**changes))

    def test_emulator_flag_is_recorded_not_physical_claim(self):
        self.assertTrue(inspect(fake(qemu='1'))['emulator_flag_reported'])

    def test_explicit_serial_required(self):
        for serial in ('', '-d', 'bad serial'):
            with self.assertRaises(ValueError):
                adb_reader(serial)


if __name__ == '__main__':
    unittest.main(verbosity=2)
