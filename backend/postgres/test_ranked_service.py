import json
import unittest
from unittest.mock import MagicMock
from ranked_service import RankedService
from match_service import MatchService

A="95000000-0000-0000-0000-000000000001"
TOKEN="Bearer verified"

def result():
    return {"ok":True,"season":"pilot_1","own":{"opted_in":True,"rating":1216,"games":1,"wins":1},"leaders":[
        {"handle":"alpha","rating":1400,"games":6,"wins":4},
        {"handle":"bravo","rating":1300,"games":8,"wins":5}]}

class RankedTests(unittest.TestCase):
    def setUp(self):
        self.store=MagicMock()
        self.ranked=RankedService(self.store,"qa-v1")
        self.store.ranked_view.return_value=result()
        self.api=MatchService(self.store,MagicMock(),lambda token:A if token=="verified" else None,"qa-v1",ranked=self.ranked)

    def test_view_and_default_disabled(self):
        self.assertEqual(self.api.handle("GET","/v1/ranked",TOKEN),(200,result()))
        self.store.ranked_view.assert_called_once_with(A,"qa-v1")
        self.assertEqual(self.api.handle("GET","/v1/ranked","Bearer invalid")[0],401)
        self.api.ranked=None
        self.assertEqual(self.api.handle("GET","/v1/ranked",TOKEN)[0],404)

    def test_reject_invalid_result_and_leaks(self):
        for patch in ({"season":"../bad"},{"own":{"rating":1200}},{"leaders":result()["leaders"][::-1]},
                      {"leaders":[dict(result()["leaders"][0],actor=A)]},
                      {"leaders":[dict(result()["leaders"][0],games=4)]},
                      {"leaders":[result()["leaders"][0]]*2}):
            self.store.ranked_view.return_value=dict(result(),**patch)
            self.assertFalse(self.ranked.view(A)["ok"])
        self.store.ranked_view.return_value={"ok":True,"season":None,"own":None,"leaders":[]}
        self.assertTrue(self.ranked.view(A)["ok"])

    def test_explicit_consent(self):
        path="/v1/ranked/consent"
        self.store.ranked_consent.return_value={"ok":True,"season":"pilot_1","opted_in":True}
        for bad in (b'{"season":"pilot_1","opted_in":1}',b'{"season":"pilot_1","opted_in":true,"actor":"spoof"}',b'{"season":"../x","opted_in":true}',b'{"season":"pilot_1","season":"pilot_2","opted_in":true}'):
            self.assertEqual(self.api.handle("POST",path,TOKEN,bad)[0],400)
        self.store.ranked_consent.assert_not_called()
        self.assertEqual(self.api.handle("POST",path,TOKEN,b'{"season":"pilot_1","opted_in":true}')[0],200)
        self.store.ranked_consent.assert_called_once_with(A,"qa-v1","pilot_1",True)
        self.assertEqual(self.api.handle("GET",path,TOKEN)[0],405)
        self.assertEqual(self.api.handle("POST","/v1/ranked/admit",TOKEN,b'{}')[0],404)

if __name__=="__main__": unittest.main(verbosity=2)
