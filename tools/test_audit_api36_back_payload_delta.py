import unittest
from copy import deepcopy
import audit_android_audio_package as audio_package
from audit_api36_back_payload_delta import compare, compare_audio, OUTSIDE, GAME

class Tests(unittest.TestCase):
    def setUp(self):
        self.a={n:"old" for n in OUTSIDE}
        self.a.update({GAME+"audio/move.wav":"pcm",GAME+"game.gdc":"old","base/lib/arm64-v8a/lib.so":"native"})
        self.b={**self.a,**{n:"new" for n in OUTSIDE},GAME+"game.gdc":"new"}
    def test_exact_delta(self):
        r=compare(self.a,self.b)
        self.assertEqual(r["game_assets_regenerated"],1)
        self.assertEqual(set(r["changed_non_game"]),OUTSIDE)
    def test_missing_or_extra_path(self):
        for b in ({k:v for k,v in self.b.items() if k!=GAME+"game.gdc"},{**self.b,"extra":"x"}):
            with self.assertRaises(ValueError):compare(self.a,b)
    def test_unexpected_external_change(self):
        with self.assertRaises(ValueError):compare(self.a,{**self.b,"base/lib/arm64-v8a/lib.so":"different"})

    def test_missing_expected_change(self):
        n=next(iter(OUTSIDE))
        with self.assertRaises(ValueError):compare(self.a,{**self.b,n:self.a[n]})
    def audio_pair(self):
        a={"source_wav_head":audio_package.SOURCE_HEAD,"clips":{}}
        for name,(frames,blob) in audio_package.EXPECTED.items():
            a["clips"][name]={"target":"assets/"+name+".sample","frames":frames,
                "sample_rate":22050,"channels":1,"bits":16,"source_wav_git_blob":blob,
                "pcm_sha256":"a"*64,"resource_sha256":"b"*64}
        b=deepcopy(a)
        for clip in b["clips"].values():clip["resource_sha256"]="c"*64
        return a,b
    def test_pcm_container_regenerated(self):
        a,b=self.audio_pair()
        r=compare_audio(a,b)
        self.assertEqual(r["clips_verified"],12)
        self.assertTrue(r["pcm_identical"])
        self.assertFalse(r["runtime_certified"])
    def test_pcm_change(self):
        a,b=self.audio_pair()
        b["clips"]["move"]["pcm_sha256"]="d"*64
        with self.assertRaisesRegex(ValueError,"PCM or metadata changed"):compare_audio(a,b)
    def test_format_change(self):
        a,b=self.audio_pair()
        b["clips"]["move"]["sample_rate"]=44100
        with self.assertRaisesRegex(ValueError,"format/source mismatch"):compare_audio(a,b)
    def test_target_change(self):
        a,b=self.audio_pair()
        b["clips"]["move"]["target"]="assets/other.sample"
        with self.assertRaisesRegex(ValueError,"PCM or metadata changed"):compare_audio(a,b)
    def test_missing_audio(self):
        a,b=self.audio_pair()
        del b["clips"]["attack"]
        with self.assertRaisesRegex(ValueError,"inventory mismatch"):compare_audio(a,b)
    def test_wrong_source(self):
        a,b=self.audio_pair()
        b["source_wav_head"]="0"*40
        with self.assertRaisesRegex(ValueError,"Wrong audio source"):compare_audio(a,b)
    def test_unexpected_container_identity(self):
        a,b=self.audio_pair()
        b["clips"]["move"]["resource_sha256"]=a["clips"]["move"]["resource_sha256"]
        with self.assertRaisesRegex(ValueError,"regenerated audio count"):compare_audio(a,b)
if __name__=="__main__":unittest.main(verbosity=2)
