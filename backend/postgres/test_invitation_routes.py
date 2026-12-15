import json
import unittest
from unittest.mock import MagicMock
from authority_worker import PostgresStore
from invitation_service import Invitations
from match_service import MatchService

A,B,I = [f'00000000-0000-0000-0000-{n:012d}' for n in range(1,4)]
BASE='/v1/invitations'
DATA={'invitation_id':I,'invitee_id':B,'template':'map-v1'}
AUTH='Bearer verified'

class Routes(unittest.TestCase):
    def setUp(self):
        self.store=MagicMock()
        self.engine=MagicMock()
        self.auth=MagicMock(return_value=A)
        self.inv=Invitations(self.store,{'map-v1':'{}'},'rules-v1')
        self.service=MatchService(self.store,self.engine,self.auth,'rules-v1',invitations=self.inv)
        self.store.create_invitation.return_value={'ok':True,'code':'pending','invitation_id':I}
    def post(self,path=BASE,data=DATA,auth=AUTH):
        return self.service.handle('POST',path,auth,json.dumps(data).encode())
    def test_create(self):
        self.assertEqual(self.post(),(200,{'ok':True,'code':'pending','invitation_id':I}))
        self.store.create_invitation.assert_called_once_with(I,A,B,'map-v1','rules-v1','{}')
    def test_join_actor(self):
        self.auth.return_value=B
        self.store.act_invitation.return_value={'ok':True,'code':'joined','invitation_id':I,'match_id':I}
        self.assertEqual(self.post(BASE+'/'+I+'/join',{})[0],200)
        self.store.act_invitation.assert_called_once_with(I,B,'join')
    def test_not_enabled(self):
        self.service.invitations=None
        self.assertEqual(self.post()[0],404)
        self.auth.assert_not_called()
    def test_auth_and_injected_actor(self):
        self.assertEqual(self.post(auth='invalid')[0],401)
        self.assertEqual(self.post(data={**DATA,'actor':B})[0],400)
        self.store.create_invitation.assert_not_called()
    def test_method_and_duplicate_json(self):
        self.assertEqual(self.service.handle('GET',BASE,AUTH)[0],405)
        self.assertEqual(self.service.handle('POST',BASE,AUTH,b'{"x":1,"x":2}')[0],400)
        self.store.create_invitation.assert_not_called()
    def test_store_error_mapping(self):
        for code,status in [('invitation_limit',429),('invitation_conflict',409),('unavailable',404)]:
            self.store.create_invitation.return_value={'ok':False,'code':code}
            self.assertEqual(self.post()[0],status)
    def test_parameterized_database_adapter(self):
        conn=MagicMock(); cursor=conn.cursor.return_value.__enter__.return_value
        cursor.fetchone.return_value=({'ok':True},)
        store=PostgresStore(lambda:conn)
        store.create_invitation(I,A,B,'map-v1','rules-v1','{}')
        self.assertEqual(cursor.execute.call_args.args[1],(I,A,B,'map-v1','rules-v1','{}'))
        self.assertNotIn(A,cursor.execute.call_args.args[0])
        store.act_invitation(I,B,'join')
        self.assertEqual(cursor.execute.call_args.args[1],(I,B,'join'))
        self.assertEqual(conn.commit.call_count,2)
        self.assertEqual(conn.close.call_count,2)

if __name__=='__main__': unittest.main()
