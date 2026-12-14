#!/usr/bin/env python3
"""Exact, narrow mapping of signed Android baseline-profile metadata into APK assets.
No generic asset exclusions: every extra byte must map to the signed AAB.
"""
import hashlib
import zipfile
from audit_api36_trial_splits import inventory, need

PREFIX='BUNDLE-METADATA/com.android.tools.build.profiles/'
TARGET='assets/dexopt/'
MAGIC={'baseline.prof':b'pro\0','baseline.profm':b'prm\0'}


def profiles(z):
    names=inventory(z)
    members={n for n in names if n.startswith(PREFIX) and not n.endswith('/')}
    if not members:return {}
    need(members=={PREFIX+n for n in MAGIC},'Unexpected baseline profile metadata inventory')
    rows={}
    for name,magic in MAGIC.items():
        item=z.getinfo(PREFIX+name)
        need(8<=item.file_size<=16*1024**2,'Invalid baseline profile size')
        raw=z.read(item)
        need(raw.startswith(magic),'Invalid baseline profile header')
        rows[TARGET+name]=hashlib.sha256(raw).hexdigest()
    return rows


def flatten(z,bundle):
    rows={}
    for n in inventory(z):
        if n.endswith('/'):continue
        if bundle:
            p=n.split('/',2)
            if len(p)!=3 or p[1]!='assets':continue
            need(p[0] in ('base','installTime'),'Unexpected asset module')
            key='assets/'+p[2]
        else:
            if not n.startswith('assets/'):continue
            key=n
        need(key not in rows,'Ambiguous flattened asset '+key)
        rows[key]=hashlib.sha256(z.read(n)).hexdigest()
    return rows


def compare_release_assets(aab,apk):
    with zipfile.ZipFile(aab) as a,zipfile.ZipFile(apk) as b:
        old,new=flatten(a,True),flatten(b,False);expected_profiles=profiles(a)
        need(bool(old) and not (old.keys()&expected_profiles.keys()),'Profile path collides with game asset')
        expected=old|expected_profiles
        missing=sorted(expected.keys()-new.keys());extra=sorted(new.keys()-expected.keys())
        changed=sorted(k for k in expected.keys()&new.keys() if expected[k]!=new[k])
        need(not missing and not extra and not changed,'Asset/profile parity differs: missing='+str(missing)+' extra='+str(extra)+' changed='+str(changed))
    return dict(status='PASS',asset_entries=len(old),asset_sha256=old,generated_profile_entries=len(expected_profiles),generated_profile_sha256=expected_profiles,apk_sha256=hashlib.sha256(apk.read_bytes()).hexdigest(),scope='Exact game assets plus authenticated baseline profile relocation; no Android runtime certification')
