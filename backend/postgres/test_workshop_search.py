import json
import unittest
from unittest.mock import MagicMock
from workshop_service import WorkshopService
from workshop_http import WorkshopHTTP
A='00000000-0000-0000-0000-000000000001'
I='00000000-0000-0000-0000-000000000002'

class SearchTests(unittest.TestCase):
    def setUp(self):
        self.store=MagicMock()
        self.service=WorkshopService(self.store,MagicMock(),'v1')
        self.data={'query':'campo','width':10,'after':None}
        self.item={'id':I,'map_id':'a'*64,'title':'Campo','width':10,'height':8}
        self.store.search.return_value={'ok':True,'items':[self.item],'next':None}
        self.http=WorkshopHTTP(self.service,lambda token:A if token=='valid' else None)

    def test_route(self):
        path='/v1/workshop/search'
        self.assertEqual(self.http.handle('POST',path,'Bearer valid',json.dumps(self.data).encode()),(200,self.store.search.return_value))
        self.store.search.assert_called_once_with('v1','campo',10,None)
        self.assertEqual(self.http.handle('GET',path,'Bearer valid')[0],405)
        self.assertEqual(self.http.handle('POST',path,'Bearer invalid',b'{}')[0],401)
        self.assertEqual(self.http.handle('POST',path,'Bearer valid',b'{"query":"aa","query":"bb","width":0,"after":null}')[0],400)

    def test_bad_filters_and_private_fields(self):
        for bad in (dict(self.data,query='x'),dict(self.data,query='bad\nquery'),dict(self.data,width=True),dict(self.data,width=11),dict(self.data,actor=A),dict(self.data,after='../bad')):
            self.assertEqual(self.service.search(bad)['code'],'invalid_request')
        self.store.search.assert_not_called()
        self.store.search.return_value={'ok':True,'items':[dict(self.item,width=24,height=18)],'next':None}
        self.assertFalse(self.service.search(self.data)['ok'])
        self.store.search.return_value={'ok':True,'items':[dict(self.item,document='private')],'next':None}
        self.assertFalse(self.service.search(self.data)['ok'])

if __name__=='__main__': unittest.main(verbosity=2)
