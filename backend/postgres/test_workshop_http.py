import hashlib
import http.client
from io import BytesIO
import json
import threading
import time
import unittest
from unittest.mock import MagicMock
from wsgiref.simple_server import make_server, WSGIRequestHandler

import jwt
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric import ec
from http_adapter import MatchWSGI
from match_service import Admission, MatchService
from map_admission import canonical_map
from test_map_admission import sample, raw, accept
from token_verifier import TokenVerifier
from workshop_http import WorkshopHTTP
from workshop_service import WorkshopService

A, B, I = [f'00000000-0000-0000-0000-{n:012d}' for n in range(1,4)]
SUB = '/v1/workshop/submissions/' + I
CAT = '/v1/workshop/maps'
DOC = canonical_map(raw(sample(40,30)))[0]
HASH = hashlib.sha256(DOC).hexdigest()
RECEIPT = {'ok':True,'id':I,'map_id':HASH,'status':'pending'}
AUTH = 'Bearer verified'


class HTTPTests(unittest.TestCase):
    def setUp(self):
        self.store = MagicMock()
        self.validate = MagicMock(side_effect=accept)
        self.auth = MagicMock(return_value=A)
        self.service = WorkshopService(self.store, self.validate, 'v1')
        self.workshop = WorkshopHTTP(self.service, self.auth)
        self.match = MagicMock()
        self.match.handle.return_value = (200, {'ok':True})
        self.app = MatchWSGI(self.match, workshop=self.workshop)
        self.store.submit.return_value = RECEIPT
        self.store.status.return_value = RECEIPT
        self.store.withdraw.return_value = {**RECEIPT,'status':'withdrawn'}
        self.store.catalogue.return_value = {'ok':True,'items':[],'next':None}
        self.store.submissions.return_value = {'ok':True,'items':[],'next':None}
        self.store.download.return_value = {'ok':True,'id':I,'map_id':HASH,'document':DOC.decode()}

    def call(self, method, path, body=b'', **overrides):
        env = {'REQUEST_METHOD':method,'PATH_INFO':path,'QUERY_STRING':'',
               'CONTENT_LENGTH':str(len(body)),'CONTENT_TYPE':'application/json',
               'HTTP_AUTHORIZATION':AUTH,'wsgi.input':BytesIO(body),**overrides}
        start = MagicMock()
        result = json.loads(b''.join(self.app(env,start)))
        status, headers = start.call_args.args
        self.assertEqual(dict(headers)['Cache-Control'],'no-store')
        return int(status.split()[0]), result

    def test_large_upload_and_verified_identity(self):
        self.assertGreater(len(DOC),4096)
        self.assertEqual(self.call('POST',SUB,DOC),(200,RECEIPT))
        self.store.submit.assert_called_once_with(I,A,'v1',HASH,DOC.decode())
        self.match.handle.assert_not_called()

    def test_limits_only_exact_submission_route(self):
        for path in (SUB+'/withdraw',CAT,SUB+'/',SUB.replace(I,'-'*36),'/v1/matches/'+I+'/orders'):
            stream=MagicMock()
            self.assertEqual(self.call('POST',path,DOC,**{'wsgi.input':stream})[0],413)
            stream.read.assert_not_called()
        stream=MagicMock()
        self.assertEqual(self.call('POST',SUB,b'',CONTENT_LENGTH='65537',**{'wsgi.input':stream})[0],413)
        stream.read.assert_not_called()
        self.validate.assert_not_called()

    def test_auth_required_for_every_operation(self):
        for method,path,body in (('POST',SUB,DOC),('GET',SUB,b''),('POST',SUB+'/withdraw',b'{}'),('GET',CAT,b''),('GET',CAT+'/'+I,b''),('GET','/v1/workshop/submissions',b'')):
            self.assertEqual(self.call(method,path,body,HTTP_AUTHORIZATION='Basic bad')[0],401)
        self.assertEqual(self.store.mock_calls,[])
        self.auth.assert_not_called()

    def test_status_withdrawal_catalogue_download(self):
        self.assertEqual(self.call('GET',SUB),(200,RECEIPT))
        self.store.status.assert_called_once_with(A,I)
        self.assertEqual(self.call('POST',SUB+'/withdraw',b'{}')[1]['status'],'withdrawn')
        self.store.withdraw.assert_called_once_with(A,I)
        self.assertEqual(self.call('GET',CAT)[1]['items'],[])
        self.assertEqual(self.call('GET',CAT+'/after/'+I)[0],200)
        self.store.catalogue.assert_called_with('v1',I)
        self.assertEqual(self.call('GET',CAT+'/'+I)[1]['document'],DOC.decode())
        self.validate.assert_not_called()

    def test_own_submission_list_is_actor_scoped(self):
        path='/v1/workshop/submissions'
        self.assertEqual(self.call('GET',path),(200,{'ok':True,'items':[],'next':None}))
        self.store.submissions.assert_called_once_with(A,'v1',None)
        self.assertEqual(self.call('GET',path+'/after/'+I)[0],200)
        self.store.submissions.assert_called_with(A,'v1',I)
        self.assertEqual(self.call('GET',path,QUERY_STRING='actor='+B)[0],404)
        self.assertEqual(self.call('POST',path,DOC)[0],413)

    def test_no_admin_routes_or_actor_override(self):
        for path in (SUB+'/approve',SUB+'/reject','/v1/workshop/review',CAT+'?actor='+B):
            self.assertEqual(self.call('POST',path,b'{}')[0],404)
        self.assertEqual(self.call('POST',SUB+'/withdraw',json.dumps({'actor':B}).encode())[0],400)
        injected = sample(); injected['creator']=B
        self.assertEqual(self.call('POST',SUB,raw(injected))[0],422)
        self.store.submit.assert_not_called()
        self.validate.assert_not_called()

    def test_transport_errors_before_read(self):
        for override,status in (({'QUERY_STRING':'ruleset=other'},404),({'HTTP_TRANSFER_ENCODING':'chunked'},400),
                                ({'HTTP_CONTENT_ENCODING':'gzip'},400),({'CONTENT_LENGTH':''},411),
                                ({'CONTENT_TYPE':'application/octet-stream'},415),({'CONTENT_LENGTH':'0001'},400)):
            self.assertEqual(self.call('POST',SUB,DOC,**override)[0],status)
        self.assertEqual(self.call('POST',SUB,DOC,CONTENT_LENGTH=str(len(DOC)+1))[0],400)
        self.validate.assert_not_called()

    def test_upload_rate_limit_does_not_block_reads(self):
        self.workshop.uploads = Admission(concurrent=1,burst=1,per_second=1,clock=lambda:0)
        self.assertEqual(self.call('POST',SUB,DOC)[0],200)
        self.assertEqual(self.call('POST',SUB,DOC)[0],429)
        self.assertEqual(self.call('GET',CAT)[0],200)
        self.validate.assert_called_once()

    def test_upload_slot_released_after_failure(self):
        self.assertTrue(self.workshop.uploads.slots.acquire(blocking=False))
        try:
            self.assertEqual(self.call('POST',SUB,DOC)[0],503)
            self.assertEqual(self.call('GET',CAT)[0],200)
        finally:
            self.workshop.uploads.slots.release()
        self.store.submit.side_effect=RuntimeError('private')
        self.assertEqual(self.call('POST',SUB,DOC),(404,{'ok':False,'code':'unavailable'}))
        self.store.submit.side_effect=None
        self.assertEqual(self.call('POST',SUB,DOC)[0],200)

    def test_legacy_dispatch_unchanged_and_optional(self):
        path='/v1/matches/'+I+'/orders'
        self.assertEqual(self.call('POST',path,b'{}')[0],200)
        self.match.handle.assert_called_once_with('POST',path,AUTH,b'{}')
        self.app=MatchWSGI(MatchService(MagicMock(),MagicMock(),self.auth,'v1'))
        self.assertEqual(self.call('GET',CAT)[0],404)


