#!/usr/bin/env python3
"""Inventory documented artistic approvals and reconcile offline listening notes.

This read-only audit never approves a track, edits masters or authorizes release.
"""
import argparse
import hashlib
import json
from pathlib import Path
import re

APPROVAL = 'tools/music/ost43_sources/estandarte_v3/manifest_approved.json'
APPROVAL_SHA = 'e4b9f6f7750448dab7629620211b69519672c648bd2f22c77a4239b1f96732b9'
APPROVED_IDS = {'estandarte_de_acero_v3', 'estandarte_de_acero_v3_battle'}


def require(ok, message):
    if not ok:
        raise ValueError(message)


def digest(raw):
    return hashlib.sha256(raw).hexdigest()


def unique_object(pairs):
    result = {}
    for key, value in pairs:
        require(key not in result, 'Duplicate JSON key: '+key)
        result[key] = value
    return result


def read_json(path, limit=1024*1024):
    require(path.is_file() and not path.is_symlink() and path.stat().st_size <= limit, 'Invalid JSON input: '+str(path))
    return json.loads(path.read_text(encoding='utf-8'), object_pairs_hook=unique_object)


def catalog(repo):
    root = repo/'assets/audio/music'
    manifest = read_json(root/'soundtrack_manifest.json')
    tracks = manifest['tracks']
    by_id = {t['id']: t for t in tracks}
    require(len(tracks) == len(by_id) == 43, 'Expected 43 unique tracks')
    pins = {}
    for line in (repo/'docs/OST43_MASTERS.sha256').read_text(encoding='utf-8').splitlines():
        if not line:
            continue
        m = re.fullmatch(r'([0-9a-f]{64})  assets/audio/music/([a-z0-9_]+)\.ogg', line)
        require(m is not None and m[2] not in pins, 'Invalid canonical checksum list')
        pins[m[2]] = m[1]
    require(set(by_id) == set(pins) == {p.stem for p in root.glob('*.ogg')}, 'Original track inventory mismatch')
    for name, t in by_id.items():
        f = root/(name+'.ogg')
        require(not f.is_symlink() and f.is_file() and f.stat().st_size == t['bytes'] and digest(f.read_bytes()) == pins[name] == t['sha256'], 'Original master mismatch: '+name)
    return by_id


def documented(repo, tracks):
    p = repo/APPROVAL
    require(p.is_file() and not p.is_symlink() and digest(p.read_bytes()) == APPROVAL_SHA, 'Documented approval record changed; review provenance explicitly')
    approval = read_json(p)
    require(approval['approval'] == '2026-12-14' and approval['status'].startswith('artistic approval;'), 'Unexpected approval record')
    rows = approval['assets']
    require(set(rows) == {'assets/audio/music/'+name+'.ogg' for name in APPROVED_IDS}, 'Approval inventory mismatch')
    # The archive applies to exact audio bytes, even when the route ID
    # is kept for compatibility with saved games and the director.
    return {name: approval['approval'] for name in APPROVED_IDS
            if rows['assets/audio/music/'+name+'.ogg']['sha256'] == tracks[name]['sha256']}


def observations(path, tracks):
    data = read_json(path, 512*1024)
    require(type(data) is dict and set(data) == {'schema','scope','reviews'} and type(data['schema']) is int and data['schema'] == 1 and data['scope'] == 'manual listening', 'Unsupported listening report')
    rows = data['reviews']
    require(type(rows) is list and len(rows) <= 43, 'Invalid review count')
    result = {}
    for row in rows:
        require(type(row) is dict and set(row) == {'id','sha256','verdict','notes'}, 'Invalid review fields')
        name = row['id']
        require(type(name) is str and name in tracks and name not in result, 'Unknown or duplicate reviewed track')
        require(row['sha256'] == tracks[name]['sha256'], 'Stale reviewed master: '+name)
        require(type(row['verdict']) is str and row['verdict'] in ('','aprobado','revisar'), 'Invalid listening verdict')
        require(type(row['notes']) is str and len(row['notes']) <= 4000 and '\x00' not in row['notes'], 'Invalid listening notes')
        result[name] = {'verdict':row['verdict'], 'notes':row['notes']}
    return result


def audit(repo, reviews=None):
    tracks = catalog(repo)
    dates = documented(repo, tracks)
    notes = observations(reviews, tracks) if reviews is not None else {}
    rows = []
    for name, t in tracks.items():
        approved = name in dates
        observation = notes.get(name, {'verdict':'','notes':''})
        rows.append({'id':name, 'title':t['title'], 'category':t['category'], 'context':t['context'], 'sha256':t['sha256'],
                     'seconds':t['seconds'], 'loop':t['loop'], 'artistic_status':'documented_approval' if approved else 'pending_documented_approval',
                     'approval_date':dates.get(name), 'listening_observation':observation,
                     'review_conflict':approved and observation['verdict']=='revisar'})
    return {'schema':1,'scope':'Documented approval inventory and unverified listening observations; no release authorization',
            'approval_record':APPROVAL,'approval_record_sha256':APPROVAL_SHA,'track_count':43,
            'documented_approved':len(dates),'pending_documented_approval':43-len(dates),
            'listening_observations':len(notes),'pending_listening_verdict':sum(not r['listening_observation']['verdict'] and r['artistic_status']!='documented_approval' for r in rows),
            'flagged_for_review':sum(r['listening_observation']['verdict']=='revisar' for r in rows),
            'release_authorized':False,'tracks':rows}


if __name__ == '__main__':
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('repo',type=Path); p.add_argument('--reviews',type=Path); p.add_argument('--output',type=Path,required=True)
    a = p.parse_args()
    result = audit(a.repo.resolve(),a.reviews)
    with a.output.open('x',encoding='utf-8') as f:
        json.dump(result,f,ensure_ascii=False,indent=2); f.write('\n')
    print(f"PASS OST43 review inventory: {result['documented_approved']} documented, {result['pending_documented_approval']} pending; no new approval")
