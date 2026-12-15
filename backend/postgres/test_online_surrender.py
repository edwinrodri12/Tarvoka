import hashlib
import unittest
from unittest.mock import MagicMock
from authority_worker import canonical_order, submit
from projection_worker import view_match

M,A,R=[f'00000000-0000-0000-0000-{n:012d}' for n in range(1,4)]

class SurrenderTests(unittest.TestCase):
    def test_shared_order_receipt(self):
        store,engine=MagicMock(),MagicMock()
        order={'version':1,'revision':4,'kind':'surrender','args':{}}
        store.surrender.return_value={'ok':True,'code':'accepted','revision':5,'snapshot':'private'}
        result=submit(store,engine,match_id=M,actor_id=A,request_id=R,order=order,ruleset='qa-v1')
        self.assertEqual(result,{'ok':True,'code':'accepted','revision':5})
        store.surrender.assert_called_once_with(M,A,R,hashlib.sha256(canonical_order(order).encode()).hexdigest(),4,'qa-v1')
        store.prepare.assert_not_called()
        engine.apply.assert_not_called()
        store.reset_mock()
        order['args']={'seat':1}
        self.assertEqual(submit(store,engine,match_id=M,actor_id=A,request_id=R,order=order,ruleset='qa-v1')['code'],'invalid_request')
        self.assertEqual(store.mock_calls,[])

    def test_result_overlay_never_exposes_snapshot(self):
        store,engine=MagicMock(),MagicMock()
        view={'version':1,'revision':5,'active_seat':0,'winner':-1,
              'terrain':[['unknown']*10 for _ in range(8)],'fog':[['unknown']*10 for _ in range(8)],'units':[]}
        engine.view.return_value={'ok':True,'view':view}
        store.load.return_value={'ok':True,'code':'ready','seat':0,'revision':5,'ruleset':'v1','snapshot':'private','resigned_seat':1}
        call=lambda: view_match(store,engine,match_id=M,actor_id=A,ruleset='v1')
        self.assertEqual(call(),{'ok':True,'view':dict(view,winner=0)})
        self.assertEqual(view['winner'],-1)
        for invalid in (True,None,-1,2,'1'):
            store.load.return_value['resigned_seat']=invalid
            self.assertFalse(call()['ok'])
        store.load.return_value['resigned_seat']=0
        self.assertEqual(call()['view']['winner'],1)
        view['winner']=0
        self.assertFalse(call()['ok'])

if __name__=='__main__': unittest.main(verbosity=2)
