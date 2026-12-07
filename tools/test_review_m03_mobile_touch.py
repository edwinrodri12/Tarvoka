"""Synthetic unit fixtures only; never a replacement for actual WebGL replay."""
import copy
import json
import struct
import unittest
import zlib
from review_m03_cross_proof import ACTION_SEQUENCE, sha
from review_m03_mobile_touch import FRAMES, verify, verify_inputs, verify_frames

WIDTH,HEIGHT,WORLD=844,390,530
SOURCE='a'*40
BUNDLE='b'*64
MANIFEST={'source_commit':SOURCE,'bundle_sha256':BUNDLE,'m03':'V1.30'}

def png(rgb):
    def chunk(tag,data):
        return struct.pack('>I',len(data))+tag+data+struct.pack('>I',zlib.crc32(tag+data)&0xffffffff)
    width,height=WORLD,HEIGHT-48
    raw=b''.join(b'\0'+rgb[y*width*3:(y+1)*width*3] for y in range(height))
    return b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',width,height,8,2,0,0,0))+chunk(b'IDAT',zlib.compress(raw))+chunk(b'IEND',b'')

def touch(kind,x,y):
    return {'type':kind,'trusted':True,'x':x,'y':y,'target':'CANVAS'}

def fixture():
    before={}
    for i,k in enumerate(('NAVEGAR','DETENER','ATACAR','HUNDIMIENTO','IMPACTO','EXPLOSIÓN','REPARAR','REINICIAR')):
        y=180+75*(i//2)
        before[k]={'x':(610 if i%2==0 else 755)/WIDTH,'y':y/HEIGHT,'height':44,'visible':y<HEIGHT}
    after={k:{**v,'y':v['y']-164/HEIGHT,'visible':True} for k,v in before.items()}
    events=[]
    for i,k in enumerate(ACTION_SEQUENCE):
        layout=(before if i<2 else after)[k]
        x,y=layout['x']*WIDTH,layout['y']*HEIGHT
        events.append({'button':k,'serial':i+1,'x':x,'y':y,'touch':[touch('touchstart',x,y),touch('touchend',x,y)]})
    for i,k in [(0,'wake'),(2,'flash'),(4,'bullet'),(6,'wave'),(8,'sinking')]:
        events[i]['seen']=k
    drag=[touch('touchstart',840,135)]+[touch('touchmove',840,135+7*i) for i in range(1,17)]+[touch('touchend',840,247)]
    baseline=bytearray(bytes([32,64,96])*WORLD*(HEIGHT-48))
    baseline[-3]=48
    counts={'navigate':200,'attack':60,'bullet':50,'explosive':100,'sinking':1000,'sunk':12000}
    archive={}
    frames={}
    for name in FRAMES:
        pixels=bytearray(baseline)
        n=counts.get(name,0)
        for i in range(n):
            pixels[3*i]=44
        data=png(pixels)
        file=name+'.png'
        archive[file]=data
        frames[name]={'file':file,'png_sha256':sha(data),'rgb_sha256':sha(pixels),'changed_pixels':n}
    report={'schema':1,'passed':True,'errors':[],'source_commit':SOURCE,'bundle_sha256':BUNDLE,'revision':'V1.30','viewport':[WIDTH,HEIGHT],'rect':{'x':0,'y':48,'width':WORLD,'height':HEIGHT-48},'model_id':'synthetic-m','viewport_id':'synthetic-v','events':events,'scroll':{'before':before,'after':after,'touch':drag},'frames':frames}
    report['all_touch']=[e for b in events[:2] for e in b['touch']]+drag+[e for b in events[2:] for e in b['touch']]
    archive['report.json']=json.dumps(report).encode()
    return archive,report

class MobileTouchContract(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.archive,cls.report=fixture()

    def changed(self,mutate):
        report=copy.deepcopy(self.report)
        mutate(report)
        return report

    def test_valid_synthetic_fixture(self):
        proof=verify(self.archive,MANIFEST)
        self.assertEqual(proof['input'],{'taps':11,'buttons':8,'trusted_events':40,'drag_events':18,'scroll_pixels':164.0})
        self.assertEqual(proof['frames'],14)
        self.assertEqual(proof['exact_restorations'],6)

    def test_untrusted_and_coordinate(self):
        for mutate,pattern in [
            (lambda r:r['events'][0]['touch'][0].update(trusted=False),'untrusted'),
            (lambda r:r['events'][0]['touch'][0].update(x=100),'outside'),
            (lambda r:r['events'][0].update(x=600),'not centered'),
            (lambda r:r['events'][0].update(serial=99),'serials'),
            (lambda r:r['events'][4].update(seen='wave'),'effect observation'),
            (lambda r:r['scroll']['after']['REPARAR'].update(y=.1),'uniformly'),
            (lambda r:r['scroll']['after']['REPARAR'].update(visible=False),'clipped'),
            (lambda r:r['scroll']['touch'][2].update(y=1),'direction'),
            (lambda r:r['all_touch'].reverse(),'input order'),
        ]:
            with self.subTest(pattern=pattern):
                with self.assertRaisesRegex(ValueError,pattern):
                    verify_inputs(self.changed(mutate))

    def test_wrong_identity(self):
        for key,value in [('source_commit','c'*40),('bundle_sha256','d'*64),('revision','V1.29')]:
            altered=self.changed(lambda r:r.update({key:value}))
            with self.subTest(key=key):
                with self.assertRaisesRegex(ValueError,'identity mismatch|revision differs'):
                    verify({**self.archive,'report.json':json.dumps(altered).encode()},MANIFEST)

    def test_missing_or_tampered_raster(self):
        archive=dict(self.archive)
        del archive['bullet.png']
        with self.assertRaisesRegex(ValueError,'inventory'):
            verify_frames(archive,self.report)
        altered=self.changed(lambda r:r['frames']['bullet'].update(changed_pixels=51))
        with self.assertRaisesRegex(ValueError,'recomputed delta'):
            verify_frames(self.archive,altered)
        altered=self.changed(lambda r:r['frames']['bullet'].update(rgb_sha256='e'*64))
        with self.assertRaisesRegex(ValueError,'RGB hash'):
            verify_frames(self.archive,altered)

    def test_hidden_impact_and_scroll_world_change(self):
        for name,source,pattern in [('bullet','healthy','missing mobile action pixels'),('scrolled','attack','scroll moved world')]:
            altered=self.changed(lambda r:r['frames'].update({name:{**r['frames'][source],'file':name+'.png'}}))
            archive={**self.archive,name+'.png':self.archive[source+'.png']}
            with self.subTest(name=name):
                with self.assertRaisesRegex(ValueError,pattern):
                    verify_frames(archive,altered)

if __name__=='__main__':
    unittest.main()
