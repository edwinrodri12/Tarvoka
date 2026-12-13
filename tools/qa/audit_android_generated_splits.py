#!/usr/bin/env python3
"""Local ARM64 split APK gate, not Play delivery or device certification."""
import argparse
import hashlib
import json
import re
import subprocess
import tempfile
import zipfile
from pathlib import Path

from audit_android_16k_pages import load_segments, local_data_offset, PAGE
from audit_android_bundle_delivery import asset_summary
from audit_android_generated_universal import (asset_hashes, inventory, native_hashes,
    signing_report, run_tool, MAX_APK, MAX_ASSET_TOTAL)
from audit_android_release_candidate import binary_manifest, manifest_policy, MAX_MANIFEST, ANDROID
from audit_android_release_receipts import fingerprint, receipt, require, sha256, unique_object, reject_constant
from verify_android_release_execution import verify


def device_spec(raw, minimum):
    require(len(raw) <= 16384, 'Oversized device spec')
    row = json.loads(raw, object_pairs_hook=unique_object, parse_constant=reject_constant)
    require(isinstance(row, dict) and set(row) == {'supportedAbis','supportedLocales','screenDensity','sdkVersion'}, 'Expected simple ARM64 device spec')
    require(row['supportedAbis'] == ['arm64-v8a'], 'Expected ARM64-only selection')
    locales = row['supportedLocales']
    require(isinstance(locales,list) and 0 < len(locales) <= 10 and all(isinstance(s,str) and re.fullmatch(r'[a-zA-Z0-9-]{2,35}',s) for s in locales) and len(set(locales)) == len(locales), 'Invalid locales')
    require(type(row['screenDensity']) is int and 120 <= row['screenDensity'] <= 1000, 'Invalid screen density')
    require(type(row['sdkVersion']) is int and max(minimum,23) <= row['sdkVersion'] <= 36, 'SDK outside trial policy')
    return row


def archive_members(apks):
    with zipfile.ZipFile(apks) as z:
        names = inventory(z)
        require('toc.pb' in names and 0 < z.getinfo('toc.pb').file_size <= 16*1024**2, 'Missing APK set TOC')
        z.read('toc.pb')
        require(len(names) <= 512 and sum(i.file_size for i in z.infolist()) <= 2*1024**3, 'APK set size limit')
        result = {}
        for n in names:
            if not n.endswith('.apk'): continue
            require(0 < z.getinfo(n).file_size <= MAX_APK, 'Invalid APK member size')
            with z.open(n) as f: digest = hashlib.file_digest(f,'sha256').hexdigest()
            result.setdefault((Path(n).name,digest),[]).append(n)
        require(bool(result), 'No APK set members')
        return result


def collect(candidate, paths, expected_manifest, previous, parser=binary_manifest):
    """Check exact native and asset ownership across a selected split set."""
    with zipfile.ZipFile(candidate) as z:
        expected, owners, expected_size = asset_hashes(z, True)
        native_all = native_hashes(z, True)
        native_expected = {n:h for n,h in native_all.items() if n.startswith('lib/arm64-v8a/')}
    assets, asset_owners, native, splits, size = {}, {}, {}, {}, 0
    ns = '{'+ANDROID+'}'
    for path in paths:
        raw = path.read_bytes()
        require(0 < len(raw) <= MAX_APK, 'Selected APK size limit')
        with zipfile.ZipFile(path) as z:
            names = inventory(z)
            require(z.testzip() is None and 'AndroidManifest.xml' in names and z.getinfo('AndroidManifest.xml').file_size <= MAX_MANIFEST, 'Invalid selected APK')
            root = parser(z.read('AndroidManifest.xml'))
            require(root.tag == 'manifest' and root.get('package') == expected_manifest['package'] and root.get(ns+'versionCode') == str(expected_manifest['version_code']), 'Split package or version mismatch')
            split = root.get('split','')
            require(split not in splits and (not split or re.fullmatch(r'(?:config\.[A-Za-z0-9_]+|installTime(?:\.config\.[A-Za-z0-9_]+)?)',split)), 'Unexpected or duplicate split identity')
            require(root.get('configForSplit','') == ('installTime' if split.startswith('installTime.config.') else ''), 'Wrong config split attachment')
            if not split:
                require(manifest_policy(root,previous) == expected_manifest and expected_manifest['issues'] == [], 'Base split manifest mismatch')
            owner = 'installTime' if split.startswith('installTime') else 'base'
            for n in sorted(names):
                if n.endswith('/'): continue
                if n.startswith('assets/'):
                    require(n not in assets, 'Duplicate selected asset: '+n)
                    size += z.getinfo(n).file_size
                    require(size <= MAX_ASSET_TOTAL, 'Selected asset size limit')
                    with z.open(n) as f: assets[n] = hashlib.file_digest(f,'sha256').hexdigest()
                    asset_owners[n] = owner
                elif n.startswith('lib/') and n.endswith('.so'):
                    require(owner == 'base' and n in native_expected and n not in native, 'Unexpected or duplicate selected native: '+n)
                    item = z.getinfo(n)
                    require(item.compress_type == zipfile.ZIP_STORED and local_data_offset(raw,item)%PAGE == 0, 'Selected native ZIP alignment failed')
                    data = z.read(item)
                    segments = load_segments(data,183)
                    require(all(s['aligned'] for s in segments), 'Selected native ELF alignment failed')
                    native[n] = hashlib.sha256(data).hexdigest()
            splits[split] = dict(file=path.name, sha256=hashlib.sha256(raw).hexdigest(), owner=owner)
    require('' in splits and 'installTime' in splits, 'Missing base or install-time master split')
    require(assets == expected and asset_owners == owners and size == expected_size, 'Split assets or module ownership differ from AAB')
    require(native == native_expected, 'Selected native payload differs from AAB')
    return dict(splits=splits,native_sha256=native,bundle_native_inventory=sorted('base/'+n for n in native_all),game_assets=asset_summary(assets,asset_owners,size))


