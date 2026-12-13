import unittest
import hashlib,json,tempfile
from pathlib import Path
from diagnose_m03_physical_lod_matrix import authored_revision,validate_candidates,validate_topology,allowed_pairs,METRICS,audit,guard,LABELS,MODES,SCOPE

def candidate(compact=False):
    left,right=sorted(allowed_pairs(compact))[0]
    return dict(left=left,right=right,intersection_area_sum=.002676,max_triangle_area=.001753,triangle_pairs=8)
class PhysicalGuardContract(unittest.TestCase):
    def test_revision(self):
        self.assertEqual(authored_revision('root.set_meta("m03_art_revision","1.40")'),"1.40")
    def test_revision_ambiguous(self):
        with self.assertRaises(ValueError):authored_revision('root.set_meta("m03_art_revision","1.39")\nroot.set_meta("m03_art_revision","1.40")')
    def test_tactical_no_contacts(self):validate_candidates((6,False),[])
    def test_tactical_contact_rejected(self):
        with self.assertRaisesRegex(ValueError,"tactical LOD"):validate_candidates((8,False),[candidate()])
    def test_known_ordinary(self):validate_candidates((13,False),[candidate()])
    def test_known_compact(self):validate_candidates((13,True),[candidate(True)])
    def test_no_contact_allowed(self):validate_candidates((13,False),[])
    def test_wrong_side_or_new_pair(self):
        c=candidate();c["right"]="new"
        with self.assertRaisesRegex(ValueError,"new physical"):validate_candidates((13,False),[c])
    def test_wrong_mode(self):
        with self.assertRaises(ValueError):validate_candidates((13,False),[candidate(True)])
    def test_duplicate_pair(self):
        with self.assertRaises(ValueError):validate_candidates((13,False),[candidate(),candidate()])
    def test_growing_contact(self):
        for k,v in [("intersection_area_sum",.003),("max_triangle_area",.002),("triangle_pairs",9)]:
            c=candidate();c[k]=v
            with self.assertRaisesRegex(ValueError,"grew"):validate_candidates((13,False),[c])
    def test_zero_topology(self):validate_topology(dict.fromkeys(METRICS,0))
    def test_any_bad_topology(self):
        for metric in METRICS[2:]:
            v=dict.fromkeys(METRICS,0);v[metric]=1
            with self.assertRaisesRegex(ValueError,"topology defect"):validate_topology(v)
