"""Controlled tactical HTTP fixture: no combat engine or real provider."""
import argparse
from pathlib import Path
import subprocess
import tempfile
import threading
import unittest
import uuid
from online_provider_http_acceptance import A,B,KEY,PASSWORD,LOGIN,USER,user,token,serve

I='00000000-0000-0000-0000-000000000003'
BEARER='Bearer qa.token.one'
MATCH='/v1/matches/'+I


def view(revision):
    terrain=[['plain']*10 for _ in range(8)]
    fog=[['visible']*10 for _ in range(8)]
    terrain[7][9]=fog[7][9]='unknown'
    return {'version':1,'revision':revision,'active_seat':int(revision>=3),'winner':-1,
            'terrain':terrain,'fog':fog,'units':[
                {'id':'map_0','faction':0,'hp':10,'pos':[int(revision>=1),0],'role':'line'},
                {'id':'map_1','faction':1,'hp':4 if revision>=2 else 10,'pos':[2,0],'role':'line'}]}


class BattleFixture:
    def __init__(self):
        self.step=0
        self.errors=[]
        self.move=None
        self.receipts=set()

    def dispatch(self,method,path,key,bearer,body):
        steps=[
            ('POST',LOGIN,KEY,None,PASSWORD,200,token('qa.token.one','refresh_one')),
            ('GET',USER,KEY,BEARER,None,200,user(A)),
            ('GET','/v1/inbox/matches',None,BEARER,None,200,{'ok':True,'items':[{'id':I,'opponent':B,'ruleset':'v1','seat':0,'revision':0,'active_seat':0,'winner':-1}],'next':None}),
            ('GET',MATCH,None,BEARER,None,200,{'ok':True,'view':view(0)}),
            ('POST',MATCH+'/orders',None,BEARER,None,503,{'ok':False,'code':'unavailable'}),
            ('POST',MATCH+'/orders',None,BEARER,None,200,{'ok':True,'code':'accepted','revision':1}),
            ('GET',MATCH,None,BEARER,None,200,{'ok':True,'view':view(1)}),
            ('POST',MATCH+'/orders',None,BEARER,None,200,{'ok':True,'code':'accepted','revision':2}),
            ('GET',MATCH,None,BEARER,None,200,{'ok':True,'view':view(2)}),
            ('POST',MATCH+'/orders',None,BEARER,None,200,{'ok':True,'code':'accepted','revision':3}),
            ('GET',MATCH,None,BEARER,None,200,{'ok':True,'view':view(3)}),
        ]
        if self.step>=len(steps):
            raise ValueError('unexpected request')
        verb,target,pub,auth,payload,status,result=steps[self.step]
        if (method,path,key,bearer)!=(verb,target,pub,auth):
            raise ValueError('unexpected request')
        if self.step in (4,5,7,9):
            order={4:(0,'move',{'unit':'map_0','x':1,'y':0}),5:(0,'move',{'unit':'map_0','x':1,'y':0}),
                   7:(1,'attack',{'attacker':'map_0','defender':'map_1'}),9:(2,'end_turn',{})}[self.step]
            if type(body) is not dict or set(body)!={'request_id','order'} or body['order']!={'version':1,'revision':order[0],'kind':order[1],'args':order[2]}:
                raise ValueError('order')
            ident=body['request_id']
            if type(ident) is not str or str(uuid.UUID(ident))!=ident or uuid.UUID(ident).version!=4:
                raise ValueError('order id')
            if self.step==5:
                if body!=self.move:
                    raise ValueError('retry changed request')
            else:
                if ident in self.receipts:
                    raise ValueError('reused receipt')
                self.receipts.add(ident)
                if self.step==4:
                    self.move=body
        elif body!=payload:
            raise ValueError('unexpected body')
        self.step+=1
        return status,result


