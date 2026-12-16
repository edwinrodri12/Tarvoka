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
import psycopg
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric import ec
from authority_worker import PostgresStore
from server_application import compose_application, native_application
from test_joint_online_acceptance import fixture_snapshot
from test_map_admission import sample, raw, accept
from test_workshop_joint import connection
from map_admission import canonical_map

RULESET_PREFIX = 'godot-4.3-composed-qa-v1-'
ISSUER = 'https://auth.example.invalid/auth/v1'


class QuietHandler(WSGIRequestHandler):
    def log_message(self,*args):
        pass


def run(binary,root,public_rooms=False):
    allowed_db='tarvoka_qa' if public_rooms else 'tarvoka_composition_qa'
    if os.environ.get('PGHOST')!='127.0.0.1' or os.environ.get('PGDATABASE')!=allowed_db:
        raise RuntimeError('isolated local QA database required')
    snapshot = fixture_snapshot(binary,root)
    # A retained pilot season must not collide with a repeat on the same QA database.
    ruleset = RULESET_PREFIX + uuid.uuid4().hex[:16]
    key = ec.generate_private_key(ec.SECP256R1())
    pem = key.public_key().public_bytes(serialization.Encoding.PEM,serialization.PublicFormat.SubjectPublicKeyInfo).decode()
    manifest = json.dumps({'version':1,'ruleset':ruleset,'issuer':ISSUER,'audience':'authenticated',
                           'keys':{'qa':{'alg':'ES256','pem':pem}},'templates':{'valley':snapshot},
                           'workshop_enabled':True,'public_rooms_enabled':public_rooms,'ranked_enabled':public_rooms}).encode()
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
                # The owner is off-turn. A terminal event must not fabricate a combat kill.
                resignation={'request_id':str(uuid.uuid4()),'order':{'version':1,'revision':1,'kind':'surrender','args':{}}}
                resigned=(200,{'ok':True,'code':'accepted','revision':2})
                assert request('POST',battle+'/orders',stranger,resignation)[0]==404
                assert request('POST',battle+'/orders',owner,resignation)==resigned
                assert request('POST',battle+'/orders',owner,resignation)==resigned
                assert request('POST',battle+'/orders',owner,command)==receipt
                for participant in (owner,player):
                    v=request('GET',battle,participant)[1]['view']
                    assert v['winner']==1 and v['revision']==2
                    assert request('GET','/v1/inbox/matches',participant)[1]['items'][0]['winner']==1
                blocked={'request_id':str(uuid.uuid4()),'order':{'version':1,'revision':2,'kind':'end_turn','args':{}}}
                assert request('POST',battle+'/orders',player,blocked)==(409,{'ok':False,'code':'not_available','revision':2})
                print('PASS signed surrender: off-turn result, exact replay and terminal native projection')
                for participant,seat in ((owner,0),(player,1)):
                    status,history=request('GET','/v1/inbox/history',participant)
                    assert status==200 and len(history['items'])==1 and history['next'] is None
                    item=history['items'][0]
                    assert item['id']==match and item['seat']==seat and item['winner']==1 and item['reason']=='surrender' and item['revision']==2
                assert request('GET','/v1/inbox/history',stranger)==(200,{'ok':True,'items':[],'next':None})
                assert request('GET','/v1/inbox/history/after/'+match,stranger)[0]==404
                print('PASS signed history: private terminal result and cursor authorization')

                if public_rooms:
                    room_owner,room_joiner,quick_a,quick_b,room,qa,qb,order2 = [str(uuid.uuid4()) for _ in range(8)]
                    rooms='/v1/rooms'
                    ticket={'id':room,'template':'valley','mode':'room'}
                    assert request('POST',rooms,room_owner,ticket)==(200,{'ok':True,'code':'waiting','id':room})
                    public=request('GET',rooms,room_joiner)[1]
                    assert len(public['items'])==1 and set(public['items'][0])=={'id','template','expires'}
                    assert public['items'][0]['id']==room and public['next'] is None
                    assert request('GET',rooms+'/active',room_owner)==(200,{'ok':True,'ticket':ticket})
                    assert request('GET',rooms+'/active',room_joiner)==(200,{'ok':True,'ticket':None})
                    assert request('GET',rooms+'/'+room,room_joiner)[0]==404
                    paired=(200,{'ok':True,'code':'matched','id':room,'match_id':room})
                    assert request('POST',rooms+'/'+room+'/join',room_joiner,{})==paired
                    assert request('POST',rooms+'/'+room+'/join',room_joiner,{})==paired
                    assert request('GET',rooms+'/'+room,room_owner)==paired
                    assert request('GET',rooms+'/active',room_owner)==(200,{'ok':True,'ticket':None})
                    assert request('GET','/v1/matches/'+room,stranger)[0]==404
                    assert request('GET','/v1/matches/'+room,room_owner)[1]['view']['revision']==0
                    move={'request_id':order2,'order':{'version':1,'revision':0,'kind':'end_turn','args':{}}}
                    assert request('POST','/v1/matches/'+room+'/orders',room_owner,move)==receipt
                    assert request('GET','/v1/matches/'+room,room_joiner)[1]['view']['active_seat']==1
                    assert request('GET','/v1/inbox/matches',room_joiner)[1]['items'][0]['id']==room
                    assert request('POST',rooms,quick_a,{'id':qa,'template':'valley','mode':'quick'})[1]['code']=='waiting'
                    assert request('GET',rooms,quick_b)[1]['items']==[]
                    qticket={'id':qb,'template':'valley','mode':'quick'}
                    qreceipt=(200,{'ok':True,'code':'matched','id':qb,'match_id':qa})
                    assert request('POST',rooms,quick_b,qticket)==qreceipt
                    assert request('POST',rooms,quick_b,qticket)==qreceipt
                    assert request('GET',rooms+'/'+qa,quick_a)[1]['match_id']==qa
                    assert request('GET','/v1/matches/'+qa,quick_b)[1]['view']['revision']==0
                    print('PASS signed public rooms: private quick pairing, exact join replay, scoped inbox and real turn')

                    # Isolated owner fixture, never available via HTTP.
                    season='qa_'+uuid.uuid4().hex[:16]
                    with psycopg.connect() as db:
                        db.execute("INSERT INTO tarvoka_online.ranked_seasons(id,ruleset,opens_at,closes_at,enabled,queue_enabled) VALUES(%s,%s,clock_timestamp()-interval '1 day',clock_timestamp()+interval '1 day',true,true)",(season,ruleset))
                        db.execute("INSERT INTO tarvoka_online.ranked_templates(season,digest) VALUES(%s,sha256(convert_to(%s,'UTF8')))",(season,snapshot))
                    ra,rb,rx,ry,observer=[str(uuid.uuid4()) for _ in range(5)]
                    queue='/v1/ranked/queue'
                    for actor in (ra,rb):
                        profile={'handle':'qa_'+uuid.UUID(actor).hex[:16],'discoverable':True}
                        assert request('POST','/v1/profile',actor,profile)[0]==200
                        assert request('POST','/v1/ranked/consent',actor,{'season':season,'opted_in':True})==(200,{'ok':True,'season':season,'opted_in':True})
                    assert request('GET',queue,ra)==(200,{'ok':True,'season':season,'templates':['valley'],'turn_seconds':172800,'ticket':None,'can_enqueue':True})
                    base={'season':season,'template':'valley','turn_seconds':172800}
                    first=dict(base,id=rx); second=dict(base,id=ry)
                    assert request('POST',queue,ra,first)[1]['ticket']['status']=='waiting'
                    status,matched=request('POST',queue,rb,second)
                    assert status==200 and matched['ticket']['status']=='matched'
                    match_id=matched['ticket']['match_id']
                    assert match_id not in (rx,ry)
                    assert request('POST',queue,rb,second)==(200,matched)
                    recovered=request('GET',queue,ra)[1]
                    assert recovered['ticket']['match_id']==match_id and recovered['can_enqueue'] is False
                    assert request('GET',queue,observer)[1]['ticket'] is None
                    assert request('GET','/v1/matches/'+match_id,observer)[0]==404
                    seats={actor:request('GET','/v1/inbox/matches',actor)[1]['items'][0]['seat'] for actor in (ra,rb)}
                    turn_actor=ra if seats[ra]==0 else rb
                    claimant=rb if turn_actor==ra else ra
                    view=request('GET','/v1/matches/'+match_id,claimant)[1]['view']
                    assert view['revision']==0 and view['deadline_epoch']>int(time.time()) and view['timeout_claimable'] is False
                    assert request('POST','/v1/matches/'+match_id+'/orders',turn_actor,{'request_id':str(uuid.uuid4()),'order':{'version':1,'revision':0,'kind':'end_turn','args':{}}})==(200,{'ok':True,'code':'accepted','revision':1})
                    # Expire the fixture only in the disposable database.
                    with psycopg.connect() as db:
                        db.execute("UPDATE tarvoka_online.match_turn_clocks SET deadline_at=clock_timestamp()-interval '1 second' WHERE match_id=%s",(match_id,))
                    view=request('GET','/v1/matches/'+match_id,turn_actor)[1]['view']
                    assert view['revision']==1 and view['timeout_claimable'] is True
                    claim={'request_id':str(uuid.uuid4()),'order':{'version':1,'revision':1,'kind':'claim_timeout','args':{}}}
                    accepted=(200,{'ok':True,'code':'accepted','revision':2})
                    assert request('POST','/v1/matches/'+match_id+'/orders',turn_actor,claim)==accepted
                    assert request('POST','/v1/matches/'+match_id+'/orders',turn_actor,claim)==accepted
                    assert request('GET','/v1/matches/'+match_id,claimant)[1]['view']['winner']==0
                    assert request('GET','/v1/inbox/history',turn_actor)[1]['items'][0]['reason']=='timeout'
                    assert request('GET','/v1/ranked',turn_actor)[1]['own']['games']==0
                    print('PASS signed ranked queue: opt-in, exact pairing, real turn, timeout and private history')


                maps='/v1/workshop/maps'
                search='/v1/workshop/search'
                search_filter={'query':'','width':40,'after':None}
                submission='/v1/workshop/submissions/'+publication
                document=canonical_map(raw(sample(40,30)))[0]
                assert len(document)>4096
                status,pending=request('POST',submission,owner,document)
                assert status==200 and pending['status']=='pending',pending
                assert request('POST',search,stranger,search_filter)==(200,{'ok':True,'items':[],'next':None})
                assert request('GET',maps+'/'+publication,player)[0]==404
                assert request('GET','/v1/workshop/submissions',player)[1]['items']==[]
                assert request('POST',submission+'/approve',owner,{})[0]==404
                assert reviewer._call('SELECT tarvoka_online.review_workshop_map(%s::uuid,%s)',(publication,'approve'))['status']=='approved'
                approved_item=request('GET',maps,player)[1]['items'][0]
                assert approved_item['id']==publication
                assert request('POST',search,stranger,search_filter)==(200,{'ok':True,'items':[approved_item],'next':None})
                assert request('POST',search,stranger,dict(search_filter,width=10))==(200,{'ok':True,'items':[],'next':None})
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
                assert request('POST',search,stranger,search_filter)==(200,{'ok':True,'items':[],'next':None})
                print('PASS signed workshop search: approved metadata, size and revocation scope')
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
    parser.add_argument('--public-rooms',action='store_true')
    args=parser.parse_args()
    run(args.godot.resolve(),args.root.resolve(),args.public_rooms)
