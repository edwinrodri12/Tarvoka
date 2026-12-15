"""Actual composed runtime, isolated CI only; never connect to production."""
import argparse
import http.client
import json
import os
from pathlib import Path
import sys
import threading
import time
import uuid
from wsgiref.simple_server import make_server, WSGIRequestHandler

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'backend/postgres'))

import jwt
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric import ec
from authority_worker import PostgresStore
from server_application import compose_application, native_application
from test_joint_online_acceptance import fixture_snapshot
from test_map_admission import sample, raw, accept
from test_workshop_joint import connection
from map_admission import canonical_map

RULESET = 'godot-4.3-composed-qa-v1'
ISSUER = 'https://auth.example.invalid/auth/v1'


class QuietHandler(WSGIRequestHandler):
    def log_message(self,*args):
        pass


def run(binary,root):
    if os.environ.get('PGHOST')!='127.0.0.1' or os.environ.get('PGDATABASE')!='tarvoka_composition_qa':
        raise RuntimeError('isolated local QA database required')
    snapshot = fixture_snapshot(binary,root)
    key = ec.generate_private_key(ec.SECP256R1())
    pem = key.public_key().public_bytes(serialization.Encoding.PEM,serialization.PublicFormat.SubjectPublicKeyInfo).decode()
    manifest = json.dumps({'version':1,'ruleset':RULESET,'issuer':ISSUER,'audience':'authenticated',
                           'keys':{'qa':{'alg':'ES256','pem':pem}},'templates':{'valley':snapshot},
                           'workshop_enabled':True}).encode()
    owner,player,stranger,match,publication,order_id = [str(uuid.uuid4()) for _ in range(6)]
    reviewer = PostgresStore(lambda:connection('reviewer'))

    def credential(actor):
        now=int(time.time())
        return jwt.encode({'iss':ISSUER,'aud':'authenticated','sub':actor,'role':'authenticated',
                           'iat':now-1,'exp':now+120},key,algorithm='ES256',headers={'kid':'qa'})

    with native_application(manifest,lambda:connection('service'),binary,root) as app:
        engine=app.service.engine
        assert app.service.admission is app.workshop.admission
        # Reviewer credentials cannot be used by the ordinary runtime.
        try:
            compose_application(manifest,lambda:connection('reviewer'),engine,accept)
        except RuntimeError:
            pass
        else:
            raise AssertionError('reviewer role unexpectedly accepted')

        with make_server('127.0.0.1',0,app,handler_class=QuietHandler) as server:
            worker=threading.Thread(target=server.serve_forever,daemon=True)
            worker.start()

            def request(method,path,actor,body=None,token=None):
                client=http.client.HTTPConnection('127.0.0.1',server.server_port,timeout=30)
                try:
                    headers={'Authorization':'Bearer '+(credential(actor) if token is None else token)}
                    payload=body if type(body) is bytes else json.dumps(body).encode() if body is not None else None
                    if payload is not None:
                        headers['Content-Type']='application/json'
                    client.request(method,path,payload,headers)
                    response=client.getresponse()
                    assert response.getheader('Cache-Control')=='no-store'
                    return response.status,json.loads(response.read())
                finally:
                    client.close()

            try:
                assert request('GET','/v1/profile',owner,token='invalid')[0]==401
                handles=['qa_'+uuid.UUID(actor).hex[:16] for actor in (owner,player)]
                for actor,handle in zip((owner,player),handles):
                    profile={'handle':handle,'discoverable':True}
                    assert request('POST','/v1/profile',actor,profile)==(200,{'ok':True,**profile})
                assert request('POST','/v1/players/lookup',owner,{'handle':handles[1]})[1]['player_id']==player
                invite={'invitation_id':match,'invitee_id':player,'template':'valley'}
                assert request('POST','/v1/invitations',owner,invite)[1]['code']=='pending'
                assert request('GET','/v1/inbox/invitations',player)[1]['items'][0]['id']==match
                assert request('POST','/v1/invitations/'+match+'/join',player,{})[1]['match_id']==match
                battle='/v1/matches/'+match
                assert request('GET',battle,stranger)[0]==404
                status,projection=request('GET',battle,owner)
                assert status==200 and projection['view']['revision']==0
                command={'request_id':order_id,'order':{'version':1,'revision':0,'kind':'end_turn','args':{}}}
                receipt=(200,{'ok':True,'code':'accepted','revision':1})
                assert request('POST',battle+'/orders',owner,command)==receipt
                assert request('POST',battle+'/orders',owner,command)==receipt
                assert request('GET',battle,player)[1]['view']['active_seat']==1

                maps='/v1/workshop/maps'
                submission='/v1/workshop/submissions/'+publication
                document=canonical_map(raw(sample(40,30)))[0]
                assert len(document)>4096
                status,pending=request('POST',submission,owner,document)
                assert status==200 and pending['status']=='pending',pending
                assert request('GET',maps+'/'+publication,player)[0]==404
                assert request('GET','/v1/workshop/submissions',player)[1]['items']==[]
                assert request('POST',submission+'/approve',owner,{})[0]==404
                assert reviewer._call('SELECT tarvoka_online.review_workshop_map(%s::uuid,%s)',(publication,'approve'))['status']=='approved'
                assert request('GET',maps,player)[1]['items'][0]['id']==publication
                assert request('GET',maps+'/'+publication,player)==(200,{'ok':True,'id':publication,'map_id':pending['map_id'],'document':document.decode()})
                rating=maps+'/'+publication+'/rating'
                assert request('POST',rating,owner,{'rating':5})[0]==404
                voted=(200,{'ok':True,'id':publication,'count':1,'total':4,'own_rating':4,'can_rate':True})
                assert request('POST',rating,player,{'rating':4})==voted
                assert request('POST',rating,player,{'rating':4})==voted
                assert request('GET',rating,stranger)[1]['own_rating'] is None
                assert request('POST',maps+'/'+publication+'/report',player,{'reason':'unplayable'})[1]['code']=='reported'
                assert reviewer._call('SELECT tarvoka_online.inspect_workshop_reports(%s::uuid)',(publication,))['reasons']=={'unplayable':1}
                assert reviewer._call('SELECT tarvoka_online.review_workshop_map(%s::uuid,%s)',(publication,'revoke'))['status']=='revoked'
                assert request('GET',rating,player)[0]==404
                assert request('GET',maps+'/'+publication,player)[0]==404
            finally:
                server.shutdown()
                worker.join(5)
            assert not worker.is_alive()
    assert engine.closed and all(worker.process is None for worker in engine.workers)
    print('PASS composed server: verified DB role, signed invitations, persistent battle, Workshop feedback and shutdown')


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('--godot',type=Path,required=True)
    parser.add_argument('--root',type=Path,default=ROOT)
    args=parser.parse_args()
    run(args.godot.resolve(),args.root.resolve())
