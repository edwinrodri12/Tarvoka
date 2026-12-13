"""Offline boundary fixtures; no physical or emulated Android."""
import hashlib
import json
import tempfile
import unittest
from pathlib import Path

from android_battle_network import NetworkProof, STAGES, audit_network, validate
from android_qa_startup import settle_install
from test_android_qa_startup import Device


def sample():
    return {"airplane": "enabled", "wifi": "0",
            "connectivity": "Network diagnostics\n  Active default network: none\n"}


class OfflineEvidenceTests(unittest.TestCase):
    def test_strict_positive_proof(self):
        validate(sample())
        for field, value in (("airplane","disabled"),("wifi","1"),
                             ("connectivity","network unavailable"),
                             ("connectivity","Active default network: none\nActive default network: 123"),
                             ("connectivity","Active default network: 123"),
                             ("connectivity","Active default network: none\nActive default network: none")):
            with self.subTest(field=field,value=value), self.assertRaises(ValueError):
                validate(dict(sample(),**{field:value}))

    def test_all_boundaries_and_archive_replay(self):
        with tempfile.TemporaryDirectory() as temp:
            root=Path(temp); commands=[]
            def read(*args):
                return {("shell","cmd","connectivity","airplane-mode"):"enabled",
                        ("shell","settings","get","global","wifi_on"):"0",
                        ("shell","dumpsys","connectivity"):sample()["connectivity"]}[args]
            n=NetworkProof(root,"offline",read,lambda *a:commands.append(a),lambda _:None)
            n.start()
            for stage in STAGES[1:-1]:
                n.check(stage)
            proof=n.finish()
            self.assertEqual(len(proof["snapshots"]),48)
            self.assertEqual(len(commands),3)
            self.assertEqual(audit_network(root,proof,"offline")["offline_snapshots"],48)
            # Consistent tampered hash cannot establish network absence.
            stage="frame-battle-resumed"
            path=root/("network-"+stage+".json")
            raw=json.dumps(dict(sample(),wifi="1")).encode()
            path.write_bytes(raw)
            with self.assertRaisesRegex(ValueError,"digest mismatch"):
                audit_network(root,proof,"offline")
            proof["snapshots"][stage]=hashlib.sha256(raw).hexdigest()
            with self.assertRaisesRegex(ValueError,"Archived offline proof failed"):
                audit_network(root,proof,"offline")

    def test_missing_or_extra_boundary(self):
        with tempfile.TemporaryDirectory() as temp:
            root=Path(temp)
            n=NetworkProof(root,"offline",lambda *_:None,lambda *_:None,lambda _:None)
            n.check(STAGES[0],sample())
            with self.assertRaisesRegex(ValueError,"Unexpected offline battle boundary"):
                n.check(STAGES[2],sample())
            with self.assertRaisesRegex(ValueError,"Network receipt inventory"):
                audit_network(root,{"mode":"offline","snapshots":n.records},"offline")
            with self.assertRaisesRegex(ValueError,"Network mode mismatch"):
                audit_network(root,{"mode":"normal","snapshots":{}},"normal")

    def test_normal_never_changes_or_reads_network(self):
        with tempfile.TemporaryDirectory() as temp:
            root=Path(temp)
            def forbidden(*args): raise AssertionError(args)
            n=NetworkProof(root,"normal",forbidden,forbidden,forbidden)
            n.start()
            for stage in STAGES[:-1]:
                n.check(stage)
            proof=n.finish()
            self.assertEqual(audit_network(root,proof,"normal")["offline_snapshots"],0)
            (root/"network-fake.json").write_text("{}")
            with self.assertRaisesRegex(ValueError,"Network file inventory"):
                audit_network(root,proof,"normal")

    def test_rejected_preflight_is_not_counted(self):
        with tempfile.TemporaryDirectory() as temp:
            root=Path(temp); count=0
            def read(*args):
                nonlocal count
                if args[-1]=="airplane-mode": return "enabled"
                if args[-1]=="wifi_on": return "0"
                count+=1
                return "Active default network: 123" if count==1 else "Active default network: none"
            n=NetworkProof(root,"offline",read,lambda *_:None,lambda _:None)
            n.start()
            self.assertEqual(tuple(n.records),("before-launch",))
            self.assertTrue((root/"network-preflight-reject-01.json").exists())

    def test_reconnection_during_startup_barrier_is_rejected(self):
        with tempfile.TemporaryDirectory() as temp:
            root=Path(temp)
            device=Device()
            def read(*args):
                if args[-1]=="airplane-mode": return "enabled"
                if args[-1]=="wifi_on": return "0"
                return "Active default network: 123" if device.samples>=3 else "Active default network: none"
            n=NetworkProof(root,"offline",read,lambda *_:None,lambda _:None)
            n.start()
            settle_install(root,device,lambda _:None)
            with self.assertRaisesRegex(ValueError,"Offline proof failed at before-launch-initial"):
                n.check("before-launch-initial")
            self.assertEqual(tuple(n.records),("before-launch",))
            self.assertTrue((root/"network-before-launch-initial.json").is_file())
            self.assertFalse(any(c[0][:3]==("shell","am","start") for c in device.calls))


if __name__ == "__main__":
    unittest.main()
