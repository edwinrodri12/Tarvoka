"""Native lobby acceptance using the existing controlled provider HTTP server."""
import argparse
import json
from pathlib import Path
import subprocess
import tempfile
import threading
import unittest
import uuid
from online_provider_http_acceptance import A,B,KEY,PASSWORD,LOGIN,USER,user,token,serve

I='00000000-0000-0000-0000-000000000003'
BEARER='Bearer qa.token.one'
VIEW={'version':1,'revision':0,'active_seat':0,'winner':-1,
      'terrain':[['plain']*10 for _ in range(8)],'fog':[['visible']*10 for _ in range(8)],
      'units':[{'id':'map_0','faction':0,'hp':10,'pos':[0,0],'role':'line'}]}
PROFILE={'handle':'qa_player','discoverable':False}


class LobbyFixture:
    def __init__(self):
        self.step=0
        self.errors=[]
        self.invite=None

    def dispatch(self,method,path,key,bearer,body):
        expected=[
            ('POST',LOGIN,KEY,None,PASSWORD,200,token('qa.token.one','refresh_one')),
            ('GET',USER,KEY,BEARER,None,200,user(A)),
            ('GET','/v1/profile',None,BEARER,None,200,{'ok':True,**PROFILE}),
            ('POST','/v1/profile',None,BEARER,dict(PROFILE,discoverable=True),200,{'ok':True,**dict(PROFILE,discoverable=True)}),
            ('POST','/v1/players/lookup',None,BEARER,{'handle':'other'},200,{'ok':True,'handle':'other','player_id':B}),
            ('POST','/v1/invitations',None,BEARER,None,503,{'ok':False,'code':'unavailable'}),
            ('POST','/v1/invitations',None,BEARER,None,200,None),
            ('GET','/v1/inbox/invitations',None,BEARER,None,200,{'ok':True,'items':[{'id':I,'opponent':B,'ruleset':'v1','direction':'incoming','template':'valley','expires_epoch':2000000000}],'next':None}),
            ('POST','/v1/invitations/'+I+'/join',None,BEARER,{},200,{'ok':True,'code':'joined','invitation_id':I,'match_id':I}),
            ('GET','/v1/inbox/matches',None,BEARER,None,200,{'ok':True,'items':[{'id':I,'opponent':B,'ruleset':'v1','seat':0,'revision':0,'active_seat':0,'winner':-1}],'next':None}),
            ('GET','/v1/matches/'+I,None,BEARER,None,200,{'ok':True,'view':VIEW}),
        ]
        if self.step>=len(expected):
            raise ValueError('unexpected request')
        verb,target,pub,auth,payload,status,result=expected[self.step]
        if (method,path,key,bearer)!=(verb,target,pub,auth):
            raise ValueError('unexpected request')
        if self.step in (5,6):
            if type(body) is not dict or set(body)!={'invitation_id','invitee_id','template'} or body['invitee_id']!=B or body['template']!='valley':
                raise ValueError('invitation')
            ident=body['invitation_id']
            if type(ident) is not str or str(uuid.UUID(ident))!=ident or uuid.UUID(ident).version!=4:
                raise ValueError('invitation id')
            if self.step==5:
                self.invite=ident
            elif ident!=self.invite:
                raise ValueError('retry changed UUID')
            else:
                result={'ok':True,'code':'pending','invitation_id':ident}
        elif body!=payload:
            raise ValueError('unexpected body')
        self.step+=1
        return status,result


def run(godot,root):
    fixture=LobbyFixture()
    with tempfile.TemporaryDirectory(prefix='tarvoka-lobby-qa-') as folder,serve(fixture) as server:
        worker=threading.Thread(target=server.serve_forever,daemon=True)
        worker.start()
        try:
            command=[str(godot),'--headless','--path',str(root),'--script','res://tests/test_online_lobby_screen.gd','--',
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
            assert 'PASS Online lobby: actual login, profile, invitation retry, join, scoped match view and logout' in result.stdout.splitlines()
            assert not any(x in result.stdout for x in ('SCRIPT ERROR:','ERROR:','Assertion failed'))
            assert fixture.step==11 and not fixture.errors
            assert not list(Path(folder).rglob('*.json'))
        finally:
            server.shutdown()
            worker.join(5)
        assert not worker.is_alive()
    print('PASS lobby fixture: eleven HTTP exchanges and exact invitation retry')


class FixtureTests(unittest.TestCase):
    def test_complete_sequence(self):
        f=LobbyFixture()
        ident=str(uuid.uuid4())
        invite={'invitation_id':ident,'invitee_id':B,'template':'valley'}
        requests=[('POST',LOGIN,KEY,None,PASSWORD),('GET',USER,KEY,BEARER,None),
                  ('GET','/v1/profile',None,BEARER,None),('POST','/v1/profile',None,BEARER,dict(PROFILE,discoverable=True)),
                  ('POST','/v1/players/lookup',None,BEARER,{'handle':'other'}),
                  ('POST','/v1/invitations',None,BEARER,invite),('POST','/v1/invitations',None,BEARER,invite),
                  ('GET','/v1/inbox/invitations',None,BEARER,None),('POST','/v1/invitations/'+I+'/join',None,BEARER,{}),
                  ('GET','/v1/inbox/matches',None,BEARER,None),('GET','/v1/matches/'+I,None,BEARER,None)]
        replies=[f.dispatch(*request) for request in requests]
        self.assertEqual(replies[5][0],503)
        self.assertEqual(replies[6][1]['invitation_id'],ident)
        self.assertEqual(replies[8][1]['match_id'],I)
        self.assertEqual(replies[10][1]['view'],VIEW)
        self.assertEqual(f.step,11)

    def test_retry_and_credential_isolation(self):
        f=LobbyFixture()
        f.step=5
        invite={'invitation_id':str(uuid.uuid4()),'invitee_id':B,'template':'valley'}
        with self.assertRaises(ValueError):
            f.dispatch('POST','/v1/invitations',KEY,BEARER,invite)
        self.assertEqual(f.step,5)
        f.dispatch('POST','/v1/invitations',None,BEARER,invite)
        with self.assertRaises(ValueError):
            f.dispatch('POST','/v1/invitations',None,BEARER,dict(invite,invitation_id=str(uuid.uuid4())))
        self.assertEqual(f.step,6)
        self.assertEqual(f.dispatch('POST','/v1/invitations',None,BEARER,invite)[1]['invitation_id'],invite['invitation_id'])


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
