#!/usr/bin/env python3
"""Read-only device/installation checks for the isolated x86_64 page-size trial.
No rooting, property changes, wiping, installation or device selection here.
The caller must provision a fresh emulator and set ANDROID_SERIAL explicitly.
"""
import re
from dataclasses import dataclass

PACKAGE = 'com.edwinrodri12.tarvoka.playableqa'
PRODUCTION = 'com.edwinrodri12.tarvoka'


def require(ok, message):
    if not ok:
        raise ValueError(message)


@dataclass(frozen=True)
class DeviceContract:
    serial: str
    sdk: int
    page_size: int

    def __post_init__(self):
        require(isinstance(self.serial, str) and re.fullmatch(r'emulator-[0-9]+', self.serial), 'Expected explicitly selected local emulator')
        require(type(self.sdk) is int and self.sdk in (35, 36), 'Expected API 35 or 36')
        require(type(self.page_size) is int and self.page_size in (4096, 16384), 'Expected 4 or 16 KiB kernel pages')

    def inspect(self, query):
        """query returns actual adb stdout for the selected emulator."""
        def prop(name):
            return query('shell', 'getprop', name)
        row = dict(serial=query('get-serialno'), qemu=[prop('ro.kernel.qemu'), prop('ro.boot.qemu')],
                   sdk=prop('ro.build.version.sdk'), boot=prop('sys.boot_completed'),
                   machine=query('shell', 'uname', '-m'), abis=prop('ro.product.cpu.abilist'),
                   abis64=prop('ro.product.cpu.abilist64'), page_size=query('shell', 'getconf', 'PAGE_SIZE'),
                   fingerprint=prop('ro.build.fingerprint'),
                   linker_compat=prop('bionic.linker.16kb.app_compat.enabled'),
                   package_compat_disabled=prop('pm.16kb.app_compat.disabled'))
        require(row['serial'] == self.serial and '1' in row['qemu'], 'Refusing nonselected or nonemulated device')
        require(row['sdk'] == str(self.sdk) and row['boot'] == '1', 'Wrong API or boot incomplete')
        require(row['machine'] == 'x86_64' and row['abis'].split(',')[0] == 'x86_64' and row['abis64'].split(',')[0] == 'x86_64', 'Wrong native architecture')
        require(row['page_size'] == str(self.page_size), 'Wrong actual kernel page size')
        require(bool(row['fingerprint']) and '\n' not in row['fingerprint'], 'Missing build fingerprint')
        if self.page_size == 16384:
            require(row['linker_compat'] == 'false' and row['package_compat_disabled'] == 'true', '16 KiB compatibility fallback not explicitly disabled')
        return row

    def ensure_clean(self, query):
        # Include previously uninstalled packages so old player data cannot be reused.
        packages = set(query('shell', 'pm', 'list', 'packages', '-u').splitlines())
        require(not {'package:'+PACKAGE, 'package:'+PRODUCTION} & packages, 'Refusing existing QA or production package')

    def verify_installed(self, query, apk_sha256):
        require(isinstance(apk_sha256,str) and re.fullmatch(r'[0-9a-f]{64}',apk_sha256), 'Invalid APK digest')
        paths=query('shell','pm','path',PACKAGE).splitlines()
        require(len(paths)==1 and re.fullmatch(r'package:/data/app/[A-Za-z0-9_~./=+-]+/base\.apk',paths[0]), 'Expected one installed QA base APK')
        path=paths[0][len('package:'):]
        require(all(x not in ('.','..') for x in path.split('/')[1:]), 'Unsafe installed APK path')
        dump=query('shell','dumpsys','package',PACKAGE)
        require(re.findall(r'^\s*primaryCpuAbi=(\S+)\s*$',dump,re.M)==['x86_64'], 'Installed primary ABI is not x86_64')
        digest=query('shell','sha256sum',path).split()
        require(digest==[apk_sha256,path], 'Installed APK bytes differ from candidate')
        return dict(package=PACKAGE,primary_abi='x86_64',installed_apk_path=path,installed_apk_sha256=apk_sha256)
