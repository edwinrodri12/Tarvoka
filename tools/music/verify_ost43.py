#!/usr/bin/env python3
"""Fail closed: exact OST43 files, metadata and native Vorbis format (no fixtures)."""
import argparse, hashlib, json, math, re, struct, subprocess, sys, zipfile
from pathlib import Path

def require(ok, msg):
    if not ok: raise ValueError(msg)

def verify(repo):
    repo=repo.resolve(); root=repo/'assets/audio/music'
    listing=repo/'docs/OST43_MASTERS.sha256'
    expected={}
    for line in listing.read_text(encoding='utf-8').splitlines():
        if not line: continue
        m=re.fullmatch(r'([0-9a-f]{64})  (assets/audio/music/[a-z0-9_]+\.ogg)',line)
        require(m is not None,'Invalid checksum record: '+line)
        digest, rel=m.groups(); name=Path(rel).stem
        require(name not in expected,'Duplicate track '+name); expected[name]=digest
    require(len(expected)==43,'Expected exactly 43 unique master hashes')
    manifest=json.loads((root/'soundtrack_manifest.json').read_text(encoding='utf-8'))
    tracks=manifest['tracks']; by_id={t['id']:t for t in tracks}
    require(len(tracks)==len(by_id)==43 and set(by_id)==set(expected),'Manifest identity mismatch')
    actual={p.stem for p in root.glob('*.ogg') if p.is_file()}
    require(actual==set(expected),f'OGG set mismatch; missing={sorted(set(expected)-actual)} extra={sorted(actual-set(expected))}')
    receipt=[]
    for name,h in expected.items():
        f=root/(name+'.ogg'); t=by_id[name]
        require(not f.is_symlink() and t['sha256']==h and t['resource']=='res://assets/audio/music/'+f.name,'Invalid source identity '+name)
        raw=f.read_bytes(); require(hashlib.sha256(raw).hexdigest()==h and len(raw)==t['bytes'],'Master checksum/size mismatch '+name)
        probe=json.loads(subprocess.check_output(['ffprobe','-v','error','-select_streams','a','-show_entries','stream=codec_name,sample_rate,channels,duration','-of','json',str(f)],text=True))['streams']
        require(len(probe)==1,'Expected one audio stream '+name)
        p=probe[0]; duration=float(p['duration'])
        require(p['codec_name']=='vorbis' and int(p['sample_rate'])==44100 and int(p['channels'])==2,'Format mismatch '+name)
        require(math.isfinite(duration) and abs(duration-float(t['seconds']))<0.08 and duration>5,'Duration mismatch '+name)
        require(math.isfinite(float(t['lufs'])) and 0<float(t['decoded_peak'])<1,'Invalid measured metrics '+name)
        require(abs(float(t['lufs'])+float(t['gain_db'])+18)<0.06,'Invalid gain metadata '+name)
        receipt.append({'id':name,'sha256':h,'seconds':duration,'bytes':len(raw),'channels':2,'rate':44100})
    return {'count':len(receipt),'duration':sum(t['seconds'] for t in receipt),'bytes':sum(t['bytes'] for t in receipt),'tracks':receipt}

def verify_apk(repo, apk, receipt):
    repo=repo.resolve(); result={}
    with zipfile.ZipFile(apk) as z:
        names=z.namelist(); require(len(names)==len(set(names)),'Duplicate APK entries')
        expected=set()
        for t in receipt['tracks']:
            name=t['id']; sidecar=repo/'assets/audio/music'/(name+'.ogg.import')
            match=re.search(r'^path="res://(\.godot/imported/[^"/]+\.oggvorbisstr)"$',sidecar.read_text(encoding='utf-8'),re.M)
            require(match is not None,'Missing imported Vorbis remap '+name)
            rel=match.group(1); member='assets/'+rel
            require(member not in expected,'Duplicate import mapping '+name); expected.add(member)
            data=(repo/rel).read_bytes(); require(len(data)>0 and z.read(member)==data,'APK imported music bytes differ '+name)
            result[name]={'member':member,'bytes':len(data),'sha256':hashlib.sha256(data).hexdigest()}
        actual={n for n in names if n.startswith('assets/.godot/imported/') and n.endswith('.oggvorbisstr') and any(n.startswith('assets/.godot/imported/'+t['id']+'.ogg-') for t in receipt['tracks'])}
        require(actual==expected,'APK soundtrack remap inventory mismatch')
    return result

