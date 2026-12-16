"""Actual local signed HTTP flow with controlled in-memory storage, not PostgreSQL QA."""
import http.client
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
from invitation_service import Invitations
from match_service import MatchService
from player_directory import PlayerDirectory
from token_verifier import TokenVerifier

A, B, I = [f'00000000-0000-0000-0000-{n:012d}' for n in range(1,4)]


class MemoryStore:
    def __init__(self):
        self.profiles = {}
        self.invites = []

    def register_profile(self, actor, handle, discoverable):
        result = {'ok':True,'handle':handle,'discoverable':discoverable}
        self.profiles[actor] = result
        return result

    def lookup_profile(self, actor, handle):
        for other, profile in self.profiles.items():
            if actor in self.profiles and other != actor and profile['discoverable'] and profile['handle'] == handle:
                return {'ok':True,'handle':handle,'player_id':other}
        return {'ok':False,'code':'unavailable'}

    def create_invitation(self, invite, actor, invitee, template, ruleset, snapshot):
        self.invites.append((invite,actor,invitee,template,ruleset,snapshot))
        return {'ok':True,'code':'pending','invitation_id':invite}


class QuietHandler(WSGIRequestHandler):
    def log_message(self, *args):
        pass


class DirectoryHTTP(unittest.TestCase):
    def test_signed_discovery_invitation_and_optout(self):
        private = ec.generate_private_key(ec.SECP256R1())
        public = private.public_key().public_bytes(serialization.Encoding.PEM,serialization.PublicFormat.SubjectPublicKeyInfo)
        issuer = 'https://auth.example.invalid/auth/v1'
        verifier = TokenVerifier(issuer=issuer,audience='authenticated',public_keys={'v1':('ES256',public)})
        store, engine = MemoryStore(), MagicMock()
        app = MatchWSGI(MatchService(store,engine,verifier,'v1',directory=PlayerDirectory(store),
                                     invitations=Invitations(store,{'map-v1':'{}'},'v1')))
        def token(actor):
            now = int(time.time())
            return jwt.encode({'iss':issuer,'aud':'authenticated','sub':actor,'role':'authenticated','iat':now-1,'exp':now+120},private,algorithm='ES256',headers={'kid':'v1'})
        with make_server('127.0.0.1',0,app,handler_class=QuietHandler) as server:
            thread = threading.Thread(target=server.serve_forever,daemon=True)
            thread.start()
            def post(actor,path,body):
                client=http.client.HTTPConnection('127.0.0.1',server.server_port,timeout=3)
                try:
                    client.request('POST',path,json.dumps(body),{'Authorization':'Bearer '+token(actor),'Content-Type':'application/json'})
                    response=client.getresponse()
                    self.assertEqual(response.getheader('Cache-Control'),'no-store')
                    return response.status,json.loads(response.read())
                finally:
                    client.close()
            try:
                for actor,handle in ((A,'creator'),(B,'rival')):
                    self.assertEqual(post(actor,'/v1/profile',{'handle':handle,'discoverable':False})[0],200)
                query={'handle':'rival'}
                self.assertEqual(post(A,'/v1/players/lookup',query),(404,{'ok':False,'code':'unavailable'}))
                self.assertEqual(post(B,'/v1/profile',{'handle':'rival','discoverable':True})[0],200)
                status, found=post(A,'/v1/players/lookup',query)
                self.assertEqual((status,found),(200,{'ok':True,'handle':'rival','player_id':B}))
                self.assertEqual(post(A,'/v1/invitations',{'invitation_id':I,'invitee_id':found['player_id'],'template':'map-v1'}),(200,{'ok':True,'code':'pending','invitation_id':I}))
                self.assertEqual(store.invites,[(I,A,B,'map-v1','v1','{}')])
                self.assertEqual(post(B,'/v1/profile',{'handle':'rival','discoverable':False})[0],200)
                self.assertEqual(post(A,'/v1/players/lookup',query)[0],404)
                engine.assert_not_called(); engine.view.assert_not_called()
            finally:
                server.shutdown(); thread.join(3)
            self.assertFalse(thread.is_alive())


if __name__ == '__main__': unittest.main()
