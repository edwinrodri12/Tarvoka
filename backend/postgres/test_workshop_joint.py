"""Real Godot + PostgreSQL Workshop lifecycle on a fresh isolated QA database."""
import argparse
import http.client
import json
import time
from unittest.mock import MagicMock
from wsgiref.simple_server import make_server, WSGIRequestHandler

import jwt
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric import ec
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import threading
import uuid

import psycopg
from authority_worker import PostgresStore
from map_admission import NativeMapValidator, canonical_map
from test_map_admission import sample, raw
from workshop_service import WorkshopService, WorkshopStore
from workshop_http import WorkshopHTTP
from http_adapter import MatchWSGI
from match_service import MatchService
from token_verifier import TokenVerifier

RULESET = "godot-4.3-workshop-qa-v1"


def connection(role):
    # Both roles are provisioned only in the isolated QA workflow.
    conn = psycopg.connect()
    try:
        if role == "service":
            conn.execute("SET ROLE service_role")
        elif role == "reviewer":
            conn.execute("SET ROLE tarvoka_workshop_reviewer")
        else:
            raise ValueError("QA role")
        return conn
    except Exception:
        conn.close()
        raise


def run(binary, root):
    validator = NativeMapValidator([str(binary), "--headless", "--path", str(root),
                                    "--script", "res://scripts/online/TrustedMapAdmissionV1.gd", "--"])
    store = WorkshopStore(PostgresStore(lambda: connection("service"))._call)
    reviewer = PostgresStore(lambda: connection("reviewer"))
    service = WorkshopService(store, validator, RULESET)

    def review(entry, action):
        return reviewer._call("SELECT tarvoka_online.review_workshop_map(%s::uuid,%s)", (entry, action))

    def new_id():
        return str(uuid.uuid4())

    author, stranger, entry = new_id(), new_id(), new_id()
    document = canonical_map(raw(sample()))[0]
    receipt = service.submit(author, entry, document)
    assert receipt.get("ok") is True and receipt["status"] == "pending", receipt
    assert service.submit(author, new_id(), document) == receipt
    assert service.status(stranger, entry) == {"ok": False, "code": "unavailable"}
    assert service.catalogue() == {"ok": True, "items": [], "next": None}
    assert service.download(entry)["ok"] is False
    assert reviewer._call("SELECT tarvoka_online.inspect_workshop_map(%s::uuid)", (entry,))["document"] == document.decode()
    assert review(entry, "approve")["status"] == "approved"
    assert service.status(author, entry)["status"] == "approved"
    assert service.download(entry) == {"ok": True, "id": entry, "map_id": receipt["map_id"], "document": document.decode()}
    assert WorkshopService(store, validator, "different-v1").download(entry)["ok"] is False
    assert service.catalogue()["items"][0]["id"] == entry

    # Reuse the exact already-validated content to exercise database pagination
    # without running 16 redundant engine processes. Different creators are
    # distinct submissions; catalogue metadata omits all creator identities.
    entries = [entry]
    for _ in range(16):
        other, ident = new_id(), new_id()
        assert store.submit(ident, other, RULESET, receipt["map_id"], document.decode())["status"] == "pending"
        assert review(ident, "approve")["status"] == "approved"
        entries.append(ident)
    first = service.catalogue()
    assert first["ok"] and len(first["items"]) == 16 and first["next"] == sorted(entries)[15], first
    second = service.catalogue(first["next"])
    assert second["ok"] and len(second["items"]) == 1 and second["next"] is None
    assert [item["id"] for item in first["items"]+second["items"]] == sorted(entries)
    assert review(entry, "revoke")["status"] == "revoked"
    assert service.download(entry)["ok"] is False

    # Concurrent reviewer approval and owner withdrawal: withdrawal is allowed
    # before or after approval, but cannot leave a downloadable withdrawn map.
    racing = new_id()
    assert store.submit(racing, author, RULESET, receipt["map_id"],
                        document.decode())["id"] == entry  # revoked content cannot be resurrected
    changed = sample()
    changed["title"] = "Mapa concurrente"
    assert service.submit(author, racing, raw(changed))["status"] == "pending"
    barrier = threading.Barrier(2)

    def approve():
        barrier.wait(timeout=5)
        return review(racing, "approve")

    def withdraw():
        barrier.wait(timeout=5)
        return service.withdraw(author, racing)

    with ThreadPoolExecutor(max_workers=2) as pool:
        a, b = pool.submit(approve), pool.submit(withdraw)
        approval, withdrawal = a.result(timeout=20), b.result(timeout=20)
    assert approval.get("status") == "approved" or approval == {"ok": False, "code": "unavailable"}
    assert withdrawal["status"] == "withdrawn"
    assert service.status(author, racing)["status"] == "withdrawn"
    assert service.download(racing)["ok"] is False
    assert review(racing, "approve")["ok"] is False
    assert_signed_http(store, validator, reviewer)
    print("PASS Workshop joint: real Godot admission, PostgreSQL moderation, pagination and concurrent withdrawal")
    print("PASS Workshop signed HTTP: large upload, private owner list, approval, download and withdrawal")


