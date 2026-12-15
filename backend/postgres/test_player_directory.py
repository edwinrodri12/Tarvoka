import json
import unittest
from unittest.mock import MagicMock
from player_directory import PlayerDirectory
from match_service import MatchService
from authority_worker import PostgresStore

A='00000000-0000-0000-0000-000000000001'
B='00000000-0000-0000-0000-000000000002'
PROFILE={'ok':True,'handle':'edwin_1','discoverable':False}
LOOKUP={'ok':True,'handle':'rival_1','player_id':B}
AUTH='Bearer verified'

class DirectoryTests(unittest.TestCase):
    def setUp(self):
        self.store=MagicMock(); self.engine=MagicMock(); self.auth=MagicMock(return_value=A)
        self.directory=PlayerDirectory(self.store)
        self.service=MatchService(self.store,self.engine,self.auth,'v1',directory=self.directory)
        self.store.get_profile.return_value=PROFILE
        self.store.register_profile.return_value=PROFILE
        self.store.lookup_profile.return_value=LOOKUP

    def post(self,path,data,auth=AUTH):
        return self.service.handle('POST',path,auth,json.dumps(data).encode())

    def test_own_profile(self):
        self.assertEqual(self.service.handle('GET','/v1/profile',AUTH),(200,PROFILE))
        self.store.get_profile.assert_called_once_with(A)

    def test_register(self):
        self.assertEqual(self.post('/v1/profile',{'handle':'edwin_1','discoverable':False}),(200,PROFILE))
        self.store.register_profile.assert_called_once_with(A,'edwin_1',False)

    def test_exact_lookup(self):
        self.assertEqual(self.post('/v1/players/lookup',{'handle':'rival_1'}),(200,LOOKUP))
        self.store.lookup_profile.assert_called_once_with(A,'rival_1')
        self.engine.assert_not_called(); self.engine.view.assert_not_called()

    def test_bad_handles(self):
        for handle in ('ab','Aaa','a b','a%','a/../b','éabc','1abc','a'*25,None):
            self.assertEqual(self.post('/v1/players/lookup',{'handle':handle})[0],400)
        self.store.lookup_profile.assert_not_called()

    def test_no_identity_override_or_implicit_optin(self):
        for data in ({'handle':'abc'},{'handle':'abc','discoverable':1},{'handle':'abc','discoverable':True,'actor':B}):
            self.assertEqual(self.post('/v1/profile',data)[0],400)
        self.store.register_profile.assert_not_called()

    def test_privacy_response(self):
        for result in ({**LOOKUP,'email':'secret'},{**LOOKUP,'player_id':A},{**LOOKUP,'handle':'other'}, {'ok':False,'code':'unavailable','email':'secret'}):
            self.store.lookup_profile.return_value=result
            self.assertEqual(self.post('/v1/players/lookup',{'handle':'rival_1'}),(404,{'ok':False,'code':'unavailable'}))

    def test_registration_conflicts(self):
        for code in ('handle_taken','handle_immutable'):
            self.store.register_profile.return_value={'ok':False,'code':code}
            self.assertEqual(self.post('/v1/profile',{'handle':'abc','discoverable':True})[0],409)

    def test_disabled_and_auth(self):
        self.assertEqual(self.post('/v1/players/lookup',{'handle':'abc'},'invalid')[0],401)
        self.service.directory=None
        self.assertEqual(self.post('/v1/players/lookup',{'handle':'abc'})[0],404)
        self.store.lookup_profile.assert_not_called()

    def test_no_bulk_lookup(self):
        self.assertEqual(self.post('/v1/players/lookup',{'handles':['abc','def']})[0],400)
        self.assertEqual(self.service.handle('GET','/v1/players/lookup',AUTH)[0],405)
        self.store.lookup_profile.assert_not_called()

    def test_bound_db_calls(self):
        conn=MagicMock();cur=conn.cursor.return_value.__enter__.return_value;cur.fetchone.return_value=(PROFILE,)
        store=PostgresStore(lambda:conn)
        store.register_profile(A,'abc',False)
        self.assertEqual(cur.execute.call_args.args[1],(A,'abc',False))
        store.get_profile(A); self.assertEqual(cur.execute.call_args.args[1],(A,))
        store.lookup_profile(A,'abc');self.assertEqual(cur.execute.call_args.args[1],(A,'abc'))
        self.assertEqual(conn.commit.call_count,3)

if __name__=='__main__': unittest.main()