def audit(candidate, apks, spec, jar, jar_pin, upload_pin, apk_pin, previous, preflight, sdk_tools):
    candidate,apks,spec,jar,preflight,sdk_tools = map(Path,(candidate,apks,spec,jar,preflight,sdk_tools))
    require(candidate.suffix=='.aab' and apks.suffix=='.apks' and fingerprint(apk_pin) and apk_pin!=upload_pin, 'Expected AAB/APKS and separate QA signer')
    tools = {n:sdk_tools/n for n in ('apksigner','zipalign')}
    require(all(p.is_file() for p in tools.values()), 'Expected trusted SDK tools')
    tool_hashes = {n:sha256(p) for n,p in tools.items()}
    bound = verify(candidate,jar,upload_pin,jar_pin,previous,preflight)
    static, static_hash = receipt(preflight/'release-preflight.json')
    require(static_hash == bound['receipts']['release-preflight.json'], 'Static receipt changed')
    raw_spec = spec.read_bytes(); selection = device_spec(raw_spec,static['manifest']['min_sdk'])
    set_hash = sha256(apks); members = archive_members(apks)
    with tempfile.TemporaryDirectory(prefix='tarvoka-splits-') as tmp:
        root=Path(tmp); out=root/'selected'; out.mkdir(); spec_copy=root/'device.json';spec_copy.write_bytes(raw_spec)
        run_tool('java','-jar',jar,'extract-apks','--apks='+str(apks.resolve()),'--output-dir='+str(out),'--device-spec='+str(spec_copy))
        paths=sorted(out.iterdir())
        require(1 < len(paths) <= 64 and all(p.is_file() and not p.is_symlink() and p.suffix=='.apk' and p.stat().st_size<=MAX_APK for p in paths), 'Unexpected extracted split inventory')
        selected={p.name:sha256(p) for p in paths}
        require(all(len(members.get((n,h),[]))==1 for n,h in selected.items()), 'Extracted APK is not a unique exact set member')
        row=collect(candidate,paths,static['manifest'],previous)
        require(row['bundle_native_inventory']==sorted(static['native_libraries']), 'Native inventory differs from trusted preflight')
        delivery=static['game_delivery']
        require(all(row['game_assets'][k]==delivery[k] for k in ('asset_entries','asset_bytes','module_counts','asset_inventory_sha256')) and row['game_assets']['asset_inventory_sha256']==bound['game_asset_inventory_sha256'], 'Split assets differ from trusted preflight')
        for p in paths:
            signing_report(run_tool(tools['apksigner'],'verify','--verbose','--print-certs',p),apk_pin)
            run_tool(tools['zipalign'],'-c','-P','16','4',p)
        require(selected=={p.name:sha256(p) for p in paths}, 'Selected APK changed during audit')
    require(sha256(candidate)==bound['aab_sha256'] and sha256(apks)==set_hash and sha256(jar)==jar_pin and spec.read_bytes()==raw_spec, 'Input changed during audit')
    require(sha256(preflight/'execution.json')==bound['execution_sha256'] and all(sha256(preflight/n)==h for n,h in bound['receipts'].items()), 'Preflight receipts changed during audit')
    require(tool_hashes=={n:sha256(p) for n,p in tools.items()}, 'SDK tool changed during audit')
    return dict(schema=1,status='PASS',aab_sha256=bound['aab_sha256'],apks_sha256=set_hash,
                preflight_execution_sha256=bound['execution_sha256'],apk_qa_certificate_sha256=apk_pin,
                device_spec=selection,device_spec_sha256=hashlib.sha256(raw_spec).hexdigest(),sdk_tool_files_sha256=tool_hashes,
                scope='Selected local ARM64 split payload and signatures only; no Play provenance, install or runtime',**row)


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('candidate',type=Path);p.add_argument('apks',type=Path)
    for arg in ('device-spec','bundletool','preflight','sdk-tools'):p.add_argument('--'+arg,required=True,type=Path)
    for arg in ('bundletool-sha256','upload-certificate-sha256','apk-qa-certificate-sha256'):p.add_argument('--'+arg,required=True)
    p.add_argument('--previous-version-code',required=True,type=int)
    a=p.parse_args()
    try:
        print(json.dumps(audit(a.candidate,a.apks,a.device_spec,a.bundletool,a.bundletool_sha256,a.upload_certificate_sha256,a.apk_qa_certificate_sha256,a.previous_version_code,a.preflight,a.sdk_tools),indent=2))
    except (OSError,ValueError,KeyError,TypeError,zipfile.BadZipFile,subprocess.SubprocessError) as exc:
        p.exit(1,'Selected split audit failed: '+str(exc)+'\n')


if __name__=='__main__':main()