class QuietHandler(WSGIRequestHandler):
    def log_message(self, *args):
        pass


def assert_signed_http(store, validator, reviewer):
    ruleset = RULESET + "-http"
    private = ec.generate_private_key(ec.SECP256R1())
    public = private.public_key().public_bytes(serialization.Encoding.PEM, serialization.PublicFormat.SubjectPublicKeyInfo)
    issuer = "https://auth.example.invalid/auth/v1"
    verifier = TokenVerifier(issuer=issuer, audience="authenticated", public_keys={"qa":("ES256",public)})
    owner, stranger, ident = [str(uuid.uuid4()) for _ in range(3)]
    service = WorkshopService(store, validator, ruleset)
    app = MatchWSGI(MatchService(MagicMock(),MagicMock(),verifier,ruleset), WorkshopHTTP(service,verifier))
    doc = canonical_map(raw(sample(40,30)))[0]
    assert len(doc)>4096
    sub = "/v1/workshop/submissions/"+ident
    catalogue = "/v1/workshop/maps"
    own = "/v1/workshop/submissions"

    def credential(actor):
        now = int(time.time())
        return jwt.encode({"iss":issuer,"aud":"authenticated","sub":actor,"role":"authenticated","iat":now-1,"exp":now+120},
                          private,algorithm="ES256",headers={"kid":"qa"})

    with make_server("127.0.0.1",0,app,handler_class=QuietHandler) as server:
        worker=threading.Thread(target=server.serve_forever,daemon=True)
        worker.start()
        def request(method,path,actor,body=b""):
            client=http.client.HTTPConnection("127.0.0.1",server.server_port,timeout=25)
            try:
                client.request(method,path,body,{"Authorization":"Bearer "+credential(actor),"Content-Type":"application/json"})
                response=client.getresponse()
                assert response.getheader("Cache-Control")=="no-store"
                return response.status,json.loads(response.read())
            finally:
                client.close()
        try:
            status, receipt = request("POST",sub,owner,doc)
            assert status==200 and receipt["status"]=="pending", (status,receipt)
            assert request("GET",sub,stranger)[0]==404
            assert request("GET",own,stranger)==(200,{"ok":True,"items":[],"next":None})
            status,page=request("GET",own,owner)
            assert status==200 and page["items"][0]["status"]=="pending" and page["items"][0]["id"]==ident
            assert request("GET",catalogue,stranger)==(200,{"ok":True,"items":[],"next":None})
            assert request("GET",catalogue+"/"+ident,stranger)[0]==404
            assert reviewer._call("SELECT tarvoka_online.review_workshop_map(%s::uuid,%s)",(ident,"approve"))["status"]=="approved"
            status, page=request("GET",catalogue,stranger)
            assert status==200 and page["items"][0]["id"]==ident
            assert request("GET",catalogue+"/"+ident,stranger)==(200,{"ok":True,"id":ident,"map_id":receipt["map_id"],"document":doc.decode()})
            assert request("POST",sub+"/withdraw",stranger,b"{}")[0]==404
            assert request("POST",sub+"/withdraw",owner,b"{}")[1]["status"]=="withdrawn"
            assert request("GET",own,owner)[1]["items"][0]["status"]=="withdrawn"
            assert request("GET",catalogue+"/"+ident,stranger)[0]==404
        finally:
            server.shutdown()
            worker.join(5)
        assert not worker.is_alive()



if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--godot", type=Path, required=True)
    parser.add_argument("--root", type=Path, default=Path.cwd())
    args = parser.parse_args()
    run(args.godot.resolve(), args.root.resolve())
