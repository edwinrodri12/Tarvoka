#!/usr/bin/env python3
"""Positive offline proof for the exact pending-order API36 edge test.

Only the explicitly isolated disposable emulator may be changed. Normal runs
never instantiate this recorder. Sampled checks are not continuous attestation.
"""
import argparse
import hashlib
import json
from pathlib import Path
from android_battle_network import validate

STAGES = (
    "before-install","after-install-startup",
    "before-launch-initial","after-launch-initial","frame-launch",
    "before-tap-home","after-tap-home","frame-battle-initial",
    "before-tap-end_initial","after-tap-end_initial","frame-battle-baseline","checkpoint-baseline-stable",
    "before-tap-select_a","after-tap-select_a","checkpoint-selected-a",
    "before-tap-preview_a","after-tap-preview_a","frame-battle-preview-a","checkpoint-preview-a",
    "before-tap-cancel_a","after-tap-cancel_a","checkpoint-cancel-a",
    "before-tap-restage_a","after-tap-restage_a","frame-battle-restaged-a","checkpoint-restaged-a",
    "before-background","after-background","before-launch-resume","after-launch-resume",
    "frame-battle-resumed-pending","checkpoint-resumed-a",
    "before-tap-confirm_a","after-tap-confirm_a","frame-battle-committed-a","checkpoint-committed-a",
    "before-tap-select_b","after-tap-select_b","checkpoint-selected-b",
    "before-tap-preview_b","after-tap-preview_b","frame-battle-preview-b","checkpoint-preview-b",
    "before-force-stop","after-force-stop","checkpoint-stopped-pending-b",
    "before-launch-cold","after-launch-cold","frame-cold-home","checkpoint-cold-home-stable",
    "before-tap-home_cold","after-tap-home_cold","frame-battle-cold",
    "before-tap-unselected_b_dest","after-tap-unselected_b_dest","checkpoint-cold-unselected-destination",
    "before-tap-select_b_cold","after-tap-select_b_cold","checkpoint-cold-selected-b",
    "before-tap-restage_b","after-tap-restage_b","frame-battle-restaged-b","checkpoint-cold-restaged-b",
    "before-tap-confirm_b","after-tap-confirm_b","frame-battle-committed-b","checkpoint-committed-b",
    "final",
)


def require(ok,message):
    if not ok: raise ValueError(message)


def sha(data): return hashlib.sha256(data).hexdigest()


class PendingOffline:
    def __init__(self,root,read,command,sleep):
        self.root=Path(root)/"offline-network"
        self.root.mkdir(exist_ok=False)
        self.read,self.command,self.sleep=read,command,sleep
        self.records={}

    def capture(self):
        return {
            "airplane":self.read("shell","cmd","connectivity","airplane-mode"),
            "wifi":self.read("shell","settings","get","global","wifi_on"),
            "connectivity":self.read("shell","dumpsys","connectivity"),
        }

    def start(self):
        self.command("shell","cmd","connectivity","airplane-mode","enable")
        self.command("shell","svc","wifi","disable")
        self.command("shell","svc","data","disable")
        for attempt in range(1,31):
            sample=self.capture()
            try:
                validate(sample)
            except ValueError:
                (self.root/f"preflight-reject-{attempt:02d}.json").write_text(json.dumps(sample,indent=2))
                self.sleep(2)
            else:
                self.check("before-install",sample)
                return
        raise ValueError("Offline pending emulator did not settle")

    def check(self,stage,sample=None):
        require(len(self.records)<len(STAGES) and stage==STAGES[len(self.records)],
                "Unexpected offline pending boundary: "+stage)
        data=self.capture() if sample is None else sample
        raw=json.dumps(data,indent=2).encode()
        path=self.root/(stage+".json")
        path.write_bytes(raw)
        validate(data)
        self.records[stage]=sha(raw)

    def finish(self):
        self.check("final")
        require(tuple(self.records)==STAGES,"Incomplete offline pending proof")
        return {"mode":"offline","snapshots":self.records}


def audit(root,receipt):
    root=Path(root)/"offline-network"
    require(isinstance(receipt,dict) and set(receipt)=={"mode","snapshots"} and
            receipt["mode"]=="offline" and isinstance(receipt["snapshots"],dict) and
            tuple(receipt["snapshots"])==STAGES,"Wrong offline pending receipt order/inventory")
    actual={p.name for p in root.iterdir() if not __import__("re").fullmatch(r"preflight-reject-\d{2}\.json",p.name)}
    require(actual=={s+".json" for s in STAGES},"Unexpected offline pending files")
    for stage in STAGES:
        raw=(root/(stage+".json")).read_bytes()
        require(sha(raw)==receipt["snapshots"][stage],"Offline snapshot digest mismatch: "+stage)
        validate(json.loads(raw))
    return {"mode":"offline","snapshots":len(STAGES),"continuous_network_attestation":False}


def self_test():
    import tempfile
    import unittest
    from copy import deepcopy
    class Tests(unittest.TestCase):
        def test_full_and_mutations(self):
            with tempfile.TemporaryDirectory() as directory:
                commands=[]
                sample={"airplane":"enabled","wifi":"0","connectivity":"Active default network: none"}
                def read(*args):
                    return sample["airplane"] if args[-1]=="airplane-mode" else sample["wifi"] if args[-1]=="wifi_on" else sample["connectivity"]
                record=PendingOffline(directory,read,lambda *args:commands.append(args),lambda _:None)
                record.start()
                self.assertEqual(len(commands),3)
                with self.assertRaises(ValueError):record.check("final")
                for stage in STAGES[1:-1]:record.check(stage)
                receipt=record.finish()
                self.assertEqual(audit(directory,receipt)["snapshots"],len(STAGES))
                bad=deepcopy(receipt)
                del bad["snapshots"][STAGES[3]]
                with self.assertRaises(ValueError):audit(directory,bad)
                path=record.root/(STAGES[3]+".json")
                original=path.read_bytes()
                altered=dict(sample,wifi="1")
                path.write_text(json.dumps(altered))
                with self.assertRaises(ValueError):audit(directory,receipt)
                bad=deepcopy(receipt)
                bad["snapshots"][STAGES[3]]=sha(path.read_bytes())
                with self.assertRaises(ValueError):audit(directory,bad)
                path.write_bytes(original)
                (record.root/"extra.json").write_text("{}")
                with self.assertRaises(ValueError):audit(directory,receipt)
        def test_live_network_rejected(self):
            with tempfile.TemporaryDirectory() as directory:
                record=PendingOffline(directory,lambda *args:"",lambda *args:None,lambda _:None)
                with self.assertRaises(ValueError):record.check(STAGES[0],{"airplane":"enabled","wifi":"0","connectivity":"Active default network: 10"})
                self.assertEqual(record.records,{})
    result=unittest.TextTestRunner(verbosity=2).run(unittest.defaultTestLoader.loadTestsFromTestCase(Tests))
    require(result.wasSuccessful(),"Offline pending fixtures failed")


if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--self-test",action="store_true")
    parser.add_argument("--root",type=Path)
    args=parser.parse_args()
    if args.self_test:self_test()
    if args.root:
        receipt=json.loads((args.root/"pending-order-receipt.json").read_text())
        print(json.dumps(audit(args.root,receipt["offline_network"]),indent=2))
    elif not args.self_test:parser.error("root or self-test required")