def verify_pck(repo, pck, receipt):
    """Verify exact imported Vorbis bytes and remaps in a real Godot 4.3 PCK."""
    repo=repo.resolve(); size=pck.stat().st_size; entries={}; result={}
    with pck.open('rb') as pack:
        header=pack.read(100)
        require(len(header)==100,'Truncated PCK header')
        magic,version,major,minor,patch,flags,base=struct.unpack_from('<4sIIIIIQ',header)
        count,=struct.unpack_from('<I',header,96)
        require((magic,version,major,minor,patch,flags)==(b'GDPC',2,4,3,0,0),'Unsupported PCK format')
        require(100<=base<=size and 0<count<=100000,'Invalid PCK directory')
        for _ in range(count):
            raw=pack.read(4); require(len(raw)==4,'Truncated PCK entry')
            length,=struct.unpack('<I',raw)
            require(0<length<=4096 and length%4==0 and pack.tell()+length+36<=base,'Invalid PCK path length')
            name=pack.read(length).rstrip(b'\0').decode('utf-8')
            offset,nbytes,checksum,entry_flags=struct.unpack('<QQ16sI',pack.read(36))
            require(name.startswith('res://') and '\0' not in name and name not in entries,'Invalid/duplicate PCK path')
            require(base+offset<=size and nbytes<=size-base-offset,'PCK entry out of bounds')
            entries[name]=(base+offset,nbytes,checksum,entry_flags)
        def read_entry(name):
            require(name in entries,'Missing PCK resource '+name)
            offset,nbytes,checksum,entry_flags=entries[name]
            require(entry_flags==0 and 0<nbytes<=16*1024*1024,'Invalid audio PCK entry '+name)
            pack.seek(offset); data=pack.read(nbytes)
            require(len(data)==nbytes and hashlib.md5(data).digest()==checksum,'PCK checksum mismatch '+name)
            return data
        expected=set()
        for t in receipt['tracks']:
            name=t['id']; rel='assets/audio/music/'+name+'.ogg.import'
            source=(repo/rel).read_text(encoding='utf-8')
            pattern=r'^path="res://(\.godot/imported/[^"/]+\.oggvorbisstr)"    p=argparse.ArgumentParser();p.add_argument('repo',nargs='?',type=Path,default=Path('.'));p.add_argument('--receipt',type=Path);kind=p.add_mutually_exclusive_group();kind.add_argument('--apk',type=Path);kind.add_argument('--pck',type=Path);a=p.parse_args()
    try:
        result=verify(a.repo)
        if a.apk: result['apk_resources']=verify_apk(a.repo,a.apk,result)
        if a.pck: result['pck_resources']=verify_pck(a.repo,a.pck,result)
    except (ValueError,KeyError,OSError,subprocess.CalledProcessError,zipfile.BadZipFile,struct.error) as e: print('FAIL OST43:',e,file=sys.stderr);return 1
    if a.receipt:
        a.receipt.parent.mkdir(parents=True,exist_ok=True);a.receipt.write_text(json.dumps(result,indent=2)+'\n')
    print(f"PASS OST43 exact masters: {result['count']} tracks, {result['duration']:.3f}s, {result['bytes']} bytes")
    return 0
if __name__=='__main__':sys.exit(main())

            match=re.search(pattern,source,re.M)
            require(match is not None,'Missing source Vorbis remap '+name)
            target='res://'+match.group(1)
            packed_remap=read_entry('res://'+rel).decode('utf-8')
            mapped=re.search(pattern,packed_remap,re.M)
            require(mapped is not None and 'res://'+mapped.group(1)==target,'PCK remap mismatch '+name)
            require(target not in expected,'Duplicate packed import '+name); expected.add(target)
            data=read_entry(target)
            require(data==(repo/match.group(1)).read_bytes(),'PCK imported music bytes differ '+name)
            result[name]={'member':target,'bytes':len(data),'sha256':hashlib.sha256(data).hexdigest()}
        actual={n for n in entries if n.startswith('res://.godot/imported/') and n.endswith('.oggvorbisstr') and any(n.startswith('res://.godot/imported/'+t['id']+'.ogg-') for t in receipt['tracks'])}
        require(actual==expected,'PCK soundtrack inventory mismatch')
    return result

def main():
    p=argparse.ArgumentParser();p.add_argument('repo',nargs='?',type=Path,default=Path('.'));p.add_argument('--receipt',type=Path);p.add_argument('--apk',type=Path);a=p.parse_args()
    try:
        result=verify(a.repo)
        if a.apk: result['apk_resources']=verify_apk(a.repo,a.apk,result)
    except (ValueError,KeyError,OSError,subprocess.CalledProcessError,zipfile.BadZipFile) as e: print('FAIL OST43:',e,file=sys.stderr);return 1
    if a.receipt:
        a.receipt.parent.mkdir(parents=True,exist_ok=True);a.receipt.write_text(json.dumps(result,indent=2)+'\n')
    print(f"PASS OST43 exact masters: {result['count']} tracks, {result['duration']:.3f}s, {result['bytes']} bytes")
    return 0
if __name__=='__main__':sys.exit(main())
