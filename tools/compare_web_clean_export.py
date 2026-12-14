"""Compare two native Web Studio exports; no PCK rewriting or deployment."""
import argparse
import json
import re
import struct
from pathlib import Path
from review_m08_isolated import inventory, need, sha, canonical, LIMIT
from review_m08_pck_tokens import normalize, zstd_library
from check_web_pck_hygiene import hygiene, QA_PREFIXES

FILTER = 'tests/*,build/qa/*'
UID = 'res://.godot/uid_cache.bin'


def filter_preset(source):
    sections = re.split(r'(?m)(^\[preset\.\d+\]\s*$)', source)
    matches = [i for i in range(2,len(sections),2) if re.search(r'(?m)^name="Web Studio"\s*$', sections[i].split('[preset.',1)[0])]
    need(len(matches)==1, 'exact Web Studio preset')
    i = matches[0]
    section = sections[i]
    need(len(re.findall(r'(?m)^platform="Web"$',section))==1 and len(re.findall(r'(?m)^export_filter="all_resources"$',section))==1, 'unexpected Web Studio export mode')
    need(len(re.findall(r'(?m)^exclude_filter=""$',section))==1, 'unexpected existing exclude filter')
    sections[i] = re.sub(r'(?m)^exclude_filter=""$', 'exclude_filter="'+FILTER+'"', section)
    return ''.join(sections)


def read_pack(path):
    need(path.stat().st_size<=LIMIT, 'PCK file size')
    data=path.read_bytes()
    entries={n:data[s:s+z] for n,(s,z,_) in inventory(data).items()}
    return data,entries


def uid_cache(raw):
    need(len(raw)>=4,'UID cache header')
    count,=struct.unpack_from('<I',raw)
    need(count<=20000,'UID cache count')
    pos=4; result={}
    for _ in range(count):
        need(pos+12<=len(raw),'UID cache record')
        uid,n=struct.unpack_from('<QI',raw,pos); pos+=12
        need(0<n<=4096 and pos+n<=len(raw),'UID cache path bounds')
        path=raw[pos:pos+n].decode('utf8'); pos+=n
        need(uid not in result and path.startswith('res://') and canonical(path[6:]),'UID cache entry')
        result[uid]=path
    need(pos==len(raw),'UID cache trailing bytes')
    return result


def removed_uid_path(path, removed):
    # Godot stores original resource paths in UID cache but imported PNGs
    # are represented by .import descriptors in PCK inventories.
    return path.startswith(QA_PREFIXES) and any(path+suffix in removed for suffix in ('', '.import', '.remap'))


def compare(before,after):
    h=hygiene(before); clean=hygiene(after)
    expected={n for group in h['groups'].values() for n in group['paths']}
    removed=before.keys()-after.keys(); added=after.keys()-before.keys()
    need(bool(expected),'baseline contains no QA data')
    need(not added,'unexpected added resources: '+str(sorted(added)[:10]))
    need(removed==expected,'unexpected removal or retained QA: '+str(sorted(removed^expected)[:12]))
    need(clean['qa_entry_count']==0,'QA resources remain')
    lib=zstd_library(); normalized=[]; stale=0
    for n,b in after.items():
        a=before[n]
        if n==UID:
            x,y=uid_cache(a),uid_cache(b)
            need(all(k in x and x[k]==p for k,p in y.items()), 'UID mapping added or changed')
            need(all(removed_uid_path(x[k],removed) for k in x.keys()-y.keys()), 'non-QA UID mapping removed')
            stale=sum(removed_uid_path(p,removed) for p in y.values())
        elif a!=b:
            need(n.endswith('.gdc') and normalize(a,lib)==normalize(b,lib),'retained resource changed: '+n)
            normalized.append(n)
    return {'baseline_resources':len(before),'clean_resources':len(after),'removed_qa_count':len(removed),'removed_qa_bytes':h['qa_payload_bytes'],'retained_normalized_gdsc_count':len(normalized),'stale_qa_uid_metadata':stale,'added_resources':0,'scope':'same-source native export comparison; runtime tests still required'}


def self_test():
    src='[preset.0]\nname="Android"\nexclude_filter=""\n[preset.0.options]\nfoo=true\n[preset.1]\nname="Web Studio"\nplatform="Web"\nexport_filter="all_resources"\nexclude_filter=""\n[preset.1.options]\nfoo=true\n'
    out=filter_preset(src)
    need(out==src.replace('export_filter="all_resources"\nexclude_filter=""','export_filter="all_resources"\nexclude_filter="'+FILTER+'"'),'only Web Studio filter changed')
    pack={'res://tests/t.gdc':b'test','res://assets/model.res':b'model','res://build/qa/a.json':b'qa'}
    clean={'res://assets/model.res':b'model'}
    need(compare(pack,clean)['removed_qa_count']==2,'clean fixture')
    rejected=0
    for bad in ({},pack,{**clean,'res://assets/model.res':b'changed'},{**clean,'res://new.res':b'new'}):
        try: compare(pack,bad)
        except ValueError: rejected+=1
        else: raise AssertionError('bad candidate accepted')
    for bad in (src.replace('Web Studio','Other'),out):
        try: filter_preset(bad)
        except ValueError: rejected+=1
        else: raise AssertionError('bad preset accepted')
    need(rejected==6,'negative fixture count')
    def cache(rows):
        return struct.pack('<I',len(rows))+b''.join(struct.pack('<QI',uid,len(path.encode()))+path.encode() for uid,path in rows)
    png='res://build/qa/frame.png'
    asset='res://assets/model.res'
    baseline={**pack,png+'.import':b'[remap]\n',UID:cache([(1,png),(2,asset)])}
    candidate={**clean,UID:cache([(2,asset)])}
    need(compare(baseline,candidate)['stale_qa_uid_metadata']==0,'excluded imported UID')
    need(compare(baseline,{**candidate,UID:baseline[UID]})['stale_qa_uid_metadata']==1,'retained imported QA UID reported')
    try: compare(baseline,{**candidate,UID:cache([(1,png)])})
    except ValueError: pass
    else: raise AssertionError('runtime UID removal accepted')
    return 11


def main():
    p=argparse.ArgumentParser(description=__doc__)
    sub=p.add_subparsers(dest='command',required=True)
    f=sub.add_parser('filter'); f.add_argument('preset',type=Path)
    c=sub.add_parser('compare'); c.add_argument('baseline',type=Path); c.add_argument('candidate',type=Path)
    sub.add_parser('self-test')
    a=p.parse_args(); checks=self_test()
    if a.command=='filter':
        old=a.preset.read_bytes(); new=filter_preset(old.decode('utf8')).encode('utf8'); a.preset.write_bytes(new)
        print(json.dumps({'original_sha256':sha(old),'filtered_sha256':sha(new),'filter':FILTER,'fixture_checks':checks}))
    elif a.command=='compare':
        b,be=read_pack(a.baseline); c,ce=read_pack(a.candidate); r=compare(be,ce)
        need(len(c)<len(b),'candidate did not shrink')
        print(json.dumps({**r,'baseline_bytes':len(b),'candidate_bytes':len(c),'saved_bytes':len(b)-len(c),'baseline_sha256':sha(b),'candidate_sha256':sha(c),'fixture_checks':checks},indent=2))
    else: print('PASS Web Studio clean export fixtures:',checks)


if __name__=='__main__': main()
