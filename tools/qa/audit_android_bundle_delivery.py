#!/usr/bin/env python3
"""Narrow Godot 4.3 install-time delivery policy for the TARVOKA AAB.
Manifest XML must come from the pinned bundletool dump of this same bundle.
No Play delivery, install or runtime certification.
"""
import hashlib
import json
import re
import xml.etree.ElementTree as ET
import zipfile

from audit_android_generated_universal import asset_hashes, inventory

DIST = '{http://schemas.android.com/apk/distribution}'
PACK = 'installTime'
MAX_XML = 2 * 1024 * 1024


def need(ok, message):
    if not ok:
        raise ValueError(message)


def delivery_policy(raw, package):
    need(isinstance(raw, bytes) and 0 < len(raw) <= MAX_XML, 'Invalid asset pack manifest size')
    try:
        text = raw.decode('utf-8')
    except UnicodeDecodeError as exc:
        raise ValueError('Expected UTF-8 asset pack manifest') from exc
    need('\0' not in text and not re.search(r'<!\s*(DOCTYPE|ENTITY)\b', text, re.I), 'Unsupported asset pack XML declaration')
    try:
        root = ET.fromstring(text)
    except ET.ParseError as exc:
        raise ValueError('Invalid asset pack manifest XML') from exc
    need(root.tag == 'manifest' and root.get('package') == package and root.get('split') == PACK, 'Wrong asset pack identity')
    modules = root.findall(DIST+'module')
    need(len(modules) == 1 and modules[0].get(DIST+'type') == 'asset-pack', 'Expected one asset-pack module')
    module = modules[0]
    deliveries = module.findall(DIST+'delivery')
    need(len(deliveries) == 1 and [n.tag for n in deliveries[0]] == [DIST+'install-time'], 'Expected unconditional install-time delivery')
    install = deliveries[0][0]
    need(len(install) <= 1 and all(n.tag == DIST+'removable' and n.get(DIST+'value') == 'false' and len(n) == 0 for n in install), 'Conditional or removable install-time delivery')
    fusing = module.findall(DIST+'fusing')
    need(len(fusing) <= 1 and (not fusing or fusing[0].get(DIST+'include') == 'true'), 'Asset pack explicitly excluded from fusing')
    return dict(module=PACK, delivery='install-time', package=package, manifest_sha256=hashlib.sha256(raw).hexdigest())


def asset_summary(rows, owners, size):
    canonical = json.dumps(rows, sort_keys=True, separators=(',', ':'), ensure_ascii=True).encode('ascii')
    counts = {module:sum(v==module for v in owners.values()) for module in sorted(set(owners.values()))}
    return dict(asset_entries=len(rows), asset_bytes=size, module_counts=counts,
                asset_inventory_sha256=hashlib.sha256(canonical).hexdigest())


def audit_delivery(path, raw, package):
    row = delivery_policy(raw, package)
    with zipfile.ZipFile(path) as z:
        names = inventory(z)
        modules = {n for n in names if re.fullmatch(r'[^/]+/manifest/AndroidManifest\.xml', n)}
        need(modules == {'base/manifest/AndroidManifest.xml', PACK+'/manifest/AndroidManifest.xml'}, 'Unexpected bundle module inventory')
        rows, owners, size = asset_hashes(z, True)
        row.update(asset_summary(rows, owners, size))
    return row
