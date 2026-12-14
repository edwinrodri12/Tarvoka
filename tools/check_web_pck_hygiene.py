"""Inspect a Godot 4.3 PCK for shipped QA data. Read-only, no export or deploy.

Use --require-clean on a candidate only after its runtime dependencies have
been validated. Raw entry bytes are not an estimate of compressed download size.
"""
import argparse
import json
import re
from pathlib import Path
from review_m08_isolated import inventory, need, sha

QA_PREFIXES = ('res://tests/', 'res://build/qa/')
# Detect the known generated M04/M08 screenshot family even if its import
# descriptor was omitted by an export filter but the imported texture remains.
QA_CAPTURE = re.compile(r'^res://\.godot/imported/m(?:04|08)-(?:1280|844)-D[03]\.png-[0-9a-f]{32}\.ctex$')
TARGET = re.compile(r'^path(?:\.[a-zA-Z0-9_]+)?="(res://[^"\r\n]+)"$', re.M)


def hygiene(entries):
    direct = {n for n in entries if n.startswith(QA_PREFIXES)}
    qa_targets, other_targets = set(), set()
    for name, data in entries.items():
        if not name.endswith(('.import', '.remap')):
            continue
        targets = set(TARGET.findall(data.rstrip(b'\0').decode('utf-8')))
        (qa_targets if name in direct else other_targets).update(targets & entries.keys())
    exclusive = (qa_targets - other_targets) - direct
    orphan_captures = {n for n in entries if QA_CAPTURE.fullmatch(n)} - other_targets - direct - exclusive
    groups = {'direct_qa': direct, 'exclusive_qa_imports': exclusive, 'known_orphan_captures': orphan_captures}
    result = {k: {'count': len(v), 'bytes': sum(len(entries[n]) for n in v), 'paths': sorted(v)} for k,v in groups.items()}
    union = set().union(*groups.values())
    return {'resource_count': len(entries), 'qa_entry_count': len(union), 'qa_payload_bytes': sum(len(entries[n]) for n in union),
            'shared_qa_targets': sorted(qa_targets & other_targets), 'groups': result}


def self_test():
    path = 'res://.godot/imported/m08-1280-D0.png-'+'a'*32+'.ctex'
    orphan = 'res://.godot/imported/m04-844-D3.png-'+'b'*32+'.ctex'
    shared = 'res://.godot/imported/texture.ctex'
    descriptor = lambda target: ('[remap]\npath="'+target+'"\n').encode()+b'\0'
    entries = {'res://tests/test.gdc': b'test', 'res://build/qa/m08-shared/capture.png.import': descriptor(path),
               'res://build/qa/shared.png.import': descriptor(shared), 'res://assets/shared.png.import': descriptor(shared),
               path: b'private', orphan: b'orphan', shared: b'shared', 'res://assets/game.gdc': b'game'}
    r = hygiene(entries)
    need(r['qa_entry_count']==5, 'unique QA count')
    need(r['groups']['exclusive_qa_imports']['paths']==[path], 'linked import')
    need(r['groups']['known_orphan_captures']['paths']==[orphan], 'orphan capture')
    need(r['shared_qa_targets']==[shared], 'shared target must not be removed')
    need(r['qa_payload_bytes']==sum(len(entries[p]) for p in entries if p.startswith(QA_PREFIXES) or p in (path,orphan)), 'QA bytes')
    need(hygiene({'res://assets/game.gdc': b'game'})['qa_entry_count']==0, 'clean fixture')
    return 6


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('pck',type=Path)
    p.add_argument('--sha256',required=True)
    p.add_argument('--require-clean',action='store_true')
    a = p.parse_args()
    self_test()
    need(a.pck.stat().st_size <= 512*1024*1024, 'PCK size')
    data = a.pck.read_bytes()
    need(sha(data)==a.sha256, 'PCK SHA256')
    report = hygiene({n:data[start:start+size] for n,(start,size,_) in inventory(data).items()})
    report.update(pck_sha256=a.sha256, pck_bytes=len(data), fixture_checks=6,
                  scope='raw QA resource inventory; not proof of export-filter safety or compressed savings')
    print(json.dumps(report,indent=2))
    if a.require_clean:
        need(report['qa_entry_count']==0, 'QA resources shipped')


if __name__ == '__main__':
    main()
