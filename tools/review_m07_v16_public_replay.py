"""Verify the public M07 replay against its own predeployment build.

Use artifacts from the SAME deployment run, not a pre-merge PR build.
The manifest and PCK must be independently fetched from the official site.
This offline audit cannot itself attest when or where they were fetched.
"""
import argparse
import json
from pathlib import Path
from urllib.parse import urlsplit

from review_m07_v16_package import MAX_PACK, SOURCES, need, sha, unique_json, verify_candidate
from review_m07_v16_release_link import CASES, PROFILE, archive, check_browser


def rows_by_case(z):
    rows = unique_json(b'{"rows":' + z.read('report.json') + b'}')['rows']
    need(isinstance(rows, list) and len(rows) == 4, 'browser case count')
    result = {}
    for row in rows:
        case = tuple(row[k] for k in ('width', 'height', 'stage'))
        need(case in CASES and case not in result, 'browser case inventory')
        result[case] = row
    return result


def audit_public(pre, public, manifest_path, pack_path, commit):
    manifest_path, pack_path = Path(manifest_path), Path(pack_path)
    need(0 < manifest_path.stat().st_size <= 65536, 'manifest size')
    need(100 <= pack_path.stat().st_size <= MAX_PACK, 'PCK size')
    served = unique_json(manifest_path.read_bytes())
    with archive(*pre) as before, archive(*public) as after:
        expected = unique_json(before.read('studio-version.json'))
        need(served == expected, 'served manifest differs from tested deployment')
        need(served.get('m07_inspection_profile') == PROFILE, 'wrong public inspection profile')
        source_hashes = {p: sha(before.read(p)) for p in SOURCES}
        identity = dict(m07_inspection_revision='V1.6', m07_inspection_status='EN REVISION',
                        m07_inspection_profile=PROFILE, m07_inspection_sources_sha256=source_hashes)
        verified = verify_candidate(pack_path.read_bytes(), served, identity, commit)
        old, new = rows_by_case(before), rows_by_case(after)
        needed = {'report.json'} | {f'm07-{w}-D{d}.png' for w,h,d in CASES}
        need({i.filename for i in after.infolist() if not i.is_dir()} == needed, 'public evidence inventory')
        reference = {'models': {}}
        for d in (0, 3):
            info = old[1280,720,d]['info']
            reference['models'][f'candidate_D{d}'] = dict(triangles=info['triangles'],
                visible_meshes=info['visible_meshes'], visible_sprite_quads=info['intentional_visible_smoke_quads'])
        for case, row in new.items():
            url = urlsplit(row['url'])
            need((url.scheme, url.netloc, url.path, url.fragment) ==
                 ('https','edwinrodri12.github.io','/Tarvoka/',''), 'not the official public Studio URL')
            for key in ('info','direct_info'):
                stable = ('role','revision','stage','lod','same_selector','same_viewport','factions','damage_states','lod_states',
                          'unexpected_alpha','triangles','visible_meshes','material_polish','polished_glass','polished_scars',
                          'polished_ladder','intentional_visible_smoke_quads')
                need(all(k in row[key] and k in old[case][key] and type(row[key][k]) is type(old[case][key][k]) and
                         row[key][k] == old[case][key][k] for k in stable), 'public model differs from predeployment replay')
                need(row[key]['role']=='m07_landing' and row[key]['revision']=='1.5' and row[key]['same_selector'] is True and
                     row[key]['same_viewport'] is True and row[key]['unexpected_alpha']==0, 'invalid public Studio role')
        check_browser(before, expected, commit, reference)
        count = check_browser(after, served, commit, reference)
        return {'source_commit': commit, 'bundle_sha256': verified['bundle_sha256'], 'inspection_profile': PROFILE,
                'public_cases': count, 'compiled_resources': len(verified['compiled']), 'public_archive_sha256': public[1],
                'scope': 'offline public replay parity; caller must independently fetch the served manifest and PCK'}


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--pre', nargs=2, required=True, metavar=('ZIP','SHA256'))
    p.add_argument('--public', nargs=2, required=True, metavar=('ZIP','SHA256'))
    p.add_argument('--manifest', required=True, type=Path)
    p.add_argument('--pack', required=True, type=Path)
    p.add_argument('--commit', required=True)
    a=p.parse_args()
    print(json.dumps(audit_public(a.pre,a.public,a.manifest,a.pack,a.commit),indent=2))


if __name__=='__main__':
    main()
