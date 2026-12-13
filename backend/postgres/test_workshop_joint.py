"""Real Godot + PostgreSQL Workshop lifecycle on a fresh isolated QA database."""
import argparse
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import threading
import uuid

import psycopg
from authority_worker import PostgresStore
from map_admission import NativeMapValidator, canonical_map
from test_map_admission import sample, raw
from workshop_service import WorkshopService, WorkshopStore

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
    print("PASS Workshop joint: real Godot admission, PostgreSQL moderation, pagination and concurrent withdrawal")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--godot", type=Path, required=True)
    parser.add_argument("--root", type=Path, default=Path.cwd())
    args = parser.parse_args()
    run(args.godot.resolve(), args.root.resolve())
