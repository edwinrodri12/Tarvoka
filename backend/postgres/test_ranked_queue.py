import hashlib
import json
import unittest
from unittest.mock import MagicMock
from ranked_service import RankedService
from match_service import MatchService

A,I,M=[f'97000000-0000-0000-0000-{n:012d}' for n in range(1,4)]
S='{"version":1,"faction":0,"winner":-1}'
D=hashlib.sha256(S.encode()).hexdigest()
DATA={'id':I,'season':'pilot','template':'plain','turn_seconds':172800}
T={'id':I,'season':'pilot','template':'plain','status':'waiting','match_id':None}

class QueueTests(unittest.TestCase):
    def setUp(self):
        self.store=MagicMock()
        self.ranked=RankedService(self.store,'qa-v1',{'plain':S,'other':'{}'})
        self.api=MatchService(self.store,MagicMock(),lambda token:A if token=='valid' else None,'qa-v1',ranked=self.ranked)
        self.store.ranked_queue_context.return_value={'ok':True,'season':'pilot','digests':[D],'ticket':T,'can_enqueue':False}
        self.store.enqueue_ranked.return_value={'ok':True,'ticket':T}

    def test_options_never_disclose_digests(self):
        status,body=self.api.handle('GET','/v1/ranked/queue','Bearer valid')
        self.assertEqual((status,body),(200,{'ok':True,'season':'pilot','templates':['plain'],'turn_seconds':172800,'ticket':T,'can_enqueue':False}))
        self.assertEqual(self.api.handle('GET','/v1/ranked/queue','Bearer bad')[0],401)
        self.store.ranked_queue_context.return_value['ticket']=dict(T,actor=A)
        self.assertFalse(self.ranked.queue_context(A)['ok'])

    def test_create_only_pinned_snapshot(self):
        result=self.api.handle('POST','/v1/ranked/queue','Bearer valid',json.dumps(DATA).encode())
        self.assertEqual(result,(200,{'ok':True,'ticket':T}))
        self.store.enqueue_ranked.assert_called_once_with(I,A,'qa-v1','pilot','plain',172800,S)
        for bad in (dict(DATA,turn_seconds=48),dict(DATA,turn_seconds=172800.0),dict(DATA,snapshot=S),dict(DATA,actor=A)):
            self.assertEqual(self.ranked.enqueue(A,bad)['code'],'invalid_request')
        self.store.enqueue_ranked.return_value={'ok':True,'ticket':dict(T,status='matched',match_id=M,template='other')}
        self.assertFalse(self.ranked.enqueue(A,DATA)['ok'])

    def test_cancel_and_error_codes(self):
        self.store.cancel_ranked_ticket.return_value={'ok':True,'ticket':dict(T,status='matched',match_id=M)}
        self.assertEqual(self.api.handle('POST','/v1/ranked/queue/cancel','Bearer valid',json.dumps({'id':I}).encode())[0],200)
        self.store.cancel_ranked_ticket.assert_called_once_with(I,A,'qa-v1')
        self.store.enqueue_ranked.return_value={'ok':False,'code':'consent_required'}
        self.assertEqual(self.api.handle('POST','/v1/ranked/queue','Bearer valid',json.dumps(DATA).encode())[0],409)
        self.api.ranked=None
        self.assertEqual(self.api.handle('GET','/v1/ranked/queue','Bearer valid')[0],404)

if __name__=='__main__': unittest.main(verbosity=2)
