"""Check that M07 native and shared WebGL evidence describe the same candidate.

Diagnostic mode is for incomplete historical runs only, never approval.
Separate native PNG decoding and successful CI are still required.
"""
import argparse
import hashlib
import json
import re
from pathlib import Path
from zipfile import ZipFile


def need(condition, message):
    if not condition:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def read_json(archive, name):
    return json.loads(archive.read(name))


def audit(native_path, web_path, candidate, diagnostic=False):
    need(bool(re.fullmatch('[a-f0-9]{40}', candidate)), 'invalid candidate SHA')
    with ZipFile(native_path) as native, ZipFile(web_path) as web:
        for archive in (native, web):
            names = archive.namelist()
            need(len(names) == len(set(names)), 'duplicate archive member')
            need(archive.testzip() is None, 'archive CRC failure')
        manifest = read_json(web, 'studio-version.json')
        need(manifest.get('source_commit') == candidate, 'WebGL candidate mismatch')
        need(manifest.get('m07_entry') == '?unidad=m07', 'not the shared M07 entry')
        bundle = manifest.get('bundle_sha256')
        need(isinstance(bundle, str) and bool(re.fullmatch('[a-f0-9]{64}', bundle)), 'invalid WebGL bundle hash')
        revision = manifest.get('m07', '')
        need(bool(re.fullmatch(r'V\d+\.\d+', revision)), 'invalid M07 revision')
        art = sha(web.read('M07LandingShipV1.gd'))
        controls = sha(web.read('M07StudioControlsV1.gd'))
        need(art == manifest.get('m07_source_sha256') and controls == manifest.get('m07_controls_sha256'), 'WebGL source hash mismatch')
        workload = read_json(native, 'workload.json')
        need(workload.get('schema') == 1 and 'V'+workload.get('revision','') == revision, 'native revision mismatch')
        rows = workload.get('states', [])
        keys = {(f,l,d) for f in range(-1,8) for l in (6,8,13) for d in range(5)}
        index = {}
        for row in rows:
            key = (row['faction'], row['lod'], row['damage'])
            need(all(type(v) is int for v in key) and key in keys and key not in index, 'invalid native state inventory')
            need(all(type(row.get(k)) is int and row[k]>0 for k in ('allocated_meshes','allocated_triangles','visible_meshes','visible_triangles')), 'invalid native counts')
            need(row['visible_meshes'] <= row['allocated_meshes'] and row['visible_triangles'] <= row['allocated_triangles'], 'native visibility exceeds allocation')
            index[key] = row
        need(set(index) == keys, 'missing native states')
        for l in (6,8,13):
            for d in range(5):
                ref = index[-1,l,d]
                need(all(all(index[f,l,d][k] == ref[k] for k in ('allocated_meshes','allocated_triangles','visible_meshes','visible_triangles')) for f in range(8)), 'native faction parity mismatch')
        proof_present = 'native-proof.json' in native.namelist()
        need(proof_present or diagnostic, 'native approval proof absent; use diagnostic only for historical incomplete run')
        if proof_present:
            proof = read_json(native, 'native-proof.json')
            need(proof.get('schema') == 1 and proof.get('states') == len(index), 'invalid native proof schema or state count')
            need(proof.get('candidate_head') == candidate and proof.get('revision') == revision[1:], 'native proof candidate mismatch')
            need(proof.get('art_sha256') == art and proof.get('controls_sha256') == controls, 'native and WebGL sources differ')
            need(sha(native.read('M07LandingShipV1.gd')) == art and sha(native.read('M07StudioControlsV1.gd')) == controls, 'native archived source mismatch')
            need(sha(native.read('workload.json')) == proof.get('workload_sha256'), 'native workload hash mismatch')
            png_hashes = proof.get('png_sha256', {})
            need(len(png_hashes) == 16 and set(png_hashes) == {n for n in native.namelist() if n.endswith('.png')}, 'native frame inventory mismatch')
            need(all(sha(native.read(n)) == digest for n,digest in png_hashes.items()), 'native frame hash mismatch')
        report = read_json(web, 'report.json')
        need(len(report)==4, 'expected four browser cases')
        expected = {(1280,720,0),(1280,720,3),(844,390,0),(844,390,3)}
        counts = []
        seen = set()
        for row in report:
            case = (row['width'], row['height'], row['stage'])
            need(all(type(v) is int for v in case) and case in expected and case not in seen, 'unexpected browser case')
            seen.add(case)
            need(row.get('source_commit') == candidate and row.get('art_sha256') == art and row.get('controls_sha256') == controls and row.get('bundle_sha256') == manifest.get('bundle_sha256'), 'browser case source mismatch')
            info = row['info']
            need(row.get('errors') == [] and info.get('role') == 'm07_landing' and info.get('revision') == revision[1:] and info.get('stage') == case[2] and info.get('lod') == 13 and info.get('same_selector') is True and info.get('same_viewport') is True, 'browser case is not the exact shared model')
            ref = index[0,13,case[2]]
            need(info.get('triangles') == ref['visible_triangles'] and info.get('visible_meshes') == ref['visible_meshes'], 'native/WebGL geometry parity mismatch')
            name = f'm07-{case[0]}-D{case[2]}.png'
            need(sha(web.read(name)) == row.get('png_sha256'), 'browser screenshot hash mismatch')
            counts.append({'width':case[0],'height':case[1],'damage':case[2],'triangles':info['triangles'],'meshes':info['visible_meshes']})
        need(seen == expected, 'missing browser case')
        return {'candidate':candidate,'revision':revision,'mode':'diagnostic' if diagnostic else 'cross-proof','native_proof_present':proof_present,'native_states':len(index),'browser_cases':counts,'art_sha256':art,'controls_sha256':controls}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('native', type=Path)
    parser.add_argument('webgl', type=Path)
    parser.add_argument('--candidate', required=True)
    parser.add_argument('--diagnostic', action='store_true')
    args = parser.parse_args()
    print(json.dumps(audit(args.native,args.webgl,args.candidate,args.diagnostic), indent=2))


if __name__ == '__main__':
    main()
