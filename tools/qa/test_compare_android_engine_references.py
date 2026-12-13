import copy
import json
import unittest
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


if __name__=='__main__':unittest.main()
