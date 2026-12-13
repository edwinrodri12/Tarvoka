#!/usr/bin/env python3
"""Check a bundletool universal APK against a trusted preflight and exact AAB.

Local universal APK only, not Play-generated split APKs or device runtime.
The two certificate pins have separate roles: AAB upload and APK QA signer.
"""
import argparse
import hashlib
import json
import re
import subprocess
import tempfile
import zipfile
from pathlib import Path

from audit_android_release_receipts import fingerprint, receipt, require, sha256

MAX_APK = 512 * 1024 * 1024
NATIVE = re.compile(r'lib/(arm64-v8a|x86_64)/[^/]+\.so')


def inventory(z):
    names = z.namelist()
    require(len(names) == len(set(names)), 'Duplicate archive entry')
    require(all(n and not n.startswith('/') and '\\' not in n and '\x00' not in n and
                all(p not in ('', '.', '..') for p in n.rstrip('/').split('/')) for n in names), 'Unsafe archive path')
    return set(names)


def native_hashes(z, bundle):
    rows = {}
    for name in inventory(z):
        if not name.endswith('.so') or not (name.startswith('lib/') or '/lib/' in name):
            continue
        require(not bundle or name.startswith('base/lib/'), 'Feature-module native libraries are outside universal QA scope')
        key = name[5:] if bundle else name
        require(NATIVE.fullmatch(key) is not None, 'Unexpected native library path: ' + name)
        require(0 < z.getinfo(name).file_size <= MAX_APK, 'Invalid native library size')
        with z.open(name) as stream:
            rows[key] = hashlib.file_digest(stream, 'sha256').hexdigest()
    require({'lib/arm64-v8a/libgodot_android.so','lib/arm64-v8a/libc++_shared.so'} <= rows.keys(), 'Missing ARM64 runtime pair')
    return rows


def extract_universal(apks, dest):
    with zipfile.ZipFile(apks) as z:
        require(inventory(z) == {'toc.pb', 'universal.apk'}, 'Expected a single universal APK and toc.pb')
        require(0 < z.getinfo('toc.pb').file_size <= 2*1024*1024 and 0 < z.getinfo('universal.apk').file_size <= MAX_APK, 'Invalid APK set entry size')
        z.read('toc.pb')  # CRC verified; no claim of protobuf provenance.
        with z.open('universal.apk') as source, dest.open('xb') as target:
            while block := source.read(1024*1024):
                target.write(block)


def compare_payload(aab, apk):
    with zipfile.ZipFile(aab) as a, zipfile.ZipFile(apk) as b:
        old, new = native_hashes(a, True), native_hashes(b, False)
        require(old == new, 'Universal APK native inventory or bytes differ from AAB')
        require(all(b.getinfo(n).compress_type == zipfile.ZIP_STORED for n in new), 'Universal APK native libraries must be stored')
    return old


MAX_ASSET_TOTAL = 512 * 1024 * 1024
GAME_PACK = 'installTime'


