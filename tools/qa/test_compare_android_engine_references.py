import copy
import json
import unittest
from decimal import Decimal
import compare_android_engine_references as qa


def fixture(name):
    states, points = qa.SPECS[name]
    return dict(schema=1, canvas=[1520,720], physical=[2280,1080],
                points={p:[0.25,0.5] for p in points}, **{s:dict(turn=i) for i,s in enumerate(states)})


def raw(v):
    return json.dumps(v).encode()


class EngineReferenceTests(unittest.TestCase):
    def test_exact_and_subpixel(self):
        for name in qa.SPECS:
            a=fixture(name); b=copy.deepcopy(a)
            self.assertTrue(qa.compare(name,raw(a),raw(b))['exact_bytes'])
            point=next(iter(b['points'])); b['points'][point][0]+=1e-8
            row=qa.compare(name,raw(a),raw(b))
            self.assertEqual(row['status'],'PASS')
            self.assertEqual(row['normalized_coordinates_differ'],[point])

    def test_changed_state_or_tap_fails(self):
        for name,(states,points) in qa.SPECS.items():
            a=fixture(name); b=copy.deepcopy(a); b[states[0]]['turn']=42; b['points'][points[0]][0]=0.3
            row=qa.compare(name,raw(a),raw(b))
            self.assertEqual(row['status'],'FAIL')
            self.assertEqual(row['state_mismatches'],[states[0]])
            self.assertIn(points[0],row['tap_mismatches'])

    def test_strict_inventory_and_types(self):
        name='battle-reference.json'; a=fixture(name)
        for key,value in [('schema',True),('canvas',[1520.0,720]),('points',{})]:
            b=copy.deepcopy(a); b[key]=value
            with self.assertRaises(ValueError): qa.compare(name,raw(a),raw(b))
        for point in ([True,0.5],[1,0.5],[0.99999999,0.5],[float('nan'),0.5]):
            with self.assertRaises(ValueError): qa.pixels(point)
        with self.assertRaises(ValueError): qa.strict(b'{"schema":1,"schema":2}')
        with self.assertRaises(ValueError): qa.strict(b'{"value":NaN}')

    def test_integral_decimal_representation_only(self):
        for name,(states,_) in qa.SPECS.items():
            a=fixture(name); b=copy.deepcopy(a)
            for state in states:
                a[state]['unit']={'hp':10,'pos':[2,-3],'flag':True,'id':'A'}
                b[state]['unit']={'hp':10.0,'pos':[2.0,-3.0],'flag':True,'id':'A'}
                b[state]['turn']=float(b[state]['turn'])
            row=qa.compare(name,raw(a),raw(b))
            self.assertEqual(row['status'],'PASS')
            self.assertFalse(row['exact_bytes'])
            self.assertEqual(row['integer_to_decimal_fields'],{s:4 for s in states})

    def test_no_coercion_rounding_or_unsafe_integers(self):
        for old,new in [(1,True),(True,Decimal('1.0')),(1,'1'),(1,Decimal('1.00000000000000000001')),
                        (2**53,Decimal(2**53)),(0,Decimal('-0.0')),(Decimal('1.0'),1),
                        (Decimal('0.123456789123456789'),Decimal('0.123456789123456788')),
                        ([1,2],[Decimal('1.0')]),({'a':1},{'b':Decimal('1.0')})]:
            with self.subTest(old=old,new=new): self.assertIsNone(qa.state_conversions(old,new))
        name='battle-reference.json'; a=fixture(name); b=copy.deepcopy(a)
        b['after_first']['turn']=1.0
        altered=raw(b).replace(b'"turn": 1.0',b'"turn": 1.00000000000000000001')
        self.assertEqual(qa.compare(name,raw(a),altered)['state_mismatches'],['after_first'])

    def test_state_structure_and_real_coordinate_regressions_still_fail(self):
        name='pending-reference.json'; a=fixture(name); b=copy.deepcopy(a)
        b['after_a']['turn']=1.0
        b['after_b']['extra']=0
        b['points']['home'][0]=0.6
        row=qa.compare(name,raw(a),raw(b))
        self.assertEqual(row['status'],'FAIL')
        self.assertEqual(row['state_mismatches'],['after_b'])
        self.assertEqual(row['integer_to_decimal_fields']['after_a'],1)
        self.assertIn('home',row['tap_mismatches'])


if __name__=='__main__':unittest.main()
