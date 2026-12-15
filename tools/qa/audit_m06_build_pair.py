#!/usr/bin/env python3
"""Bind the exact M06 build receipts to the archived APK, without rebuilding."""
import argparse
import hashlib
import io
import json
from pathlib import Path
import re
import struct
import zipfile

from cryptography.hazmat.primitives.serialization.pkcs7 import load_der_pkcs7_certificates
from cryptography.hazmat.primitives import hashes

APK = 'TARVOKA-playable-emulator-qa.apk'
SOURCE = '7a7ad67dc21abfbe5dbdb742b3f58a8aaaf5b131'
TREE = '0928c3b96ab19ddc81765ff31877d5029f116d51'
APK_ZIP = 'b5afdde92cf21aee994e9e01536e4f0f7a61a17c1a4766c6892aaffb036fa27c'
BUILD_ZIP = '430853da2d5ecff3d7aebe0fbc29091b9ebfc1ef32037e04f563ced03aa74438'
APK_HASH = '4f02b01c8e87dff433986535fab78f5ab6d89c1cad858c3c697c7100e89ad0ce'
CERT = '5979c4d0d726d2a2964f1179082fb7f21dc1d083ecc145964b2ea14bf5ab6dd0'
NATIVE = {'lib/x86_64/libc++_shared.so', 'lib/x86_64/libgodot_android.so'}
SUITES = {
    'dialogs.log': 'PASS fifth embedded Home exit dialog fits safe area and system Back cancels without quitting',
    'command.log': 'PASS system Back cancels actual production quote only; stale confirmation denied',
    'back.log': 'PASS Android Back routing: one deferred navigation, cancel-only modals, unchanged battle and save bytes',
    'menus.log': 'PASS real safe menu transitions retain exactly one opaque screen',
    'command-safe.log': 'PASS safe command center four live tabs fit bottom and asymmetric cutout without changing battle or pending authority',
    'rebase.log': 'PASS real HUD viewport resize recovers native measurements without changing battle or saves',
    'composition.log': 'PASS composed command and Home dialogs consume Back before navigation across three inset transitions',
    'pending-reference.log': 'PASS pending order reference: cancellation, two real moves, uncommitted cold reset and save parity',
    'battle-reference.log': 'PASS active battle reference: real controls, three legal turns, manual and automatic save parity',
}


def need(ok, message):
    if not ok:
        raise ValueError(message)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def unpack(raw):
    with zipfile.ZipFile(io.BytesIO(raw)) as z:
        names = z.namelist()
        need(len(names) == len(set(names)) and z.testzip() is None, 'Invalid ZIP inventory or CRC')
        return {n: z.read(n) for n in names}