def asset_hashes(z, bundle):
    """Flatten base + Godot's install-time pack; reject ambiguous merging."""
    names = inventory(z)
    rows, owners = {}, {}
    total = 0
    for name in sorted(names):
        if name.endswith('/'):
            continue
        if bundle:
            parts = name.split('/', 2)
            if len(parts) != 3 or parts[1] != 'assets':
                continue
            owner, _, relative = parts
            require(owner in ('base', GAME_PACK), 'Unsupported AAB asset module: '+owner)
            key = 'assets/'+relative
        else:
            if not name.startswith('assets/'):
                continue
            owner, key = 'universal', name
        require(key not in rows, 'Ambiguous merged asset: '+key)
        item = z.getinfo(name)
        total += item.file_size
        require(total <= MAX_ASSET_TOTAL, 'Asset inventory exceeds audit size limit')
        with z.open(item) as stream:
            rows[key] = hashlib.file_digest(stream, 'sha256').hexdigest()
        owners[key] = owner
    for key in ('assets/project.binary', 'assets/scenes/Main.tscn.remap'):
        require(key in rows and rows[key] != hashlib.sha256(b'').hexdigest(), 'Missing or empty game asset: '+key)
        if bundle:
            require(owners[key] == GAME_PACK, 'Godot entry point outside install-time asset pack: '+key)
    if bundle:
        require(GAME_PACK+'/manifest/AndroidManifest.xml' in names and z.getinfo(GAME_PACK+'/manifest/AndroidManifest.xml').file_size > 0, 'Missing install-time module manifest')
    prefix = owners['assets/scenes/Main.tscn.remap']+'/' if bundle else ''
    remap = z.getinfo(prefix+'assets/scenes/Main.tscn.remap')
    require(remap.file_size <= 4096, 'Oversized Main scene remap')
    raw = z.read(remap)
    match = re.fullmatch(rb'\[remap\]\n\npath="res://(\.godot/exported/[0-9]+/export-[a-f0-9]{32}-Main\.scn)"\n\x00?', raw)
    require(match is not None, 'Unexpected Main scene remap')
    target = 'assets/'+match[1].decode('ascii')
    require(target in rows and rows[target] != hashlib.sha256(b'').hexdigest(), 'Missing or empty compiled Main scene')
    if bundle:
        require(owners[target] == GAME_PACK, 'Compiled Main scene outside install-time asset pack')
    return rows, owners, total


def compare_game_assets(aab, apk):
    """Require every flattened asset, not just native code, to survive."""
    with zipfile.ZipFile(aab) as a, zipfile.ZipFile(apk) as b:
        old, owners, size = asset_hashes(a, True)
        new, _, new_size = asset_hashes(b, False)
    require(old == new and size == new_size, 'Universal APK asset inventory or bytes differ from AAB')
    from audit_android_bundle_delivery import asset_summary
    summary = asset_summary(old, owners, size)
    return dict(entries=len(old), bytes=size, module_counts=summary['module_counts'],
                inventory_sha256=summary['asset_inventory_sha256'], sha256=old)


def signing_report(text, pin):
    require(fingerprint(pin), 'Invalid independent APK signer pin')
    rows = re.findall(r'^Signer #1 certificate SHA-256 digest: ([0-9a-f]{64})\s*$', text, re.M)
    require(rows == [pin] and re.findall(r'^Number of signers: (\d+)\s*$', text, re.M) == ['1'], 'Unexpected APK signer certificate or count')
    require(re.findall(r'^Verified using v2 scheme \(APK Signature Scheme v2\): (true|false)\s*$', text, re.M) == ['true'], 'APK v2 signature not verified')
    return pin


def run_tool(path, *args):
    result = subprocess.run([str(path), *map(str,args)], check=True, capture_output=True, text=True, timeout=180)
    return result.stdout


