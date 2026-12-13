#!/usr/bin/env python3
"""Actual PostgreSQL + Godot integration. Isolated QA only, never production."""
import argparse
from concurrent.futures import ThreadPoolExecutor
import hashlib
import http.client
import json
from pathlib import Path
import secrets
import sys
import tempfile
import threading
import time
import uuid
from wsgiref.simple_server import make_server, WSGIRequestHandler

import jwt
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric import ec

import psycopg

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tests"))
from online_process_acceptance import Host, blank_map, free_port
from authority_worker import PostgresStore, submit
from godot_process_engine import GodotProcessEngine
from persistent_engine import PersistentEngine
from projection_worker import view_match
from match_service import MatchService
from token_verifier import TokenVerifier
from http_adapter import MatchWSGI
from invitation_service import Invitations
from player_inbox import PlayerInbox
from player_directory import PlayerDirectory

RULESET = "godot-4.3-online-v1"


def service_connection():
    conn = psycopg.connect()
    try:
        conn.execute("SET ROLE service_role")
        return conn
    except Exception:
        conn.close()
        raise


def fixture_snapshot(binary, root):
    with tempfile.TemporaryDirectory(prefix="tarvoka-joint-qa-") as directory:
        folder = Path(directory)
        host = Host(binary, root, folder, {"mode":"create","port":free_port(),
                    "journal_prefix":str(folder / "journal"),"map":blank_map(),
                    "tokens":[secrets.token_hex(32),secrets.token_hex(32)]})
        host.stop()
        record = json.loads((folder / "journal.0.json").read_text())
        payload = record["payload"]
        assert record["generation"] == 0
        assert record["sha256"] == hashlib.sha256(("0:" + payload).encode()).hexdigest()
        return json.loads(payload)["snapshot"]


def make_match(snapshot, actors):
    match = str(uuid.uuid4())
    with service_connection() as conn:
        conn.execute("INSERT INTO tarvoka_online.matches(id,seat0,seat1,ruleset,snapshot) VALUES (%s,%s,%s,%s,%s)",
                     (match, *actors, RULESET, snapshot))
    return match


def order(revision, kind, args=None):
    return {"version":1,"revision":revision,"kind":kind,"args":args or {}}


def assert_counts(match, revision):
    # Privileged QA observation, not available to the application role.
    with psycopg.connect() as conn:
        row = conn.execute("SELECT revision, (SELECT count(*) FROM tarvoka_online.accepted_orders WHERE match_id=m.id) FROM tarvoka_online.matches m WHERE id=%s",
                           (match,)).fetchone()
    assert row == (revision, revision), row


def run(binary, root, persistent=False):
    if persistent:
        command = [str(binary),"--headless","--max-fps","60","--path",str(root),"--script",
                   "res://scripts/online/PersistentOrderWorkerV1.gd","--"]
        with PersistentEngine(command,size=2,acquire_timeout=2) as engine:
            run_with_engine(binary,root,engine)
    else:
        engine = GodotProcessEngine([str(binary),"--headless","--path",str(root),"--script",
                                     "res://scripts/online/TrustedOrderWorkerV1.gd","--"])
        run_with_engine(binary,root,engine)


