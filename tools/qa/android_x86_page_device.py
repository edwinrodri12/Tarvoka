#!/usr/bin/env python3
"""Read-only device/installation checks for the isolated x86_64 page-size trial.
No rooting, property changes, wiping, installation or device selection here.
The caller must provision a fresh emulator and set ANDROID_SERIAL explicitly.
"""
import re
from dataclasses import dataclass

PACKAGE = 'com.edwinrodri12.tarvoka.playableqa'
PRODUCTION = 'com.edwinrodri12.tarvoka'
RELEASE = 'com.edwinrodri12.tarvoka.releaseqa'


def require(ok, message):
    if not ok:
        raise ValueError(message)


@dataclass(frozen=True)
class DeviceContract:
    serial: str
    sdk: int
    page_size: int
    package: str = PACKAGE

    def __post_init__(self):
        require(self.package in (PACKAGE,RELEASE), 'Only known isolated QA packages permitted')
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
        require(not {'package:'+PACKAGE, 'package:'+RELEASE, 'package:'+PRODUCTION} & packages, 'Refusing existing QA or production package')

    def verify_installed(self, query, apk_sha256):
        require(isinstance(apk_sha256,str) and re.fullmatch(r'[0-9a-f]{64}',apk_sha256), 'Invalid APK digest')
        paths=query('shell','pm','path',self.package).splitlines()
        require(len(paths)==1 and re.fullmatch(r'package:/data/app/[A-Za-z0-9_~./=+-]+/base\.apk',paths[0]), 'Expected one installed QA base APK')
        path=paths[0][len('package:'):]
        require(all(x not in ('.','..') for x in path.split('/')[1:]), 'Unsafe installed APK path')
        dump=query('shell','dumpsys','package',self.package)
        require(re.findall(r'^\s*primaryCpuAbi=(\S+)\s*$',dump,re.M)==['x86_64'], 'Installed primary ABI is not x86_64')
        digest=query('shell','sha256sum',path).split()
        require(digest==[apk_sha256,path], 'Installed APK bytes differ from candidate')
        return dict(package=self.package,primary_abi='x86_64',installed_apk_path=path,installed_apk_sha256=apk_sha256)


def normalize_component(value):
    if not re.fullmatch(r'[\w.]+/[\w.$]+', value):
        return None
    package, activity = value.split('/', 1)
    return package + '/' + (package + activity if activity.startswith('.') else activity)


def boot_animation_finished(row):
    if row.get('boot_completed') != '1':
        return False
    if row.get('bootanim') == 'stopped':
        return True
    if row.get('bootanim') != '':
        return False
    # With -no-boot-anim, API36 can omit init.svc.bootanim entirely.
    # Do not interpret missing data as stopped. Require a positive disable
    # property and a nonempty, recognizable live process inventory.
    flags = row.get('bootanim_disabled')
    if not isinstance(flags,list) or len(flags)!=2 or '1' not in flags or any(v not in ('','1') for v in flags):
        return False
    processes = row.get('process_names','').splitlines()
    if not processes or processes[0].strip() != 'NAME':
        return False
    names = {p.strip().rsplit('/',1)[-1] for p in processes[1:] if p.strip()}
    return ('system_server' in names and 'surfaceflinger' in names
            and not {'bootanimation','bootanim'} & names)


def home_sample_valid(row, home):
    """A real provisioned launcher, no setup overlays, and a 4 GiB-class guest."""
    if not isinstance(row, dict) or not home:
        return False
    focus = re.findall(r'^\s*mCurrentFocus=(Window\{[^}\n]+\})\s*$', row.get('windows',''), re.M)
    if len(focus) != 1 or re.search(r'Application Not Responding|Application Error|Keyguard|Starting Window|Splash Screen', focus[0], re.I):
        return False
    components = re.findall(r'(?<![\w.])([\w.]+/[\w.$]+)(?![\w.$])', focus[0])
    memory = re.findall(r'^MemTotal:\s+([0-9]+)\s+kB\s*$', row.get('meminfo',''), re.M)
    return (len(components) == 1 and normalize_component(components[0]) == home
            and boot_animation_finished(row) and row.get('provisioned') == '1'
            and row.get('user_setup') == '1' and len(memory) == 1
            and int(memory[0]) >= 3 * 1024 * 1024)


def settle_after_install(query, wait_idle, out, sleep):
    """No dialog dismissal, package disabling, relaunch or input.
    Preserve original synchronization output and all samples on failure.
    """
    import json
    from pathlib import Path
    path = Path(out) / 'page-startup-preflight.json'
    receipt = dict(status='FAIL', broadcast_idle='', home=None, samples=[])
    def save():
        path.write_text(json.dumps(receipt, indent=2)+'\n')
    save()
    try:
        receipt['broadcast_idle'] = wait_idle()
        save()
        require(receipt['broadcast_idle'].splitlines()[-1:] == ['All broadcast queues are idle!'],
                'Experimental install broadcasts did not settle')
        resolved = query('shell','cmd','package','resolve-activity','--brief','-a',
                         'android.intent.action.MAIN','-c','android.intent.category.HOME').splitlines()
        home = normalize_component(resolved[-1]) if resolved else None
        require(home is not None, 'Unresolved home launcher')
        receipt['home'] = home
        stable = 0
        for _ in range(30):
            row = dict(windows=query('shell','dumpsys','window','displays'),
                       bootanim=query('shell','getprop','init.svc.bootanim'),
                       boot_completed=query('shell','getprop','sys.boot_completed'),
                       provisioned=query('shell','settings','get','global','device_provisioned'),
                       user_setup=query('shell','settings','get','secure','user_setup_complete'),
                       meminfo=query('shell','cat','/proc/meminfo'))
            if row['bootanim'] == '':
                row['bootanim_disabled'] = [query('shell','getprop',p) for p in
                    ('ro.boot.debug.sf.nobootanimation','debug.sf.nobootanimation')]
                row['process_names'] = query('shell','ps','-A','-o','NAME')
            receipt['samples'].append(row)
            stable = stable+1 if home_sample_valid(row,home) else 0
            if stable >= 3:
                receipt['status'] = 'PASS'
                save()
                return
            save()
            sleep(3)
        raise ValueError('Experimental launcher/setup/memory did not stabilize')
    except Exception as exc:
        receipt['error'] = str(exc)
        save()
        raise
