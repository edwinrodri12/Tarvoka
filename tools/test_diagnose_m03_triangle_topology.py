import unittest
from diagnose_m03_triangle_topology import topology

A=(0,0,0)
B=(1,0,0)
C=(0,1,0)
D=(0,0,1)
TETRA=[A,C,B,A,B,D,A,D,C,B,C,D]

class TopologyContract(unittest.TestCase):
    def test_closed_tetra(self):
        r=topology(TETRA)
        self.assertEqual((r["boundary_edges"],r["nonmanifold_edges"],r["inconsistent_winding_edges"]),(0,0,0))
        self.assertEqual(r["face_components"],[4])
    def test_open_triangle(self):
        r=topology([A,B,C])
        self.assertEqual(r["boundary_edges"],3)
        self.assertEqual(r["face_components"],[1])
    def test_flipped_face(self):
        r=topology([A,B,C]+TETRA[3:])
        self.assertEqual(r["inconsistent_winding_edges"],3)
        self.assertEqual(r["boundary_edges"],0)
    def test_duplicate_same(self):
        r=topology([A,B,C,B,C,A])
        self.assertEqual(r["duplicate_same_facing_pairs"],1)
        self.assertEqual(r["inconsistent_winding_edges"],3)
    def test_duplicate_opposite(self):
        r=topology([A,B,C,A,C,B])
        self.assertEqual(r["duplicate_opposite_facing_pairs"],1)
        self.assertEqual(r["inconsistent_winding_edges"],0)
    def test_nonmanifold(self):
        r=topology([A,B,C,B,A,D,A,B,(0,-1,0)])
        self.assertEqual(r["nonmanifold_edges"],1)
    def test_disconnected(self):
        r=topology([A,B,C,(5,0,0),(6,0,0),(5,1,0)])
        self.assertEqual(r["face_components"],[1,1])
    def test_degenerate(self):
        r=topology([A,B,B,A,B,C])
        self.assertEqual(r["degenerate"],1)
        self.assertEqual(r["valid_faces"],1)
    def test_quantized_weld(self):
        r=topology([A,B,C,(0,0,.0000001),(0,1,.0000001),D])
        self.assertEqual(r["welded_vertices"],4)
        self.assertEqual(r["boundary_edges"],4)
    def test_reject_malformed(self):
        with self.assertRaises(ValueError): topology([A,B])

if __name__=="__main__": unittest.main()
