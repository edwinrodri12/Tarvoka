"""Synthetic positive and rejection controls; not Android execution evidence."""
import copy
import hashlib
import json
from pathlib import Path
import struct
import tempfile
import unittest
import zlib
from verify_m03_android_live_board import audit, LABELS, CELLS, FRAMES, SCOPE

def png(w,h,seed):
    def chunk(name,data):
        return struct.pack(">I",len(data))+name+data+struct.pack(">I",zlib.crc32(name+data)&0xffffffff)
    raw=b"".join(b"\0"+b"".join(bytes(((x+seed*17)%256,(y+seed*11)%256,(x+y+seed*9)%256)) for x in range(w)) for y in range(h))
    return b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",struct.pack(">IIBBBBB",w,h,8,2,0,0,0))+chunk(b"IDAT",zlib.compress(raw))+chunk(b"IEND",b"")

class LiveBoardContract(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root=Path(self.temp.name)
        (self.root/"runtime").mkdir()
        (self.root/"requests").mkdir()
        self.r=dict(schema=1,revision="1.39",runtime_os="Android",android_feature=True,physical_phone=False,failures=[],scope=SCOPE,touches=[],frames={})
        for i,label in enumerate(LABELS):
            state=dict(selected="a",pending="",pending_cell=[-1,-1],pending_target="",baseline=i<4,moved=4<=i<=5,combat=i==6,moves=0,attacks=0,wrecks=0,target_visible=i!=6,hidden_omitted=True,revision="1.39",wreck_node=False)
            if i in (1,3):
                state.update(pending="move",pending_cell=[3,2])
            elif i==4:
                state.update(moves=1)
            elif i==5:
                state.update(pending="attack",pending_cell=[4,2],pending_target="b")
            elif i==6:
                state.update(attacks=1,wrecks=1,wreck_node=True)
            req=dict(index=i,label=label,cell=CELLS[i],x=16,y=8,screen=[32,16],viewport=[0,0,16,8],scale=[2,2],logical=[8,4],bounds=[0,0,16,8])
            events=[dict(pressed=p,index=0,canceled=False,x=8,y=4) for p in (True,False)]
            gui=[] if i==2 else [dict(e,cell=CELLS[i],snapshot=copy.deepcopy(state)) for e in events]
            row=dict(req,events=events,gui=gui,cancel_signals=int(i==2),after=copy.deepcopy(state))
            self.r["touches"].append(row)
            self.write(f"requests/step_{i:02d}.json",req)
            (self.root/f"requests/step-{i}-screen.png").write_bytes(png(32,16,i))
        (self.root/"adb-taps.txt").write_text("".join(f"{i} 16 8\n" for i in range(7)))
        self.r["observations"]=dict(move_completed=True,combat_completed=True,disconnected=True,final=dict(self.r["touches"][-1]["after"],attacks=0,wrecks=0,wreck_node=False))
        for i,name in enumerate(sorted(FRAMES)):
            self.set_frame(name,png(8,4,i))
    def write(self,path,value):
        (self.root/path).write_text(json.dumps(value))
    def set_frame(self,name,data):
        file=name+".png"
        (self.root/"runtime"/file).write_bytes(data)
        self.r["frames"][file]=dict(sha256=hashlib.sha256(data).hexdigest(),size=[8,4])
    def run_audit(self):
        self.write("runtime/receipt.json",self.r)
        return audit(self.root)
    def reject(self,why):
        with self.assertRaisesRegex(ValueError,why):
            self.run_audit()
    def state(self,i,**values):
        row=self.r["touches"][i]
        row["after"].update(values)
        if row["gui"]:
            row["gui"][-1]["snapshot"].update(values)
    def test_valid(self):
        result=self.run_audit()
        self.assertEqual((result["taps"],result["native_events"],result["frames"]),(7,14,5))
    def test_revision_override_and_historical_default(self):
        self.r["revision"]="1.40"
        for row in self.r["touches"]:
            row["after"]["revision"]="1.40"
            for event in row["gui"]:
                event["snapshot"]["revision"]="1.40"
        self.r["observations"]["final"]["revision"]="1.40"
        self.write("runtime/receipt.json",self.r)
        self.assertEqual(audit(self.root,"1.40")["revision"],"1.40")
        with self.assertRaisesRegex(ValueError,"input scope"):audit(self.root)
    def test_reject_forged_revision(self):
        self.state(4,revision="1.40")
        self.reject("public M03 identity")
    def test_reject_wrong_final_revision(self):
        self.r["observations"]["final"]["revision"]="1.40"
        self.reject("natural completion")
    def test_reject_active_final_attack(self):
        self.r["observations"]["final"]["attacks"]=1
        self.reject("natural completion")
    def test_reject_final_pending(self):
        self.r["observations"]["final"]["pending"]="move"
        self.reject("natural completion")
    def test_reject_invalid_revision_argument(self):
        self.write("runtime/receipt.json",self.r)
        with self.assertRaisesRegex(ValueError,"expected authored revision"):audit(self.root,"anything")
    def test_reject_desktop(self):
        self.r["runtime_os"]="Linux"
        self.reject("input scope")
    def test_reject_fake_physical(self):
        self.r["physical_phone"]=True
        self.reject("input scope")
    def test_reject_missing_tap(self):
        self.r["touches"].pop()
        self.reject("seven actual taps")
    def test_reject_request_substitution(self):
        self.r["touches"][0]["x"]=17
        self.reject("request identity")
    def test_reject_native_cancel(self):
        self.r["touches"][0]["events"][1]["canceled"]=True
        self.reject("native event physical mapping")
    def test_reject_native_coordinate(self):
        self.r["touches"][0]["events"][1]["x"]=11
        self.reject("native event physical mapping")
    def test_reject_gui_wrong_cell(self):
        self.r["touches"][0]["gui"][1]["cell"]=[2,3]
        self.reject("expected cell")
    def test_reject_gui_missing(self):
        self.r["touches"][0]["gui"].pop()
        self.reject("actual map GUI")
    def test_reject_extra_cancel(self):
        self.r["touches"][2]["cancel_signals"]=2
        self.reject("actual HUD cancellation")
    def test_reject_preview_mutation(self):
        self.state(1,baseline=False)
        self.reject("read-only move preview")
    def test_reject_wrong_move(self):
        self.state(4,moved=False)
        self.reject("movement commit")
    def test_reject_wrong_attack_target(self):
        self.state(5,pending_target="remote")
        self.reject("read-only attack preview")
    def test_reject_hidden(self):
        self.state(4,hidden_omitted=False)
        self.reject("public M03 identity")
    def test_reject_wreck_missing(self):
        self.state(6,wreck_node=False)
        self.reject("separate wreck")
    def test_reject_unfinished_wreck(self):
        self.r["observations"]["final"]["wrecks"]=1
        self.reject("natural completion")
    def test_reject_unbound_final_state(self):
        self.r["observations"]["final"]["combat"]=False
        self.reject("natural completion")
    def test_reject_missing_frame(self):
        (self.root/"runtime/initial.png").unlink()
        self.reject("raster inventory")
    def test_reject_crc_even_with_updated_sha(self):
        data=bytearray((self.root/"runtime/initial.png").read_bytes())
        data[-1]^=1
        self.set_frame("initial",bytes(data))
        self.reject("PNG CRC")
    def test_reject_identical_movement(self):
        self.set_frame("moved",(self.root/"runtime/canceled.png").read_bytes())
        self.reject("distinct actual map rasters")

if __name__=="__main__":
    unittest.main()