def verify(payload, evidence):
    need(set(payload) == {APK, APK+'.idsig', 'battle-reference.json', 'pending-reference.json',
                          'payload.sha256', 'source_commit.txt', 'source_tree.txt'}, 'Wrong payload inventory')
    for name, pin in (('source_commit.txt', SOURCE), ('source_tree.txt', TREE)):
        need(payload[name] == evidence[name] == (pin+'\n').encode(), 'Source mismatch: '+name)
    declared = {}
    for line in payload['payload.sha256'].decode().splitlines():
        digest, name = line.split()
        need(name not in declared and name in {APK, 'battle-reference.json', 'pending-reference.json'}, 'Wrong payload receipt')
        need(sha(payload[name]) == digest, 'Payload digest mismatch: '+name)
        declared[name] = digest
    need(set(declared) == {APK, 'battle-reference.json', 'pending-reference.json'} and declared[APK] == APK_HASH, 'Incomplete payload receipt')
    members = unpack(payload[APK])
    need(list(members) == evidence['entries.txt'].decode().splitlines(), 'APK inventory transcript mismatch')
    manifest = json.loads(evidence['binary-manifest.json'])
    need(manifest == {'status':'PASS', 'manifest_sha256':sha(members['AndroidManifest.xml']),
                      'package':'com.edwinrodri12.tarvoka.playableqa', 'target_sdk':36, 'debuggable':True,
                      'permissions':0, 'plugin':'org.godotengine.plugin.v2.TarvokaSafeInsets',
                      'class':'com.godot.game.TarvokaSafeInsets', 'production_approved':False,
                      'runtime_certified':False}, 'Manifest receipt mismatch')
    prep = json.loads(evidence['api36-preparation.json'])
    native = {n:sha(members[n]) for n in members if n.startswith('lib/')}
    need(set(native) == NATIVE and native == prep['native'], 'Native library receipt mismatch')
    for name in native:
        raw = members[name]
        need(raw[:6] == b'\x7fELF\x02\x01' and struct.unpack_from('<H', raw, 18)[0] == 62, 'Not ELF64 x86_64: '+name)
    need(prep['activity_patched_sha256'] == sha(evidence['api36-back-bridge.java']), 'Back bridge receipt mismatch')
    plugin = json.loads(evidence['api36-safe-insets-preparation.json'])
    java = evidence['java.log'].decode().splitlines()
    need(java.count('PASS real plugin source SHA256 '+plugin['source_sha256']) == 1, 'Plugin source receipt mismatch')
    need(plugin['plugin'] == manifest['plugin'] and plugin['class'] == manifest['class'] and plugin['production_approved'] is False, 'Plugin identity mismatch')
    signatures = evidence['signature.txt'].decode().splitlines()
    certs = load_der_pkcs7_certificates(members['META-INF/ANDROIDD.RSA'])
    need(len(certs) == 1 and certs[0].fingerprint(hashes.SHA256()).hex() == CERT, 'APK certificate record mismatch')
    need(all(s in signatures for s in ('Verifies', 'Number of signers: 1', 'Signer #1 certificate SHA-256 digest: '+CERT,
         'Verified using v2 scheme (APK Signature Scheme v2): true', 'Verified using v3 scheme (APK Signature Scheme v3): true')), 'Signature transcript mismatch')
    receipts = {}
    for name, expected in SUITES.items():
        text = evidence[name].decode()
        lines = text.splitlines()
        need(lines.count(expected) == lines.count('PASS isolated QA profile probe') == 1, 'Missing or repeated suite receipt: '+name)
        need(not re.search(r'SCRIPT ERROR:|Parse Error:|Assertion failed', text, re.I), 'Script failure: '+name)
        receipts[name] = sha(evidence[name])
    for name, count in (('driver.log',5),('menu-host.log',22),('installer.log',11),('installer-optimized.log',11),('binary-manifest-tests.log',8)):
        lines = evidence[name].decode().splitlines()
        need('OK' in lines and any(s.startswith(f'Ran {count} tests in ') for s in lines), 'Host test receipt mismatch: '+name)
    return {'status':'PASS', 'source':SOURCE, 'tree':TREE, 'apk_sha256':APK_HASH,
            'apk_members':len(members), 'apk_bytes':len(payload[APK]), 'native':native,
            'manifest_sha256':manifest['manifest_sha256'], 'certificate_record_sha256':CERT,
            'idsig_sha256':sha(payload[APK+'.idsig']), 'payload':declared, 'native_suite_logs':receipts,
            'host_test_runs':57, 'signature_transcript_matches_certificate_record':True,
            'independent_apk_signature_verified':False, 'runtime_certified':False,
            'production_approved':False}


def audit(apk_archive, build_archive):
    a, b = Path(apk_archive).read_bytes(), Path(build_archive).read_bytes()
    need(sha(a) == APK_ZIP and sha(b) == BUILD_ZIP, 'Archive pin mismatch')
    return verify(unpack(a), unpack(b))


if __name__ == '__main__':
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('apk_archive', type=Path)
    p.add_argument('build_archive', type=Path)
    a = p.parse_args()
    print(json.dumps(audit(a.apk_archive, a.build_archive), indent=2))
