import unittest
from diagnose_m03_service_contact import verify_simple, point_clearance, polygon_clearance, segment_clearance
L=[(0,0),(3,0),(3,1),(1,1),(1,3),(0,3)]
class ContactTests(unittest.TestCase):
    def test_concave_loop(self): verify_simple(L)
    def test_inside(self): self.assertGreater(point_clearance(L,(.5,2)),0)
    def test_notch_outside(self): self.assertLess(point_clearance(L,(2,2)),0)
    def test_on_edge(self): self.assertEqual(point_clearance(L,(1,2)),0)
    def test_inside_triangle(self): self.assertGreater(polygon_clearance(L,[(.1,.1),(.8,.1),(.1,2)]),0)
    def test_vertices_inside_but_edge_exits(self): self.assertEqual(polygon_clearance(L,[(.5,.5),(2.5,.5),(.5,2.5)]),0)
    def test_outside_vertex(self): self.assertLess(polygon_clearance(L,[(.5,.5),(2.5,.5),(2,2)]),0)
    def test_self_cross(self):
        with self.assertRaises(ValueError):verify_simple([(0,0),(2,2),(0,2),(2,0)])
    def test_parallel(self): self.assertEqual(segment_clearance((0,0),(2,0),(1,1),(3,1)),1)
    def test_touch(self): self.assertEqual(segment_clearance((0,0),(2,0),(1,0),(1,1)),0)
if __name__=="__main__":unittest.main()
