#!/usr/bin/env python3
"""Validate public APK metadata after native launcher and signature checks."""
import argparse
import configparser
import hashlib
import json
import os
import pathlib
import re
import subprocess
import zipfile


def require(condition, message):
    if not condition:
        raise ValueError(message)


def qualified_activity(package, name):
    if name.startswith('.'):
        return package + name
    return name if '.' in name else package + '.' + name


def landscape_activity(xmltree, package, activity):
    """Read direct attributes of activity elements from aapt dump xmltree."""
    found = []
    stack = []
    for line in xmltree.splitlines():
        element = re.match(r'^(\s*)E: ([^\s(]+)', line)
        if element:
            depth = len(element.group(1))
            while stack and stack[-1][0] >= depth:
                stack.pop()
            parent = stack[-1][1] if stack else ''
            attrs = {}
            stack.append((depth, element.group(2), attrs))
            if element.group(2) == 'activity' and parent == 'application':
                found.append(attrs)
            continue
        attr = re.match(r'^\s*A: (android:[\w]+)(?:\(0x[0-9a-fA-F]+\))?=(.*)$', line)
        if attr and stack:
            key, value = attr.groups()
            require(key not in stack[-1][2], 'Duplicate manifest attribute: ' + key)
            stack[-1][2][key] = value
    matches = []
    for attrs in found:
        name = re.match(r'^"([^"]+)"', attrs.get('android:name', ''))
        if name and qualified_activity(package, name.group(1)) == activity:
            matches.append(attrs)
    require(len(matches) == 1, 'Launch activity missing or ambiguous in compiled manifest')
    orientation = matches[0].get('android:screenOrientation', '')
    require(re.fullmatch(r'\(type 0x10\)0x0+', orientation.strip()) is not None,
            'Compiled launch activity is not fixed landscape')
    exported = matches[0].get('android:exported', '')
    require(re.fullmatch(r'\(type 0x12\)0x(?:ffffffff|1)', exported.strip(), re.I) is not None,
            'Compiled launch activity is not exported')
    return 'landscape'


def single_signer_fingerprint(cert_text):
    """TARVOKA debug export uses exactly one signer; reject partial signer evidence."""
    rows = [line for line in cert_text.splitlines()
            if re.match(r"^\s*Signer #\d+ certificate SHA-256 digest:", line)]
    require(len(rows) == 1, 'Expected exactly one APK signer certificate fingerprint')
    match = re.fullmatch(r'Signer #1 certificate SHA-256 digest: ([0-9a-fA-F]{64})', rows[0])
    require(match is not None, 'Invalid or non-primary APK signer certificate fingerprint')
    return match.group(1).lower()


def verify_expected_signer(actual, expected):
    """Compare public SHA-256 fingerprints from independently obtained evidence."""
    require(isinstance(expected, str) and re.fullmatch(r'[0-9a-f]{64}', expected),
            'Invalid expected certificate fingerprint')
    require(actual == expected, 'APK signer differs from the prepared signing certificate')


