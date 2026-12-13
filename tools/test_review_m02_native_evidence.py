"""Mutation tests with the exact original native V1.2.1 and V1.2.2 archives."""
import io, json, zipfile, hashlib, sys, warnings
from pathlib import Path
from PIL import Image, PngImagePlugin
from review_m02_native_evidence import audit, EvidenceError
root=Path(sys.argv[1] if len(sys.argv)>1 else '/mnt/data')
old=(root/'m02-v1.2.1-native.zip').read_bytes(); new=(root/'m02-v1.2.2-native.zip').read_bytes()
s1='cebb654fb36664849d04eed000ab979867a4680a'; s2='bcdeab547fda2c549408c851f5b8ce210448b355'
assert audit(new,'1.2.2',s2,'00dd0fab2c2e170c9b79bacede23bd674c37a885d95d8e471c7959755409d2b0')['native_raster_gate']=='pass'
assert audit(old,'1.2.1',s1,historical=True)['native_raster_gate']=='fail'
with zipfile.ZipFile(io.BytesIO(new)) as z: original={n:z.read(n) for n in z.namelist()}
def mutate(fn):
    files=original.copy(); fn(files); buffer=io.BytesIO()
    with zipfile.ZipFile(buffer,'w',zipfile.ZIP_DEFLATED) as z:
        for n,b in files.items(): z.writestr(n,b)
    return buffer.getvalue()
def reject(name,blob=new,source=s2,revision='1.2.2',digest=None,expected=None):
    try: audit(blob,revision,source,digest)
    except EvidenceError as e:
        assert expected is None or expected in str(e),(name,str(e))
        print('PASS rejection:',name,'—',e)
    else: raise AssertionError('accepted '+name)
def edit(d,n,fn):
    x=json.loads(d[n]);fn(x);d[n]=json.dumps(x).encode()
def fake_fire(d):
    d['damage_3.png']=d['damage_2.png']
    edit(d,'frames.json',lambda x:x.update({'damage_3.png':hashlib.sha256(d['damage_3.png']).hexdigest()}))
    edit(d,'damage-pixels.json',lambda x:x.update({'D3':{'changed_pixels':0,'warm_changed_pixels':0}}))
def fake_faction(d):
    d['faction_1.png']=d['faction_0.png']
    edit(d,'frames.json',lambda x:x.update({'faction_1.png':hashlib.sha256(d['faction_1.png']).hexdigest()}))
reject('old release',old,s1,'1.2.1',expected='visually indistinct damage')
reject('wrong source',source='a'*40,expected='receipt source')
reject('wrong archive digest',digest='b'*64,expected='archive SHA256')
reject('missing frame',mutate(lambda d:d.pop('action_move.png')),expected='inventory mismatch')
reject('extra path',mutate(lambda d:d.update({'../injected':b'x'})),expected='inventory mismatch')
reject('changed PNG',mutate(lambda d:d.update({'damage_3.png':d['damage_2.png']})),expected='frame hash mismatch')
reject('forged consistent fire receipt',mutate(fake_fire),expected='visually indistinct damage')
reject('forged faction raster',mutate(fake_faction),expected='duplicate faction raster')
reject('forged pixel count',mutate(lambda d:edit(d,'damage-pixels.json',lambda x:x['D3'].update({'changed_pixels':999}))),expected='damage receipt inconsistent')
reject('budget drift',mutate(lambda d:edit(d,'receipt.json',lambda x:x['variants'][0].update({'triangles':425}))),expected='budget drift')
reject('duplicate variant',mutate(lambda d:edit(d,'receipt.json',lambda x:x['variants'].__setitem__(1,x['variants'][0]))),expected='duplicate or unexpected variant')
reject('engine error after PASS',mutate(lambda d:d.update({'tactical.log':d['tactical.log']+b'\nSCRIPT ERROR: injected\n'})),expected='engine error')
reject('missing PASS',mutate(lambda d:d.update({'studio.log':b'Godot Engine v4.3.\n'})),expected='missing native PASS')
reject('duplicate JSON key',mutate(lambda d:d.update({'frames.json':b'{"x":1,"x":2}'})),expected='duplicate JSON key')
buffer=io.BytesIO(new)
with warnings.catch_warnings():
    warnings.simplefilter('ignore')
    with zipfile.ZipFile(buffer,'a') as z:z.writestr('receipt.json',original['receipt.json'])
reject('duplicate ZIP member',buffer.getvalue(),expected='duplicate archive entry')
def reencode(d, source, target, modify=None):
    im=Image.open(io.BytesIO(d[source])).convert('RGBA')
    if modify: modify(im)
    b=io.BytesIO(); meta=PngImagePlugin.PngInfo(); meta.add_text('test_encoding','different')
    im.save(b,format='PNG',pnginfo=meta)
    d[target]=b.getvalue()
    edit(d,'frames.json',lambda x:x.update({target:hashlib.sha256(d[target]).hexdigest()}))
reject('re-encoded faction duplicate',mutate(lambda d:reencode(d,'faction_0.png','faction_1.png')),expected='duplicate faction raster')
reject('re-encoded view duplicate',mutate(lambda d:reencode(d,'view_0.png','view_1.png')),expected='duplicate inspection raster')
reject('near duplicate faction',mutate(lambda d:reencode(d,'faction_0.png','faction_1.png',lambda im:im.putpixel((0,0),(255,0,0,255)))),expected='near-duplicate faction raster')
reject('transparent evidence',mutate(lambda d:reencode(d,'view_0.png','view_0.png',lambda im:im.putalpha(0))),expected='nonopaque native frame')
reject('quoted PASS without actual marker',mutate(lambda d:d.update({'studio.log':b'Godot Engine v4.3.\nnot executed: PASS M02 SHARED STUDIO: forged\n'})),expected='missing native PASS')
print('PASS: 2 authentic archives, 20 negative cases')