def run(godot,root):
    fixture=BattleFixture()
    with tempfile.TemporaryDirectory(prefix='tarvoka-battle-qa-') as folder,serve(fixture) as server:
        worker=threading.Thread(target=server.serve_forever,daemon=True)
        worker.start()
        try:
            command=[str(godot),'--headless','--path',str(root),'--script','res://tests/test_online_battle_screen.gd','--',
                     f'http://127.0.0.1:{server.server_port}',str(Path(folder)/'journal')]
            try:
                result=subprocess.run(command,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True,timeout=120,check=False)
            except subprocess.TimeoutExpired as exc:
                # subprocess captures bytes on timeout even with text=True.
                partial=exc.stdout or b''
                print(partial.decode('utf-8',errors='replace') if isinstance(partial,bytes) else partial,flush=True)
                print(f'QA timeout after HTTP step {fixture.step}; rejected requests: {len(fixture.errors)}',flush=True)
                raise
            print(result.stdout)
            print(f'QA HTTP steps: {fixture.step}; rejected requests: {len(fixture.errors)}')
            assert result.returncode==0
            assert 'PASS Online tactical screen: scoped fog, exact retry, confirmed move, attack and end turn' in result.stdout.splitlines()
            assert not any(x in result.stdout for x in ('SCRIPT ERROR:','ERROR:','Assertion failed'))
            assert fixture.step==11 and not fixture.errors and len(fixture.receipts)==3
            assert not list(Path(folder).rglob('*.json'))
        finally:
            server.shutdown()
            worker.join(5)
        assert not worker.is_alive()
    print('PASS tactical fixture: eleven HTTP exchanges, three unique orders and one exact retry')


class FixtureTests(unittest.TestCase):
    def test_order_replay_and_projection(self):
        f=BattleFixture()
        f.step=4
        move={'request_id':str(uuid.uuid4()),'order':{'version':1,'revision':0,'kind':'move','args':{'unit':'map_0','x':1,'y':0}}}
        self.assertEqual(f.dispatch('POST',MATCH+'/orders',None,BEARER,move)[0],503)
        with self.assertRaises(ValueError):
            f.dispatch('POST',MATCH+'/orders',None,BEARER,dict(move,request_id=str(uuid.uuid4())))
        self.assertEqual(f.dispatch('POST',MATCH+'/orders',None,BEARER,move)[1]['revision'],1)
        self.assertEqual(f.dispatch('GET',MATCH,None,BEARER,None)[1]['view']['units'][0]['pos'],[1,0])
        attack={'request_id':str(uuid.uuid4()),'order':{'version':1,'revision':1,'kind':'attack','args':{'attacker':'map_0','defender':'map_1'}}}
        self.assertEqual(f.dispatch('POST',MATCH+'/orders',None,BEARER,attack)[1]['revision'],2)
        self.assertEqual(f.dispatch('GET',MATCH,None,BEARER,None)[1]['view']['units'][1]['hp'],4)
        end={'request_id':str(uuid.uuid4()),'order':{'version':1,'revision':2,'kind':'end_turn','args':{}}}
        self.assertEqual(f.dispatch('POST',MATCH+'/orders',None,BEARER,end)[1]['revision'],3)
        self.assertEqual(f.dispatch('GET',MATCH,None,BEARER,None)[1]['view']['active_seat'],1)
        self.assertEqual(len(f.receipts),3)
        self.assertEqual(f.step,11)

    def test_no_hidden_target_or_credential_override(self):
        f=BattleFixture()
        f.step=4
        bad={'request_id':str(uuid.uuid4()),'order':{'version':1,'revision':0,'kind':'attack','args':{'attacker':'map_0','defender':'hidden'}}}
        with self.assertRaises(ValueError):
            f.dispatch('POST',MATCH+'/orders',None,BEARER,bad)
        self.assertEqual(f.step,4)
        self.assertEqual(view(0)['terrain'][7][9],'unknown')
        self.assertEqual(view(0)['fog'][7][9],'unknown')


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('--godot',type=Path)
    parser.add_argument('--root',type=Path,default=Path.cwd())
    parser.add_argument('--self-test',action='store_true')
    args=parser.parse_args()
    if args.self_test:
        unittest.main(argv=[__file__],verbosity=2)
    else:
        if args.godot is None:
            parser.error('--godot required')
        run(args.godot.resolve(),args.root.resolve())