class QuietHandler(WSGIRequestHandler):
    def log_message(self, *args):
        pass


class SignedLoopback(unittest.TestCase):
    def test_real_http_with_signed_actor(self):
        key=ec.generate_private_key(ec.SECP256R1())
        pem=key.public_key().public_bytes(serialization.Encoding.PEM,serialization.PublicFormat.SubjectPublicKeyInfo)
        issuer='https://auth.example.invalid'
        verify=TokenVerifier(issuer=issuer,audience='authenticated',public_keys={'qa':('ES256',pem)})
        now=int(time.time())
        def token(actor):
            return jwt.encode({'iss':issuer,'aud':'authenticated','sub':actor,'role':'authenticated','iat':now-1,'exp':now+60},key,algorithm='ES256',headers={'kid':'qa'})
        store=MagicMock();store.submit.return_value=RECEIPT
        store.status.side_effect=lambda actor,entry: RECEIPT if actor==A else {'ok':False,'code':'unavailable'}
        match=MatchService(MagicMock(),MagicMock(),verify,'v1')
        app=MatchWSGI(match,WorkshopHTTP(WorkshopService(store,accept,'v1'),verify))
        with make_server('127.0.0.1',0,app,handler_class=QuietHandler) as server:
            worker=threading.Thread(target=server.serve_forever,daemon=True);worker.start()
            try:
                for method,actor,body,expected in (('POST',A,DOC,200),('GET',B,b'',404),('GET',A,b'',200)):
                    client=http.client.HTTPConnection('127.0.0.1',server.server_port,timeout=3)
                    try:
                        client.request(method,SUB,body,{'Authorization':'Bearer '+token(actor),'Content-Type':'application/json'})
                        response=client.getresponse()
                        self.assertEqual(response.status,expected)
                        self.assertEqual(response.getheader('Cache-Control'),'no-store')
                        response.read()
                    finally:
                        client.close()
                store.submit.assert_called_once_with(I,A,'v1',HASH,DOC.decode())
            finally:
                server.shutdown();worker.join(3)
            self.assertFalse(worker.is_alive())


if __name__=='__main__': unittest.main(verbosity=2)
