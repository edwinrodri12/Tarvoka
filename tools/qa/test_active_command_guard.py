import io
from pathlib import Path
import tempfile
import unittest
import zipfile
from PIL import Image, ImageDraw
import active_command_guard as g
import admit_3d_api36_runtime as a


def native_image(color):
    im=Image.new('RGB',(1520,720),color)
    draw=ImageDraw.Draw(im)
    for x,y in [(450,260),(450,430)]:
        draw.rectangle((x-32,y-16,x+31,y+15),fill=tuple(255-c for c in color))
        draw.rectangle((x-16,y-8,x+15,y+7),fill=color)
    return im


def png(im):
    out=io.BytesIO();im.save(out,format='PNG');return out.getvalue()


class CommandTests(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory();self.addCleanup(self.tmp.cleanup)
        self.root=Path(self.tmp.name);self.path=self.root/'native.zip'
        self.images={tag:native_image(color) for tag,color in zip(g.TAGS,[(24,42,60),(20,160,20),(180,35,25),(200,190,30)])}
        self.ref={'points':{'save':[450/1520,430/720],'resume':[450/1520,260/720]}}
        self.proof={'status':'PASS_3D_BACK_NATIVE_ARCHIVE_CONTENT_ONLY','harness_commit':'a'*40,'source_commit':'b'*40,'source_tree':'c'*40,'desktop_calibration_sha256':{tag:a.sha(png(im)) for tag,im in self.images.items()}}
        self.write_zip()
    def write_zip(self,extra=None):
        with zipfile.ZipFile(self.path,'w',zipfile.ZIP_DEFLATED) as z:
            for tag,im in self.images.items():z.writestr('calibration/'+tag+'.png',png(im))
            if extra:z.writestr(extra,png(self.images[g.TAGS[0]]))
        self.admitted={'source_commit':'b'*40,'source_tree':'c'*40,'native_upstream':{'size':self.path.stat().st_size,'digest':'sha256:'+a.file_sha(self.path),'head_sha':'a'*40}}
    def guard(self):return g.CommandGuard(g.load_templates(self.path,self.admitted,self.proof),self.ref)
    def frame(self,tag):
        path=self.root/'frame.png';self.images[tag].resize((2280,1080),Image.Resampling.BILINEAR).save(path);return path
    def test_matches_and_scope(self):
        guard=self.guard();result=guard.verify(self.frame('active_command'))
        self.assertEqual(set(result['regions']),{'screen','save','resume'})
        self.assertIs(result['visual_approved'],False)
    def test_reject_wrong_screens_and_patch(self):
        guard=self.guard()
        for tag in g.TAGS[1:]:
            with self.subTest(tag=tag),self.assertRaises(ValueError):guard.verify(self.frame(tag))
        path=self.frame('active_command')
        with Image.open(path) as im: altered=im.copy()
        ImageDraw.Draw(altered).rectangle(guard.regions['save'][0],fill='white');altered.save(path)
        with self.assertRaises(ValueError):guard.verify(path)
    def test_reject_archive_and_templates(self):
        bad=dict(self.admitted,native_upstream={**self.admitted['native_upstream'],'digest':'sha256:'+'0'*64})
        with self.assertRaises(ValueError):g.load_templates(self.path,bad,self.proof)
        proof={**self.proof,'source_tree':'0'*40}
        with self.assertRaises(ValueError):g.load_templates(self.path,self.admitted,proof)
        proof={**self.proof,'desktop_calibration_sha256':{**self.proof['desktop_calibration_sha256'],'active_command':'0'*64}}
        with self.assertRaises(ValueError):g.load_templates(self.path,self.admitted,proof)
        self.write_zip('duplicate/active_command.png')
        with self.assertRaises(ValueError):self.guard()
    def test_reject_ambiguous_or_unsafe(self):
        templates=g.load_templates(self.path,self.admitted,self.proof)
        templates['active_battle_first']=templates['active_command'].copy()
        with self.assertRaises(ValueError):g.CommandGuard(templates,self.ref)
        templates=g.load_templates(self.path,self.admitted,self.proof)
        for points in ({'save':[.01,.01],'resume':[.5,.5]}, {'save':[.4,.4],'resume':[.4,.4]}):
            with self.assertRaises(ValueError):g.CommandGuard(templates,{'points':points})


if __name__=='__main__':unittest.main()