def build_receipt(apk, preset_path, badging, xmltree, cert_text, env, source_commit,
                  expected_certificate_sha256=None):
    config = configparser.ConfigParser(interpolation=None, strict=True)
    config.read(preset_path)
    preset = config['preset.0.options']
    package_rows = re.findall(r"^package: name='([^']+)' versionCode='([^']+)' versionName='([^']*)'", badging, re.M)
    expected = (json.loads(preset['package/unique_name']), preset['version/code'], json.loads(preset['version/name']))
    require(package_rows == [expected], 'Compiled package ID/version differs from export preset')
    package, version_code, version_name = expected
    labels = re.findall(r"^application-label:'([^']*)'$", badging, re.M)
    require(labels == [json.loads(preset['package/name'])], 'Compiled application label differs from export preset')
    launches = re.findall(r"^launchable-activity: name='([^']+)'", badging, re.M)
    require(len(launches) == 1, 'Missing or ambiguous compiled launch activity')
    activity = qualified_activity(package, launches[0])
    orientation = landscape_activity(xmltree, package, activity)
    with zipfile.ZipFile(apk) as archive:
        names = archive.namelist()
        require(len(names) == len(set(names)), 'APK contains duplicate ZIP paths')
        require('AndroidManifest.xml' in names, 'APK has no compiled manifest')
        libs = [name for name in names if name.startswith('lib/') and name.endswith('.so')]
        require(all(re.fullmatch(r'lib/[^/]+/[^/]+\.so', name) for name in libs), 'Malformed native library path')
        abis = sorted({name.split('/')[1] for name in libs})
        require(abis == ['arm64-v8a'], 'APK must contain only ARM64 native libraries')
        require('lib/arm64-v8a/libgodot_android.so' in libs, 'APK is missing the Godot ARM64 runtime')
    certificate = single_signer_fingerprint(cert_text)
    if expected_certificate_sha256 is not None:
        verify_expected_signer(certificate, expected_certificate_sha256)
    mode = env.get('TARVOKA_SIGNING_MODE', '')
    require(mode in {'ephemeral', 'persistent'}, 'Unknown debug signing mode')
    event = env['GITHUB_EVENT_NAME']
    require(mode != 'persistent' or (event == 'workflow_dispatch' and env.get('GITHUB_REF') == 'refs/heads/main'),
            'Persistent signing reported outside authorized main dispatch')
    require(re.fullmatch(r'[0-9a-f]{40}', source_commit) is not None, 'Invalid source commit')
    with apk.open('rb') as handle:
        sha = hashlib.sha256()
        for chunk in iter(lambda: handle.read(1024 * 1024), b''):
            sha.update(chunk)
    return {
        'schema': 2, 'source_commit': source_commit,
        'run_id': env['GITHUB_RUN_ID'], 'run_attempt': env['GITHUB_RUN_ATTEMPT'], 'event': event,
        'package': package, 'version_code': int(version_code), 'version_name': version_name,
        'label': labels[0], 'launch_activity': activity, 'launch_orientation': orientation,
        'abis': abis, 'apk_bytes': apk.stat().st_size, 'apk_sha256': sha.hexdigest(),
        'certificate_sha256': certificate, 'debug_signing_mode': mode,
        'launcher_verified_pngs': 12, 'physical_android_validation': False,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--apk', type=pathlib.Path, required=True)
    parser.add_argument('--preset', type=pathlib.Path, required=True)
    parser.add_argument('--badging', type=pathlib.Path, required=True)
    parser.add_argument('--xmltree', type=pathlib.Path, required=True)
    parser.add_argument('--certificate', type=pathlib.Path, required=True)
    parser.add_argument('--expected-certificate-der', type=pathlib.Path, required=True,
                        help='Public DER certificate exported from the prepared keystore by keytool')
    parser.add_argument('--output', type=pathlib.Path, required=True)
    args = parser.parse_args()
    # Remove an old receipt before validation; never leave stale success.
    args.output.unlink(missing_ok=True)
    try:
        expected_der = args.expected_certificate_der.read_bytes()
        require(bool(expected_der), 'Prepared public certificate is empty')
        expected = hashlib.sha256(expected_der).hexdigest()
        receipt = build_receipt(args.apk, args.preset, args.badging.read_text(), args.xmltree.read_text(),
                                args.certificate.read_text(), os.environ,
                                subprocess.check_output(['git', 'rev-parse', 'HEAD'], text=True).strip(),
                                expected_certificate_sha256=expected)
        args.output.write_text(json.dumps(receipt, ensure_ascii=False, indent=2) + '\n')
    except (OSError, ValueError, KeyError, configparser.Error, zipfile.BadZipFile, subprocess.CalledProcessError) as exc:
        parser.exit(1, 'Android identity validation failed: ' + str(exc) + '\n')
    print('PASS APK signer matches the prepared public certificate')
    print('PASS Android package identity: manifest, fixed landscape launcher, ARM64-only, APK SHA-256 and public certificate')


if __name__ == '__main__':
    main()
