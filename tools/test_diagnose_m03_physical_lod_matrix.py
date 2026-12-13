import unittest
from diagnose_m03_physical_lod_matrix import authored_revision,validate_candidates,validate_topology,allowed_pairs,METRICS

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
if __name__=="__main__":unittest.main()
