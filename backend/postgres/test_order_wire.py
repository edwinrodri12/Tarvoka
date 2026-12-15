"""Reject malformed tactical envelopes before DB or native engine work."""
import json
import unittest
from unittest.mock import MagicMock
from authority_worker import canonical_order, submit
from match_service import MatchService

A,M,R = [f'00000000-0000-0000-0000-{n:012d}' for n in range(1,4)]
VALID = {'move':{'unit':'map_0','x':39,'y':29},'attack':{'attacker':'a','defender':'b'},
         'purchase':{'role':'line','x':0,'y':0},'resupply':{'unit':'a'},
         'deploy_camp':{'unit':'a','kind':'medico'},'attack_camp':{'attacker':'a','x':1,'y':2},'end_turn':{}}


def order(kind, args):
    return {'version':1,'revision':0,'kind':kind,'args':args}


class WireTests(unittest.TestCase):
    def test_all_seven_orders_preserve_canonical_digest(self):
        for kind,args in VALID.items():
            with self.subTest(kind=kind):
                command=order(kind,args)
                self.assertEqual(canonical_order(command),json.dumps(command,ensure_ascii=False,sort_keys=True,separators=(',',':'),allow_nan=False))

    def test_missing_and_extra_fields_all_orders(self):
        for kind,args in VALID.items():
            with self.subTest(kind=kind):
                with self.assertRaises(ValueError): canonical_order(order(kind,{**args,'seat':0}))
                for key in args:
                    with self.assertRaises(ValueError): canonical_order(order(kind,{k:v for k,v in args.items() if k!=key}))

    def test_coordinate_bounds_types_and_legacy_integral_float(self):
        for value in (-1,40,True,0.5,'1',None,float('inf'),float('nan'),[1],10**100):
            with self.assertRaises(ValueError): canonical_order(order('move',{'unit':'a','x':value,'y':0}))
        with self.assertRaises(ValueError): canonical_order(order('move',{'unit':'a','x':0,'y':30}))
        # Preserve previously valid wire hashes, including integral floats.
        self.assertIn('"x":1.0',canonical_order(order('move',{'unit':'a','x':1.0,'y':0})))

    def test_tokens_and_camp_variants(self):
        for token in ('','x'*65,True,[],{}):
            with self.assertRaises(ValueError): canonical_order(order('resupply',{'unit':token}))
        for kind in ('suministros','reconocimiento','defensivo','medico'):
            self.assertTrue(canonical_order(order('deploy_camp',{'unit':'a','kind':kind})))
        for kind in ('unknown',[],True):
            with self.assertRaises(ValueError): canonical_order(order('deploy_camp',{'unit':'a','kind':kind}))

    def test_unknown_and_malformed_orders_do_not_access_database_or_engine(self):
        store,engine=MagicMock(),MagicMock()
        for command in (order('teleport',{}),order('move',{'unit':'a','x':0,'y':0,'snapshot':{}}),order('end_turn',{'deep':[[[]]]})):
            self.assertEqual(submit(store,engine,match_id=M,actor_id=A,request_id=R,order=command,ruleset='v1'),{'ok':False,'code':'invalid_request'})
        self.assertEqual(store.mock_calls,[]); self.assertEqual(engine.mock_calls,[])

    def test_http_boundary_rejects_before_worker(self):
        store,engine=MagicMock(),MagicMock()
        service=MatchService(store,engine,lambda token:A,'v1')
        body=json.dumps({'request_id':R,'order':order('move',{'unit':'a','x':False,'y':0})}).encode()
        self.assertEqual(service.handle('POST','/v1/matches/'+M+'/orders','Bearer verified',body),(400,{'ok':False,'code':'invalid_request'}))
        self.assertEqual(store.mock_calls,[]); self.assertEqual(engine.mock_calls,[])


if __name__=='__main__': unittest.main(verbosity=2)
