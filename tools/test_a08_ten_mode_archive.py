"""Negative receipts for unchanged geometry and bounded texture-only skin."""
import unittest
from copy import deepcopy
from unittest.mock import patch
from review_a08_ten_mode_archive import verify_skin

class TenArchiveTests(unittest.TestCase):
    def setUp(self):
        self.prior=dict(review='aft',review_active=True,role='bomber',revision='1.10.3',
            same_selector=True,lod=13,stage=0,factions=8,damage_states=5,transparent=0,
            actions=[],focus='bottom',visible_meshes=124,triangles=5564,review_extra_triangles=1908,
            wing_fittings={},ventral_fittings={},model_holder=[0,0,.75,1],
            ventral_stack=dict(requested=3,active=3,relief=[],aft=[],holder=[0,0,.75,1]))
        self.info=deepcopy(self.prior)
        self.info['review']='skin'
        self.info['ventral_stack'].update(requested=4,active=4,skin=dict(active=True,
            mesh_delta=0,triangle_delta=0,materials=1,textures=2,size=[256,256],
            path='Airframe/Fuselage',screen_rect=[.2,.2,.5,.8]))

    def verify(self):
        with patch('review_a08_ten_mode_archive.verify_actor') as predecessor:
            verify_skin(self.info,self.prior)
            predecessor.assert_called_once_with(self.prior,'aft')

    def test_valid(self):
        self.verify()

    def test_triangle_regression(self):
        self.info['triangles']+=1
        with self.assertRaisesRegex(ValueError,'triangles'):self.verify()

    def test_extra_atlas(self):
        self.info['ventral_stack']['skin']['textures']=3
        with self.assertRaisesRegex(ValueError,'resources'):self.verify()

    def test_wrong_mesh(self):
        self.info['ventral_stack']['skin']['path']='Airframe/Wing_1'
        with self.assertRaisesRegex(ValueError,'resources'):self.verify()

    def test_suspended_layer(self):
        self.info['ventral_stack']['active']=3
        with self.assertRaisesRegex(ValueError,'layer'):self.verify()

    def test_leaked_skin(self):
        self.prior['ventral_stack']['skin']={}
        with self.assertRaisesRegex(ValueError,'leaked'):self.verify()

if __name__=='__main__':unittest.main()
