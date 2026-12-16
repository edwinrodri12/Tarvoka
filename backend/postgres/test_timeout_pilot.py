import unittest
from unittest.mock import MagicMock
from authority_worker import submit
from projection_worker import view_match

M,A,R=[f'00000000-0000-0000-0000-{n:012d}' for n in range(1,4)]

class TimeoutTests(unittest.TestCase):
    def test_timeout_bypasses_combat_and_accepts_only_empty_args(self):
        store,engine=MagicMock(),MagicMock()
        store.claim_timeout.return_value={'ok':True,'code':'accepted','revision':3,'snapshot':'secret'}
        order={'version':1,'revision':2,'kind':'claim_timeout','args':{}}
        self.assertEqual(submit(store,engine,match_id=M,actor_id=A,request_id=R,order=order,ruleset='qa-v1'),{'ok':True,'code':'accepted','revision':3})
        store.claim_timeout.assert_called_once()
        store.prepare.assert_not_called()
        engine.apply.assert_not_called()
        order['args']={'deadline_epoch':0}
        self.assertEqual(submit(store,engine,match_id=M,actor_id=A,request_id=R,order=order,ruleset='qa-v1')['code'],'invalid_request')

    def test_projection_only_trusted_clock_fields(self):
        store,engine=MagicMock(),MagicMock()
        view={'version':1,'revision':2,'active_seat':1,'winner':-1,'terrain':[['unknown']*10 for _ in range(8)],'fog':[['unknown']*10 for _ in range(8)],'units':[]}
        engine.view.return_value={'ok':True,'view':view}
        data={'ok':True,'code':'ready','revision':2,'seat':0,'ruleset':'qa-v1','snapshot':'private','deadline_epoch':1800000000,'timeout_claimable':True}
        store.load.return_value=data
        call=lambda:view_match(store,engine,match_id=M,actor_id=A,ruleset='qa-v1')
        self.assertEqual(call(),{'ok':True,'view':dict(view,deadline_epoch=1800000000,timeout_claimable=True)})
        for invalid in (False,0,-1,1800000000.0,'1800000000'):
            data['deadline_epoch']=invalid
            self.assertFalse(call()['ok'])
        data['deadline_epoch']=1800000000
        data['seat']=1
        self.assertFalse(call()['ok'])
        data['timeout_claimable']=False
        self.assertTrue(call()['ok'])
        del data['deadline_epoch']
        self.assertFalse(call()['ok'])

if __name__=='__main__': unittest.main(verbosity=2)
