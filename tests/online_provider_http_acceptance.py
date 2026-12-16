"""Controlled provider HTTP fixture. Never contact a real Supabase project."""
import argparse
from http.server import BaseHTTPRequestHandler, HTTPServer
import http.client
import json
from pathlib import Path
import subprocess
import tempfile
import threading
import unittest

A = '00000000-0000-0000-0000-000000000001'
B = '00000000-0000-0000-0000-000000000002'
KEY = 'sb_publishable_qa_test_only_123'
PASSWORD = {'email':'qa@example.invalid','password':'test-password-only'}
LOGIN = '/auth/v1/token?grant_type=password'
RENEW = '/auth/v1/token?grant_type=refresh_token'
USER = '/auth/v1/user'


def user(actor):
    return {'id':actor,'role':'authenticated','aud':'authenticated','is_anonymous':False,
            'email':'qa@example.invalid'}


def token(access,refresh):
    return {'access_token':access,'refresh_token':refresh,'expires_in':3600,
            'token_type':'bearer','user':user(A)}


class Fixture:
    def __init__(self):
        self.step=0
        self.errors=[]

    def dispatch(self,method,path,key,bearer,body):
        expected=[
            ('POST',LOGIN,None,PASSWORD,200,token('qa.token.one','refresh_one')),
            ('GET',USER,'Bearer qa.token.one',None,200,user(A)),
            ('POST',RENEW,None,{'refresh_token':'refresh_one'},200,token('qa.token.two','refresh_two')),
            ('GET',USER,'Bearer qa.token.two',None,200,user(A)),
            ('POST',LOGIN,None,PASSWORD,200,token('qa.token.three','refresh_three')),
            ('GET',USER,'Bearer qa.token.three',None,200,user(B)),
            ('POST',LOGIN,None,PASSWORD,302,{}),
        ]
        if self.step>=len(expected) or key!=KEY:
            raise ValueError('unexpected request')
        verb,target,auth,payload,status,result=expected[self.step]
        if (method,path,bearer,body)!=(verb,target,auth,payload):
            raise ValueError('unexpected request')
        self.step+=1
        return status,result


def serve(fixture):
    class Handler(BaseHTTPRequestHandler):
        def setup(self):
            super().setup()
            self.connection.settimeout(5)

        def log_message(self,*args):
            pass

        def request(self):
            try:
                length=int(self.headers.get('Content-Length','0'))
                if not 0<=length<=2048:
                    raise ValueError('body limit')
                raw=self.rfile.read(length)
                if len(raw)!=length:
                    raise ValueError('short body')
                status,result=fixture.dispatch(self.command,self.path,self.headers.get('apikey'),
                    self.headers.get('Authorization'),json.loads(raw) if raw else None)
            except Exception:
                fixture.errors.append('unexpected request')
                status,result=400,{}
            encoded=json.dumps(result).encode()
            self.send_response(status)
            if status==302:
                self.send_header('Location','/redirect-trap')
            self.send_header('Content-Type','application/json')
            self.send_header('Content-Length',str(len(encoded)))
            self.send_header('Cache-Control','no-store')
            self.end_headers()
            self.wfile.write(encoded)

        do_GET=do_POST=request

    return HTTPServer(('127.0.0.1',0),Handler)


def run(godot,root):
    fixture=Fixture()
    with tempfile.TemporaryDirectory(prefix='tarvoka-auth-qa-') as folder,serve(fixture) as server:
        worker=threading.Thread(target=server.serve_forever,daemon=True)
        worker.start()
        try:
            command=[str(godot),'--headless','--path',str(root),'--script',
                'res://tests/test_supabase_session_provider.gd','--',
                f'http://127.0.0.1:{server.server_port}',str(Path(folder)/'journal')]
            try:
                result=subprocess.run(command,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,
                    text=True,timeout=100,check=False)
            except subprocess.TimeoutExpired as exc:
                # subprocess captures bytes on timeout even with text=True.
                partial=exc.stdout or b''
                print(partial.decode('utf-8',errors='replace') if isinstance(partial,bytes) else partial,flush=True)
                print(f'QA timeout after HTTP step {fixture.step}; rejected requests: {len(fixture.errors)}',flush=True)
                raise
            print(result.stdout)
            print(f'QA HTTP steps: {fixture.step}; rejected requests: {len(fixture.errors)}')
            assert result.returncode==0
            assert 'PASS Supabase session adapter: verified identity, rotating renewal, logout, mismatch and redirect rejection' in result.stdout.splitlines()
            assert not any(x in result.stdout for x in ('SCRIPT ERROR:','ERROR:','Assertion failed'))
            assert fixture.step==7 and not fixture.errors
            assert not list(Path(folder).rglob('*.json'))
        finally:
            server.shutdown()
            worker.join(5)
        assert not worker.is_alive()
    print('PASS auth fixture: seven real Godot HTTP requests; no redirect follow or credential persistence')


class FixtureTests(unittest.TestCase):
    def test_login_refresh_mismatch_and_redirect(self):
        f=Fixture()
        sequence=[('POST',LOGIN,None,PASSWORD),('GET',USER,'Bearer qa.token.one',None),
            ('POST',RENEW,None,{'refresh_token':'refresh_one'}),('GET',USER,'Bearer qa.token.two',None),
            ('POST',LOGIN,None,PASSWORD),('GET',USER,'Bearer qa.token.three',None),
            ('POST',LOGIN,None,PASSWORD)]
        results=[f.dispatch(m,p,KEY,a,d) for m,p,a,d in sequence]
        self.assertEqual(results[0][1]['refresh_token'],'refresh_one')
        self.assertEqual(results[2][1]['refresh_token'],'refresh_two')
        self.assertEqual(results[5][1]['id'],B)
        self.assertEqual(results[6][0],302)
        self.assertEqual(f.step,7)

    def test_wrong_key_or_authorization(self):
        f=Fixture()
        for key,bearer in (('sb_secret_test',None),(KEY,'Bearer '+KEY)):
            with self.assertRaises(ValueError):
                f.dispatch('POST',LOGIN,key,bearer,PASSWORD)
        self.assertEqual(f.step,0)

    def test_real_loopback(self):
        f=Fixture()
        with serve(f) as server:
            worker=threading.Thread(target=server.serve_forever,daemon=True)
            worker.start()
            try:
                client=http.client.HTTPConnection('127.0.0.1',server.server_port,timeout=3)
                try:
                    client.request('POST',LOGIN,json.dumps(PASSWORD),{'apikey':KEY,'Content-Type':'application/json'})
                    response=client.getresponse()
                    self.assertEqual(response.status,200)
                    self.assertEqual(json.loads(response.read())['access_token'],'qa.token.one')
                finally:
                    client.close()
            finally:
                server.shutdown()
                worker.join(5)
            self.assertFalse(worker.is_alive())
        self.assertEqual(f.step,1)
        self.assertEqual(f.errors,[])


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
