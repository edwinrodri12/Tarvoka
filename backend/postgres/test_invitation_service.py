import unittest
from unittest.mock import MagicMock
from invitation_service import Invitations

A,B,I = [f'00000000-0000-0000-0000-{n:012d}' for n in range(1,4)]
DATA = {'invitation_id':I,'invitee_id':B,'template':'valley-v1'}

class Tests(unittest.TestCase):
    def setUp(self):
        self.store=MagicMock()
        self.service=Invitations(self.store,{'valley-v1':'{"trusted":true}'},'rules-v1')
        self.store.create_invitation.return_value={'ok':True,'code':'pending','invitation_id':I,'snapshot':'secret'}
    def test_create_trusted_snapshot(self):
        self.assertEqual(self.service.create(A,DATA),{'ok':True,'code':'pending','invitation_id':I})
        self.store.create_invitation.assert_called_once_with(I,A,B,'valley-v1','rules-v1','{"trusted":true}')
    def test_reject_injection(self):
        for key in ('actor','snapshot','ruleset','seat'):
            self.assertEqual(self.service.create(A,{**DATA,key:'x'})['code'],'invalid_request')
        self.store.create_invitation.assert_not_called()
    def test_bad_identity_and_self(self):
        for data in ({**DATA,'invitee_id':A},{**DATA,'invitation_id':'x'},{**DATA,'template':'../x'}):
            self.assertEqual(self.service.create(A,data)['code'],'invalid_request')
        self.store.create_invitation.assert_not_called()
    def test_unknown_template(self):
        self.assertEqual(self.service.create(A,{**DATA,'template':'other'})['code'],'template_unavailable')
        self.store.create_invitation.assert_not_called()
    def test_join_and_replay(self):
        receipt={'ok':True,'code':'joined','invitation_id':I,'match_id':I}
        self.store.act_invitation.return_value={**receipt,'snapshot':'private'}
        self.assertEqual(self.service.act(B,I,'join',{}),receipt)
        self.assertEqual(self.service.act(B,I,'join',{}),receipt)
        self.store.act_invitation.assert_called_with(I,B,'join')
    def test_join_body_and_actions(self):
        self.assertEqual(self.service.act(B,I,'join',{'actor':A})['code'],'invalid_request')
        self.assertEqual(self.service.act(B,I,'delete',{})['code'],'invalid_request')
        self.store.act_invitation.assert_not_called()
    def test_cancel(self):
        receipt={'ok':True,'code':'cancelled','invitation_id':I}
        self.store.act_invitation.return_value=receipt
        self.assertEqual(self.service.act(A,I,'cancel',{}),receipt)
    def test_mismatched_receipt(self):
        self.store.act_invitation.return_value={'ok':True,'code':'joined','invitation_id':I,'match_id':A}
        self.assertEqual(self.service.act(B,I,'join',{}),{'ok':False,'code':'unavailable'})
    def test_errors_and_conflicts(self):
        self.store.create_invitation.return_value={'ok':False,'code':'invitation_conflict','snapshot':'secret'}
        self.assertEqual(self.service.create(A,DATA),{'ok':False,'code':'invitation_conflict'})
        self.store.create_invitation.side_effect=RuntimeError('secret')
        self.assertEqual(self.service.create(A,DATA),{'ok':False,'code':'unavailable'})

if __name__=='__main__': unittest.main()
