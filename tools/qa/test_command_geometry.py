import copy
import json
import unittest
import command_geometry as c

PID = '123'
BARS = {'navigationBars': {'rect': [0,1014,2280,1080]}}
NATIVE = f'I/TARVOKA_SAFE_INSETS( {PID}): {c.SNAPSHOT}'


def fixture():
    return dict(screen='command', snapshot=c.SNAPSHOT, viewport=[0,0,1520,720],
                safe=[0,0,1520,1006/1.5], root=[0,0,1520,720], tabs=[12,70,1496,580], tab=0,
                controls={name:dict(rect=[300,y,400,56],clip=[12,70,1496,580],scroll=True,disabled=False)
                          for name,y in [('save',400),('resume',200)]})


def line(row, pid=PID):
    return f'I/godot  ( {pid}): TARVOKA_SAFE_COMMAND '+json.dumps(row)


class GeometryTests(unittest.TestCase):
    def test_exact_safe_dispatch(self):
        r=fixture(); log=NATIVE+'\n'+line(r)
        receipt=c.latest(log,PID)
        self.assertEqual(receipt['count'],1)
        self.assertEqual(c.count(log+'\n'+line(r),PID),2)
        self.assertEqual(c.checked(receipt,BARS,[675,645],'save')['save'],(450,600,1050,684))
        self.assertIn('resume',c.checked(receipt,BARS,[675,330],'resume'))

    def test_log_binding(self):
        r=fixture()
        for bad in [line(r),NATIVE+'\n'+line(r,'999'),NATIVE+'\n'+line(r)+'\n'+NATIVE.replace('1014','1000'),
                    NATIVE+'\n'+line(r).replace('"tab": 0','"tab": 0, "tab": 0'),
                    NATIVE+'\n'+line(r).replace('"tab": 0','"tab": NaN')]:
            with self.subTest(bad=bad),self.assertRaises(ValueError): c.latest(bad,PID)

    def test_retired_receipt_cannot_dispatch_or_resurrect(self):
        log=NATIVE+'\n'+line(fixture())
        retired=f'I/godot  ( {PID}): TARVOKA_SAFE_COMMAND_INVALID'
        changed=NATIVE.replace('1014','1000')
        for stale in (log+'\n'+retired, log+'\n'+retired+'\n'+NATIVE,
                      log+'\n'+changed+'\n'+NATIVE):
            with self.subTest(stale=stale), self.assertRaises(ValueError): c.latest(stale,PID)
        fresh=log+'\n'+retired+'\n'+line(fixture())
        self.assertEqual(c.count(fresh,PID),2)
        self.assertEqual(c.latest(fresh,PID)['count'],2)
        self.assertIn('save',c.checked(c.latest(fresh,PID),BARS,[675,645],'save'))
        with self.assertRaises(ValueError): c.latest(log+'\n'+NATIVE,PID)
        renewed=log+'\n'+NATIVE+'\n'+line(fixture())
        self.assertEqual(c.latest(renewed,PID)['count'],2)
        self.assertIn('save',c.checked(c.latest(renewed,PID),BARS,[675,645],'save'))

    def test_foreign_retirement_is_not_ignored(self):
        log=NATIVE+'\n'+line(fixture())+'\nI/godot  ( 999): TARVOKA_SAFE_COMMAND_INVALID'
        for parser in (c.latest,c.count):
            with self.assertRaises(ValueError): parser(log,PID)

    def test_reject_invalid_dispatch(self):
        for change in ['disabled','clipped','wrong_tab','unsafe','missing','shifted','small','forged_type','bad_root']:
            r=fixture(); v=r['controls']['save']
            if change=='disabled': v['disabled']=True
            if change=='clipped': v['clip']=[12,70,1496,340]
            if change=='wrong_tab': r['tab']=1
            if change=='unsafe': v['rect']=[300,650,400,56]
            if change=='missing': del r['controls']['save']
            if change=='shifted': v['rect']=[800,400,400,56]
            if change=='small': v['rect']=[300,400,400,30]
            if change=='forged_type': v['disabled']=0
            if change=='bad_root': r['root']=[0,0,1520,650]
            with self.subTest(change=change),self.assertRaises(ValueError):
                c.checked({'row':r,'count':1},BARS,[675,645],'save')

    def test_boundaries_and_wrong_bar(self):
        receipt={'row':fixture(),'count':1}
        for point in [[1050,645],[675,684],[0,0],[float('nan'),645]]:
            with self.assertRaises(ValueError): c.checked(receipt,BARS,point,'save')
        with self.assertRaises(ValueError): c.checked(receipt,{'navigationBars':{'rect':[0,1000,2280,1080]}})

    def test_other_tab_has_no_targets(self):
        r=fixture();r['tab']=3;r['controls']={}
        self.assertEqual(c.checked({'row':r,'count':1},BARS),{})
        with self.assertRaises(ValueError):c.checked({'row':r,'count':1},BARS,[675,645],'save')


if __name__=='__main__':unittest.main()
