import hashlib
import unittest
from unittest.mock import MagicMock
from map_admission import canonical_map
from test_map_admission import sample, raw, accept
from workshop_service import WorkshopService, WorkshopStore

A,B,I = [f'00000000-0000-0000-0000-{i:012d}' for i in range(1,4)]
DOC=canonical_map(raw(sample()))[0]
HASH=hashlib.sha256(DOC).hexdigest()
PENDING={'ok':True,'id':I,'map_id':HASH,'status':'pending'}

class ServiceTests(unittest.TestCase):
    def setUp(self):
        self.store=MagicMock(); self.validate=MagicMock(side_effect=accept)
        self.service=WorkshopService(self.store,self.validate,'v1')
        self.store.submit.return_value=PENDING

    def test_submit_and_no_document_leak(self):
        self.assertEqual(self.service.submit(A,I,DOC),PENDING)
        self.store.submit.assert_called_once_with(I,A,'v1',HASH,DOC.decode())

    def test_invalid_identity_and_map(self):
        self.assertEqual(self.service.submit('bad',I,DOC)['code'],'invalid_request')
        self.assertEqual(self.service.submit(A,I,b'{}')['code'],'invalid_map')
        self.validate.assert_not_called(); self.store.submit.assert_not_called()

    def test_native_denial_no_persistence(self):
        self.validate.side_effect=lambda d:{'ok':False,'code':'invalid_map','digest':HASH}
        self.assertEqual(self.service.submit(A,I,DOC)['code'],'invalid_map')
        self.store.submit.assert_not_called()

    def test_replay_and_private_fields(self):
        self.store.submit.return_value={**PENDING,'id':B,'status':'approved'}
        self.assertEqual(self.service.submit(A,I,DOC)['id'],B)
        for receipt in ({**PENDING,'map_id':'0'*64},{**PENDING,'document':'private'},{**PENDING,'status':'public'}):
            self.store.submit.return_value=receipt
            self.assertEqual(self.service.submit(A,I,DOC)['code'],'unavailable')

    def test_owner_status_and_withdrawal(self):
        self.store.status.return_value=PENDING
        self.store.withdraw.return_value={**PENDING,'status':'withdrawn'}
        self.assertEqual(self.service.status(A,I),PENDING)
        self.store.status.assert_called_once_with(A,I)
        self.assertEqual(self.service.withdraw(A,I)['status'],'withdrawn')
        self.store.withdraw.assert_called_once_with(A,I)
        self.store.status.return_value={**PENDING,'id':B}
        self.assertFalse(self.service.status(A,I)['ok'])
        self.store.withdraw.return_value=PENDING
        self.assertFalse(self.service.withdraw(A,I)['ok'])

    def test_quotas_and_store_errors(self):
        self.store.submit.return_value={'ok':False,'code':'submission_limit','secret':1}
        self.assertEqual(self.service.submit(A,I,DOC),{'ok':False,'code':'submission_limit'})
        self.store.submit.side_effect=RuntimeError('secret')
        self.assertEqual(self.service.submit(A,I,DOC),{'ok':False,'code':'unavailable'})

    def test_catalogue_cursor(self):
        items=[{'id':f'10000000-0000-0000-0000-{i:012d}','map_id':HASH,'title':'Mapa','width':10,'height':8} for i in range(1,17)]
        page={'ok':True,'items':items,'next':items[-1]['id']}
        self.store.catalogue.return_value=page
        self.assertEqual(self.service.catalogue(),page)
        self.store.catalogue.assert_called_once_with('v1',None)
        self.assertFalse(self.service.catalogue(items[0]['id'])['ok'])
        for bad in ({**page,'items':[dict(items[0],creator=A)]},{**page,'items':items[::-1]}, {**page,'next':I}):
            self.store.catalogue.return_value=bad
            self.assertFalse(self.service.catalogue()['ok'])

    def test_own_submission_pages_and_privacy(self):
        entries=[{'id':f'10000000-0000-0000-0000-{i:012d}','map_id':HASH,'title':'Mapa','width':10,'height':8,'status':'pending'} for i in range(1,17)]
        page={'ok':True,'items':entries,'next':entries[-1]['id']}
        self.store.submissions.return_value=page
        self.assertEqual(self.service.submissions(A),page)
        self.store.submissions.assert_called_once_with(A,'v1',None)
        self.assertFalse(self.service.submissions(A,entries[0]['id'])['ok'])
        for status in ('approved','withdrawn','rejected','revoked'):
            result={'ok':True,'items':[{**entries[0],'status':status}],'next':None}
            self.store.submissions.return_value=result
            self.assertEqual(self.service.submissions(A),result)
        for item in ({**entries[0],'creator':B},{**entries[0],'document':'private'},{**entries[0],'status':'hidden'}):
            self.store.submissions.return_value={'ok':True,'items':[item],'next':None}
            self.assertFalse(self.service.submissions(A)['ok'])

    def test_download_integrity(self):
        receipt={'ok':True,'id':I,'map_id':HASH,'document':DOC.decode()}
        self.store.download.return_value=receipt
        self.assertEqual(self.service.download(I),receipt)
        self.store.download.assert_called_once_with('v1',I)
        for bad in ({**receipt,'map_id':'0'*64},{**receipt,'document':DOC.decode()+' '},{**receipt,'creator':A},{**receipt,'id':B}):
            self.store.download.return_value=bad
            self.assertFalse(self.service.download(I)['ok'])
        self.validate.assert_not_called()

    def test_parameterized_store_no_review_surface(self):
        call=MagicMock(return_value=PENDING); store=WorkshopStore(call)
        store.submit(I,A,'v1',HASH,DOC.decode())
        self.assertEqual(call.call_args.args[1],(I,A,'v1',HASH,DOC.decode()))
        self.assertNotIn(A,call.call_args.args[0])
        store.status(A,I); self.assertEqual(call.call_args.args[1],(A,I))
        store.withdraw(A,I); self.assertEqual(call.call_args.args[1],(A,I))
        store.catalogue('v1',None); self.assertEqual(call.call_args.args[1],('v1',None))
        store.download('v1',I); self.assertEqual(call.call_args.args[1],('v1',I))
        store.submissions(A,'v1',I); self.assertEqual(call.call_args.args[1],(A,'v1',I))
        self.assertFalse(hasattr(store,'review'))

if __name__=='__main__': unittest.main(verbosity=2)