def audit(candidate, apks, jar, jar_pin, upload_pin, apk_pin, previous, preflight, sdk_tools):
    from verify_android_release_execution import verify
    from audit_android_release_candidate import binary_manifest, manifest_policy, MAX_MANIFEST
    from audit_android_16k_pages import audit as alignment
    candidate, apks, jar, preflight, sdk_tools = map(Path, (candidate, apks, jar, preflight, sdk_tools))
    require(candidate.suffix == '.aab' and apks.suffix == '.apks', 'Expected AAB and APKS inputs')
    require(fingerprint(apk_pin) and apk_pin != upload_pin, 'Use a separate disposable APK signing certificate')
    tools = {name: sdk_tools/name for name in ('apksigner', 'zipalign')}
    require(all(p.is_file() for p in tools.values()), 'Expected trusted Android SDK build-tools directory')
    tool_hashes = {name:sha256(p) for name,p in tools.items()}
    set_hash = sha256(apks)
    bound = verify(candidate, jar, upload_pin, jar_pin, previous, preflight)
    static, static_sha = receipt(preflight/'release-preflight.json')
    require(static_sha == bound['receipts']['release-preflight.json'], 'Static receipt changed')
    with tempfile.TemporaryDirectory(prefix='tarvoka-universal-') as temp:
        apk = Path(temp)/'universal.apk'
        extract_universal(apks, apk)
        apk_hash = sha256(apk)
        native = compare_payload(candidate, apk)
        assets = compare_game_assets(candidate, apk)
        delivery = static['game_delivery']
        require(assets['entries'] == delivery['asset_entries'] and assets['bytes'] == delivery['asset_bytes']
                and assets['module_counts'] == delivery['module_counts'] and assets['inventory_sha256'] == delivery['asset_inventory_sha256']
                and assets['inventory_sha256'] == bound['game_asset_inventory_sha256'], 'Universal assets differ from trusted preflight')
        require({'base/'+n for n in native} == set(static['native_libraries']), 'Native receipts differ from actual bundle inventory')
        with zipfile.ZipFile(apk) as z:
            require('AndroidManifest.xml' in inventory(z) and z.getinfo('AndroidManifest.xml').file_size <= MAX_MANIFEST, 'Missing or oversized APK manifest')
            require(z.testzip() is None, 'Invalid APK CRC')
            manifest = manifest_policy(binary_manifest(z.read('AndroidManifest.xml')), previous)
        require(manifest == static['manifest'] and manifest['issues'] == [], 'Universal APK manifest policy differs from AAB')
        report = alignment(apk.read_bytes())
        require(report['status'] == 'PASS' and report['apk_sha256'] == apk_hash and set(report['libraries']) == set(native), 'Universal APK ELF/ZIP alignment failed')
        require(all(row['zip_storage']=='stored' and row['zip_aligned'] is True for row in report['libraries'].values()), 'Universal APK native ZIP offsets not aligned')
        signing_report(run_tool(tools['apksigner'], 'verify','--verbose','--print-certs',apk), apk_pin)
        run_tool(tools['zipalign'], '-c','-P','16','4',apk)
        require(sha256(apk) == apk_hash, 'Universal APK changed during audit')
    require(sha256(candidate)==bound['aab_sha256'] and sha256(apks)==set_hash and sha256(jar)==jar_pin, 'Input changed during audit')
    require(sha256(preflight/'execution.json') == bound['execution_sha256'] and all(sha256(preflight/n)==h for n,h in bound['receipts'].items()), 'Preflight receipts changed during audit')
    require(tool_hashes == {name:sha256(p) for name,p in tools.items()}, 'SDK tool changed during audit')
    return dict(schema=1,status='PASS',aab_sha256=bound['aab_sha256'],apks_sha256=set_hash,apk_sha256=apk_hash,
                preflight_execution_sha256=bound['execution_sha256'],apk_qa_certificate_sha256=apk_pin,
                manifest=manifest,native_sha256=native,game_assets=assets,alignment=report,sdk_tool_files_sha256=tool_hashes,
                scope='Local universal APK only; no APK-set provenance, Play split delivery or runtime approval')


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('candidate',type=Path);p.add_argument('apks',type=Path)
    for arg in ('bundletool','preflight','sdk-tools'):p.add_argument('--'+arg,required=True,type=Path)
    for arg in ('bundletool-sha256','upload-certificate-sha256','apk-qa-certificate-sha256'):p.add_argument('--'+arg,required=True)
    p.add_argument('--previous-version-code',required=True,type=int)
    a=p.parse_args()
    try:
        print(json.dumps(audit(a.candidate,a.apks,a.bundletool,a.bundletool_sha256,a.upload_certificate_sha256,a.apk_qa_certificate_sha256,a.previous_version_code,a.preflight,a.sdk_tools),indent=2))
    except (OSError,ValueError,KeyError,TypeError,zipfile.BadZipFile,subprocess.SubprocessError) as exc:
        p.exit(1,'Universal APK audit failed: '+str(exc)+'\n')


if __name__=='__main__':main()