def run_with_engine(binary, root, engine):
    store = PostgresStore(service_connection)
    snapshot = fixture_snapshot(binary, root)
    actors = [str(uuid.uuid4()) for _ in range(2)]
    stranger = str(uuid.uuid4())
    match = make_match(snapshot, actors)
    other_match = make_match(snapshot, [str(uuid.uuid4()),str(uuid.uuid4())])

    def send(actor, request, command, use_engine=engine, match_id=match):
        return submit(store,use_engine,match_id=match_id,actor_id=actor,
                      request_id=request,order=command,ruleset=RULESET)

    def view(actor, match_id=match):
        return view_match(store,engine,match_id=match_id,actor_id=actor,ruleset=RULESET)

    assert view(stranger) == {"ok":False,"code":"unavailable"}
    assert view(actors[0],other_match) == {"ok":False,"code":"unavailable"}
    a, b = [view(actor)["view"] for actor in actors]
    assert [u["id"] for u in a["units"]] == ["map_0"]
    assert [u["id"] for u in b["units"]] == ["map_1"]
    assert a["terrain"][7][9] == b["terrain"][0][0] == "unknown"
    assert "snapshot" not in a and "contacts" not in b
    move = order(0,"move",{"unit":"map_0","x":1,"y":0})
    rid = str(uuid.uuid4())
    assert send(actors[1],rid,move)["code"] == "not_available"
    assert send(actors[0],rid,move,match_id=other_match)["code"] == "unavailable"
    assert send(actors[0],str(uuid.uuid4()),order(0,"attack",{"attacker":"map_0","defender":"map_1"}))["code"] == "illegal_order"
    assert_counts(match,0)
    accepted = send(actors[0],rid,move)
    assert accepted == {"ok":True,"code":"accepted","revision":1}
    # Replays must not invoke the engine, including after a turn change.
    class NoEngine:
        def apply(self, *args):
            raise AssertionError("accepted request must replay before engine")
    assert send(actors[0],rid,move,NoEngine()) == accepted
    assert send(actors[0],rid,order(0,"end_turn"))["code"] == "request_id_conflict"
    assert view(actors[0])["view"]["units"][0]["pos"] == [1,0]
    assert send(actors[0],str(uuid.uuid4()),order(1,"end_turn"))["revision"] == 2
    assert send(actors[0],rid,move,NoEngine()) == accepted

    def race(command, ids, revision, actor):
        barrier = threading.Barrier(2)
        class SynchronizedEngine:
            def apply(self, *args):
                barrier.wait(timeout=15)
                return engine.apply(*args)
        synchronized = SynchronizedEngine()
        with ThreadPoolExecutor(max_workers=2) as pool:
            futures = [pool.submit(send,actor,request,command,synchronized) for request in ids]
            results = [f.result(timeout=60) for f in futures]
        assert_counts(match,revision)
        return results

    ids = [str(uuid.uuid4()),str(uuid.uuid4())]
    results = race(order(2,"move",{"unit":"map_1","x":8,"y":7}),ids,3,actors[1])
    assert sorted(x["code"] for x in results) == ["accepted","stale_revision"], results
    duplicate = str(uuid.uuid4())
    results = race(order(3,"end_turn"),[duplicate,duplicate],4,actors[1])
    assert results == [{"ok":True,"code":"accepted","revision":4}]*2, results
    assert view(actors[0])["view"]["active_seat"] == 0
    assert view(actors[1])["view"]["units"][0]["pos"] == [8,7]
    assert_counts(other_match,0)
    assert_signed_http(store,engine,snapshot)
    print("PASS joint online integration: Godot, PostgreSQL, privacy, replay and concurrent CAS")


