import json
import time
import unittest
from io import BytesIO
from unittest.mock import MagicMock

import jwt
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric import ec
from server_application import compose_application, manifest, ROLE_QUERY, WORKSHOP_ROLE_QUERY, SCHEMA_QUERY, CORE_FUNCTIONS, WORKSHOP_FUNCTIONS, qualified
from test_map_admission import sample, raw, accept

A,B,I = [f'00000000-0000-0000-0000-{n:012d}' for n in range(1,4)]
ISSUER = 'https://auth.example.invalid/auth/v1'
SNAPSHOT = '{"version":1,"faction":0,"winner":-1}'


def view(snapshot, seat, revision):
    return {'ok':True,'view':{'version':1,'revision':revision,'active_seat':0,'winner':-1,
        'terrain':[['plain']*10 for _ in range(8)],'fog':[['visible']*10 for _ in range(8)],
        'units':[{'id':'map_'+str(seat),'faction':seat,'hp':10,'pos':[seat,0],'role':'line'}]}}


class FakeDB:
    def __init__(self):
        self.role = ('service_role',False,False,False,False)
        self.permissions = (False,)*3
        self.schema = (True,True)
        self.connections = []
        self.calls = []

    def connect(self):
        db = self
        conn = MagicMock()
        cursor = conn.cursor.return_value.__enter__.return_value
        def execute(query,args):
            db.calls.append((query,args))
            if query == ROLE_QUERY:
                result = db.role
            elif query == WORKSHOP_ROLE_QUERY:
                result = db.permissions
            elif query == SCHEMA_QUERY:
                result = db.schema
            elif 'get_profile' in query:
                result = ({'ok':True,'handle':'qa_player','discoverable':False},)
            elif 'lookup_profile' in query:
                result = ({'ok':True,'handle':args[1],'player_id':B},)
            elif 'create_invitation' in query:
                result = ({'ok':True,'code':'pending','invitation_id':args[0]},)
            elif 'list_inbox' in query or 'list_own_workshop_submissions' in query or 'list_workshop_maps' in query:
                result = ({'ok':True,'items':[],'next':None},)
            elif 'submit_workshop_map' in query:
                result = ({'ok':True,'id':args[0],'map_id':args[3],'status':'pending'},)
            elif 'rate_workshop_map' in query:
                result = ({'ok':True,'id':args[2],'count':1,'total':args[3],'own_rating':args[3],'can_rate':True},)
            elif 'report_workshop_map' in query:
                result = ({'ok':True,'id':args[2],'code':'reported'},)
            elif 'load_match_for_actor' in query:
                result = ({'ok':True,'code':'ready','ruleset':'v1','seat':0,'revision':0,'snapshot':SNAPSHOT},)
            else:
                raise AssertionError('unexpected SQL')
            cursor.fetchone.return_value = result
        cursor.execute.side_effect = execute
        self.connections.append(conn)
        return conn


class CompositionTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.key = ec.generate_private_key(ec.SECP256R1())
        cls.pem = cls.key.public_key().public_bytes(serialization.Encoding.PEM,serialization.PublicFormat.SubjectPublicKeyInfo).decode()

    def setUp(self):
        self.db = FakeDB()
        self.engine = MagicMock()
        self.engine.view.side_effect = view
        self.config = {'version':1,'ruleset':'v1','issuer':ISSUER,'audience':'authenticated',
                       'keys':{'qa':{'alg':'ES256','pem':self.pem}},'templates':{'valley':SNAPSHOT},'workshop_enabled':True}

    def build(self, **changes):
        return compose_application(json.dumps(dict(self.config,**changes)).encode(),self.db.connect,self.engine,accept)

    def token(self, actor=A):
        now = int(time.time())
        return jwt.encode({'iss':ISSUER,'aud':'authenticated','sub':actor,'role':'authenticated','iat':now-1,'exp':now+60},self.key,algorithm='ES256',headers={'kid':'qa'})

    def request(self, app, method, path, body=b'', token=None):
        start = MagicMock()
        env = {'REQUEST_METHOD':method,'PATH_INFO':path,'CONTENT_LENGTH':str(len(body)),
               'CONTENT_TYPE':'application/json','HTTP_AUTHORIZATION':'Bearer '+(self.token() if token is None else token),'wsgi.input':BytesIO(body)}
        result = json.loads(b''.join(app(env,start)))
        status,headers = start.call_args.args
        self.assertEqual(dict(headers)['Cache-Control'],'no-store')
        return int(status.split()[0]),result

    def test_single_composition_shared_admission_and_signed_routes(self):
        app = self.build()
        self.assertIs(app.service.admission, app.workshop.admission)
        self.assertEqual(self.engine.view.call_count,2)
        self.assertEqual(self.request(app,'GET','/v1/profile')[1]['handle'],'qa_player')
        self.assertEqual(self.request(app,'POST','/v1/players/lookup',b'{"handle":"other"}')[1]['player_id'],B)
        invite=json.dumps({'invitation_id':I,'invitee_id':B,'template':'valley'}).encode()
        self.assertEqual(self.request(app,'POST','/v1/invitations',invite)[1]['code'],'pending')
        self.assertIn((I,A,B,'valley','v1',SNAPSHOT),[args for _,args in self.db.calls])
        self.assertEqual(self.request(app,'GET','/v1/inbox/matches')[1]['items'],[])
        self.assertEqual(self.request(app,'GET','/v1/matches/'+I)[1]['view']['revision'],0)
        self.assertEqual(self.request(app,'POST','/v1/workshop/submissions/'+I,raw(sample(40,30)))[1]['status'],'pending')
        self.assertEqual(self.request(app,'GET','/v1/workshop/submissions')[1]['items'],[])
        self.assertEqual(self.request(app,'GET','/v1/workshop/maps')[1]['items'],[])
        self.assertEqual(self.request(app,'POST','/v1/workshop/maps/'+I+'/rating',b'{"rating":4}')[1]['total'],4)
        self.assertEqual(self.request(app,'POST','/v1/workshop/maps/'+I+'/report',b'{"reason":"other"}')[1]['code'],'reported')
        self.assertTrue(all(conn.close.called for conn in self.db.connections))
        self.assertTrue(all(conn.commit.called for conn in self.db.connections[1:]))

    def test_disabled_workshop_and_no_moderation_route(self):
        app = self.build(workshop_enabled=False)
        self.assertIsNone(app.workshop)
        self.assertEqual(self.request(app,'GET','/v1/workshop/maps')[0],404)
        self.assertNotIn(WORKSHOP_ROLE_QUERY,[q for q,_ in self.db.calls])
        app = self.build()
        self.assertEqual(self.request(app,'POST','/v1/workshop/submissions/'+I+'/approve',b'{}')[0],404)

    def test_invalid_config_before_db(self):
        for changes in ({'version':True},{'workshop_enabled':1},{'issuer':'http://auth.invalid'},{'issuer':'https://user@auth.invalid'},{'issuer':'https://auth.invalid/?x=1'}, {'templates':{}},{'templates':{'../bad':SNAPSHOT}}, {'templates':{'valley':'{"version":1,"faction":1,"winner":-1}'}},{'db_password':'secret'}):
            with self.subTest(changes=changes), self.assertRaises(ValueError):
                self.build(**changes)
        with self.assertRaises(ValueError): manifest(b'{"version":1,"version":1}')
        self.assertEqual(self.db.connections,[])

    def test_role_probe_and_per_connection_guard(self):
        self.db.role=('postgres',True,True,True,True)
        with self.assertRaises(RuntimeError): self.build()
        self.assertTrue(self.db.connections[-1].close.called)
        self.db.role=('service_role',False,False,False,False)
        self.db.permissions=(True,False,False)
        with self.assertRaises(RuntimeError): self.build()
        self.assertTrue(self.db.connections[-1].close.called)
        self.db.permissions=(False,)*3
        app=self.build()
        self.db.permissions=(False,True,False)
        self.assertNotEqual(self.request(app,'GET','/v1/profile')[0],200)
        self.assertTrue(self.db.connections[-1].close.called)
        self.assertEqual(self.db.calls[-1][0],WORKSHOP_ROLE_QUERY)

    def test_schema_version_gate(self):
        self.db.schema = (True,False)
        with self.assertRaises(RuntimeError): self.build()
        self.assertTrue(self.db.connections[-1].rollback.called)
        self.assertTrue(self.db.connections[-1].close.called)
        self.engine.view.assert_not_called()
        self.db.schema = (True,True)
        self.build(workshop_enabled=False)
        self.assertEqual([args for q,args in self.db.calls if q==SCHEMA_QUERY][-1],(qualified(CORE_FUNCTIONS),))
        self.build()
        self.assertEqual([args for q,args in self.db.calls if q==SCHEMA_QUERY][-1],(qualified(CORE_FUNCTIONS+WORKSHOP_FUNCTIONS),))

    def test_invalid_native_template_and_missing_validator(self):
        self.engine.view.return_value={'ok':False}
        self.engine.view.side_effect=None
        with self.assertRaises(ValueError): self.build()
        with self.assertRaises(ValueError): compose_application(json.dumps(self.config).encode(),self.db.connect,self.engine)

    def test_bad_token_and_shared_capacity_no_db_work(self):
        app=self.build()
        before=len(self.db.calls)
        self.assertEqual(self.request(app,'GET','/v1/profile',token='bad')[0],401)
        self.assertEqual(self.request(app,'GET','/v1/workshop/maps',token='bad')[0],401)
        for _ in range(4): self.assertTrue(app.service.admission.slots.acquire(blocking=False))
        try:
            self.assertEqual(self.request(app,'GET','/v1/profile')[0],503)
            self.assertEqual(self.request(app,'GET','/v1/workshop/maps')[0],503)
        finally:
            for _ in range(4): app.service.admission.slots.release()
        self.assertEqual(len(self.db.calls),before)


if __name__=='__main__': unittest.main(verbosity=2)