# Whole-inventory fixtures. These are synthetic closed tetrahedra,
# never presented as actual Godot geometry or rendering evidence.
class FullMatrixContract(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.path=Path(self.temp.name)/"matrix.json"
        self.doc={"schema":1,"scope":SCOPE.format("1.39"),"rows":[],"groups":{}}
        tetra=[(0,0,0),(0,1,0),(1,0,0),(0,0,0),(1,0,0),(0,0,1),(0,0,0),(0,0,1),(0,1,0),(1,0,0),(0,1,0),(0,0,1)]
        for l,c in sorted(MODES):
            for label,(stage,phase) in LABELS.items():
                parts=[] if label=="D4-end" else [
                    dict(path="Casco",box=False,type="ArrayMesh",vertices=tetra),
                    dict(path="Superestructura",box=False,type="ArrayMesh",vertices=[(x+4,y,z) for x,y,z in tetra])]
                excluded=[dict(path="Dano/Fuego/Llama",reason="animated effect"),dict(path="Dano/Humo/Pluma",reason="animated effect")] if stage in (2,3) else []
                data=dict(parts=parts,excluded=excluded,included=len(parts),visible=len(parts)+len(excluded),triangles=4*len(parts))
                key=self.store(data)
                for faction in range(-1,8):
                    self.doc["rows"].append(dict(faction=faction,lod=l,compact=c,label=label,stage=stage,phase=phase,revision="1.39",geometry_sha256=key,triangles=data["triangles"],physical_meshes=data["included"],visible=data["visible"]))
    def store(self,data):
        payload=json.dumps(data,sort_keys=True)
        key=hashlib.sha256(payload.encode()).hexdigest()
        self.doc["groups"][key]=payload
        return key
    def run_audit(self,strict=False):
        self.path.write_text(json.dumps(self.doc))
        result=audit(self.path)
        return guard(self.path,result,"1.39") if strict else result
    def reject(self,why,strict=False):
        with self.assertRaisesRegex(ValueError,why):self.run_audit(strict)
    def mutate_group(self,label,change):
        key=next(r["geometry_sha256"] for r in self.doc["rows"] if r["label"]==label)
        data=json.loads(self.doc["groups"].pop(key))
        change(data)
        new=self.store(data)
        for row in self.doc["rows"]:
            if row["geometry_sha256"]==key:
                row.update(geometry_sha256=new,triangles=data["triangles"],physical_meshes=data["included"],visible=data["visible"])
    def test_complete_matrix(self):
        self.assertEqual(self.run_audit(True)["states"],288)
    def test_missing_state(self):
        self.doc["rows"].pop()
        self.reject("exact 288")
    def test_duplicate_state(self):
        self.doc["rows"].append(dict(self.doc["rows"][0]))
        self.reject("duplicate state")
    def test_float_lod(self):
        self.doc["rows"][0]["lod"]=6.0
        self.reject("model identity")
    def test_boolean_stage(self):
        self.doc["rows"][0]["stage"]=False
        self.reject("damage stage")
    def test_boolean_phase(self):
        self.doc["rows"][0]["phase"]=False
        self.reject("damage stage")
    def test_fractional_receipt(self):
        self.doc["rows"][0]["triangles"]=8.0
        self.reject("invalid state receipt")
    def test_forged_group_hash(self):
        key=next(iter(self.doc["groups"]))
        self.doc["groups"][key]+=" "
        self.reject("geometry SHA")
    def test_disguised_physical_exclusion(self):
        self.mutate_group("D2",lambda d:d["excluded"][0].update(path="PanelCasco"))
        self.reject("physical exclusion")
    def test_effect_in_physical_inventory(self):
        self.mutate_group("D0",lambda d:d["parts"][0].update(path="Dano/Fuego/Llama"))
        self.reject("physical mesh identity")
    def test_path_traversal(self):
        self.mutate_group("D0",lambda d:d["parts"][0].update(path="X/../Casco"))
        self.reject("mesh paths")
    def test_missing_core_hull(self):
        self.mutate_group("D0",lambda d:d["parts"][0].update(path="Otra"))
        self.reject("missing core")
    def test_missing_smoke(self):
        def change(d):
            d["excluded"].pop()
            d["visible"]-=1
        self.mutate_group("D2",change)
        self.reject("stage effect coverage")
    def test_unexpected_idle_effect(self):
        def change(d):
            d["excluded"].append(dict(path="Impacto/Destello",reason="animated effect"))
            d["visible"]+=1
        self.mutate_group("D0",change)
        self.reject("stage effect coverage")
    def test_forged_zero_state_receipt(self):
        self.doc["rows"][0]["triangles"]=0
        self.reject("state receipt counts")
    def test_faction_geometry_divergence(self):
        row=self.doc["rows"][0]
        data=json.loads(self.doc["groups"][row["geometry_sha256"]])
        data["parts"][1]["vertices"]=[(x+2,y,z) for x,y,z in data["parts"][1]["vertices"]]
        key=self.store(data)
        for r in self.doc["rows"]:
            if (r["faction"],r["lod"],r["compact"],r["label"]) in [(row["faction"],row["lod"],row["compact"],"D0"),(row["faction"],row["lod"],row["compact"],"D0-restored")]:
                r["geometry_sha256"]=key
        self.reject("faction geometry diverged",True)
if __name__=="__main__":unittest.main()
