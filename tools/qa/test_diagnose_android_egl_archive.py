"""Synthetic chronology fixtures. Actual archives are replayed separately."""
import io
import json
import tempfile
import unittest
import zipfile
from pathlib import Path
from PIL import Image, ImageDraw
import diagnose_android_egl_archive as qa


def png(black):
    im=Image.new("RGB",(2280,1080),(0,0,0) if black else (20,90,40))
    if not black:
        ImageDraw.Draw(im).rectangle((300,200,1600,900),fill=(210,190,50))
    out=io.BytesIO();im.save(out,format="PNG");return out.getvalue()


class ChronologyTests(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory();self.addCleanup(self.tmp.cleanup)
        self.path=Path(self.tmp.name)/"fixture.zip"

    def fixture(self,black=True,relation="after",mutation=None):
        stage="battle-resumed"
        root="android/"
        raw=png(black)
        rows=[];data={}
        for i in range(1,3):
            n=f"{stage}-attempt-{i:02d}.png"
            data[root+n]=raw
            row=dict(file=n,pid="111",status="REJECT" if black else "READY")
            if not black: row["evidence"]={"sha256":qa.sha(raw)}
            rows.append(row)
        data[root+stage+"-trace.json"]=json.dumps(rows).encode()
        lines=["I/ActivityManager( 10): Start proc 111:"+qa.PKG+"/u0a1 for activity",
               "V/Godot ( 111): OnResume: Fragment", "V/Godot ( 111): OnPause: Fragment"]
        error="W/GLThread( 111): eglSwapBuffers failed: EGL_BAD_SURFACE"
        if relation in ("before","both"): lines.append(error)
        lines.append("V/Godot ( 111): OnResume: Fragment")
        if relation in ("after","both"): lines.append(error)
        lines.append("W/GLThread( 999): eglSwapBuffers failed: EGL_BAD_SURFACE")
        data[root+"final-logcat.txt"]="\n".join(lines).encode()
        if not black:
            data[root+stage+".png"]=raw
            data[root+"active-battle-receipt.json"]=json.dumps(dict(status="PASS",original_pid="111")).encode()
        if mutation: mutation(data,rows)
        with zipfile.ZipFile(self.path,"w") as z:
            for name,value in data.items(): z.writestr(name,value)
        return qa.audit(self.path)

    def test_after_resume_black(self):
        result=self.fixture();self.assertEqual(result["relation"],"after_resume")
        self.assertEqual(result["black_samples"],2);self.assertEqual(result["result"],"black_resume_with_egl_error")

    def test_before_resume_visible(self):
        result=self.fixture(False,"before");self.assertEqual(result["relation"],"before_resume")
        self.assertEqual(result["receipt"],"PASS");self.assertEqual(result["result"],"visible_resume_with_egl_error")

    def test_foreign_pid_ignored(self):
        result=self.fixture(False,"none");self.assertEqual(result["relation"],"none")
        self.assertEqual(result["egl_lines"],[])

    def test_both_sides_reported(self):
        self.assertEqual(self.fixture(False,"both")["relation"],"both")

    def test_ambiguous_episode(self):
        def mutate(d,rows): d["android/final-logcat.txt"]+=b"\nV/Godot ( 111): OnPause: Fragment"
        with self.assertRaisesRegex(ValueError,"unambiguous"): self.fixture(mutation=mutate)

    def test_wrong_pid_association(self):
        def mutate(d,rows): d["android/final-logcat.txt"]=d["android/final-logcat.txt"].replace(qa.PKG.encode(),b"other.package")
        with self.assertRaisesRegex(ValueError,"PID association"): self.fixture(mutation=mutate)

    def test_rehashed_black_frame_never_accepted(self):
        def mutate(d,rows):
            p="android/battle-resumed-attempt-02.png";d[p]=png(True)
            rows[-1]["evidence"]["sha256"]=qa.sha(d[p])
            d["android/battle-resumed-trace.json"]=json.dumps(rows).encode()
        with self.assertRaisesRegex(ValueError,"Invalid accepted frame"): self.fixture(False,mutation=mutate)

    def test_wrong_final_frame(self):
        def mutate(d,rows): d["android/battle-resumed.png"]=png(True)
        with self.assertRaisesRegex(ValueError,"Final frame mismatch"): self.fixture(False,mutation=mutate)

    def test_black_cannot_have_pass_receipt(self):
        def mutate(d,rows): d["android/active-battle-receipt.json"]=b'{"status":"PASS","original_pid":"111"}'
        with self.assertRaisesRegex(ValueError,"contradicted"): self.fixture(mutation=mutate)

    def test_archive_sha(self):
        self.fixture()
        with self.assertRaisesRegex(ValueError,"Archive SHA mismatch"): qa.audit(self.path,"0"*64)


if __name__=="__main__":
    unittest.main()