def assert_signed_http(store, engine, snapshot):
    actors = [str(uuid.uuid4()) for _ in range(2)]
    stranger = str(uuid.uuid4())
    match = str(uuid.uuid4())
    key = ec.generate_private_key(ec.SECP256R1())
    wrong_key = ec.generate_private_key(ec.SECP256R1())
    public = key.public_key().public_bytes(serialization.Encoding.PEM,
                                          serialization.PublicFormat.SubjectPublicKeyInfo)
    issuer = "https://auth.example.invalid/auth/v1"
    verifier = TokenVerifier(issuer=issuer, audience="authenticated",
                             public_keys={"qa": ("ES256", public)})
    service = MatchService(store, engine, verifier, RULESET,
                           invitations=Invitations(store, {"qa-map-v1":snapshot}, RULESET),
                           inbox=PlayerInbox(store),directory=PlayerDirectory(store))
    path = "/v1/matches/" + match

    def token(actor, private=key):
        now = int(time.time())
        return jwt.encode({"iss":issuer,"aud":"authenticated","sub":actor,
                           "role":"authenticated","iat":now-1,"exp":now+120},
                          private,algorithm="ES256",headers={"kid":"qa"})

    class QuietHandler(WSGIRequestHandler):
        def log_message(self, *args):
            pass

    with make_server("127.0.0.1",0,MatchWSGI(service),handler_class=QuietHandler) as server:
        worker = threading.Thread(target=server.serve_forever,daemon=True)
        worker.start()

        def request(method, route, credential, body=None):
            client = http.client.HTTPConnection("127.0.0.1",server.server_port,timeout=30)
            try:
                headers = {"Authorization":"Bearer "+credential}
                payload = None if body is None else json.dumps(body).encode()
                if payload is not None:
                    headers["Content-Type"] = "application/json"
                client.request(method,route,payload,headers)
                response = client.getresponse()
                assert response.getheader("Cache-Control")=="no-store"
                return response.status,json.loads(response.read())
            finally:
                client.close()

        try:
            assert request("GET",path,token(actors[0],wrong_key))[0]==401
            assert request("GET",path,token(stranger))==(404,{"ok":False,"code":"unavailable"})
            handles = ["qa_"+uuid.UUID(actor).hex[:16] for actor in actors]
            for seat in (0,1):
                profile = {"handle":handles[seat],"discoverable":False}
                assert request("POST","/v1/profile",token(actors[seat]),profile)==(200,{"ok":True,**profile})
            assert request("GET","/v1/profile",token(actors[0]))==(200,{"ok":True,"handle":handles[0],"discoverable":False})
            lookup = {"handle":handles[1]}
            assert request("POST","/v1/players/lookup",token(actors[0]),lookup)==(404,{"ok":False,"code":"unavailable"})
            assert request("POST","/v1/profile",token(actors[1]),{"handle":handles[1],"discoverable":True})[0]==200
            status, discovered = request("POST","/v1/players/lookup",token(actors[0]),lookup)
            assert status==200 and discovered=={"ok":True,"player_id":actors[1],"handle":handles[1]}
            assert request("POST","/v1/players/lookup",token(stranger),lookup)[0]==404
            create = {"invitation_id":match,"invitee_id":discovered["player_id"],"template":"qa-map-v1"}
            pending = (200,{"ok":True,"code":"pending","invitation_id":match})
            assert request("POST","/v1/invitations",token(actors[0]),create)==pending
            assert request("POST","/v1/invitations",token(actors[0]),create)==pending
            for seat, direction in ((0,"outgoing"),(1,"incoming")):
                status, inbox = request("GET","/v1/inbox/invitations",token(actors[seat]))
                assert status==200 and len(inbox["items"])==1
                item = inbox["items"][0]
                assert item["id"]==match and item["direction"]==direction
                assert item["opponent"]==actors[1-seat] and item["template"]=="qa-map-v1"
            assert request("GET","/v1/inbox/invitations",token(stranger))==(200,{"ok":True,"items":[],"next":None})
            join = "/v1/invitations/"+match+"/join"
            assert request("GET",path,token(actors[0]))[0]==404
            assert request("POST",join,token(stranger),{})[0]==404
            joined = (200,{"ok":True,"code":"joined","invitation_id":match,"match_id":match})
            assert request("POST",join,token(actors[1]),{})==joined
            assert request("POST",join,token(actors[1]),{})==joined
            for seat in (0,1):
                assert request("GET","/v1/inbox/invitations",token(actors[seat]))==(200,{"ok":True,"items":[],"next":None})
                status, inbox = request("GET","/v1/inbox/matches",token(actors[seat]))
                assert status==200 and inbox["items"]==[{"id":match,"opponent":actors[1-seat],
                    "ruleset":RULESET,"seat":seat,"revision":0,"active_seat":0,"winner":-1}]
            status, a = request("GET",path,token(actors[0]))
            assert status==200 and [u["id"] for u in a["view"]["units"]]==["map_0"]
            status, b = request("GET",path,token(actors[1]))
            assert status==200 and [u["id"] for u in b["view"]["units"]]==["map_1"]
            body = {"request_id":str(uuid.uuid4()),"order":order(0,"end_turn")}
            assert request("POST",path+"/orders",token(actors[1]),body)[0]==409
            accepted = request("POST",path+"/orders",token(actors[0]),body)
            assert accepted==(200,{"ok":True,"code":"accepted","revision":1})
            assert request("POST",path+"/orders",token(actors[0]),body)==accepted
            status, b = request("GET",path,token(actors[1]))
            assert status==200 and b["view"]["active_seat"]==1
            assert_counts(match,1)
            status, inbox = request("GET","/v1/inbox/matches",token(actors[1]))
            assert status==200 and inbox["items"][0]["revision"]==1 and inbox["items"][0]["active_seat"]==1
        finally:
            server.shutdown()
            worker.join(5)
        assert not worker.is_alive()


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--godot",type=Path,required=True)
    parser.add_argument("--root",type=Path,default=ROOT)
    parser.add_argument("--persistent",action="store_true")
    args = parser.parse_args()
    run(args.godot.resolve(),args.root.resolve(),persistent=args.persistent)
