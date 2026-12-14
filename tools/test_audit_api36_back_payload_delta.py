import unittest
from audit_api36_back_payload_delta import compare, OUTSIDE, GAME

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
    def test_audio_change(self):
        with self.assertRaisesRegex(ValueError,"Audio changed"):compare(self.a,{**self.b,GAME+"audio/move.wav":"wrong"})
    def test_missing_expected_change(self):
        n=next(iter(OUTSIDE))
        with self.assertRaises(ValueError):compare(self.a,{**self.b,n:self.a[n]})
if __name__=="__main__":unittest.main(verbosity=2)
