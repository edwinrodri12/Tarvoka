import copy
import json
import unittest
import android_3d_surface_receipt as s

PID = '11'
NATIVE = f'I/TARVOKA_SAFE_INSETS ({PID}): {s.SNAPSHOT}'
NAV = [0, 1014, 2280, 1080]
SAFE = [0, 0, 1520, 1006/1.5]
HUD = dict(snapshot=s.SNAPSHOT, viewport=s.VIEWPORT, safe=SAFE, hud=SAFE, controls={'end_turn_button':[1400,600,50,50]})
COMMAND = dict(screen='command', snapshot=s.SNAPSHOT, viewport=s.VIEWPORT, safe=SAFE, root=s.VIEWPORT, tabs=SAFE, tab=0,
               controls={name:dict(rect=[220,y,210,54],clip=s.VIEWPORT,scroll=False,disabled=False) for name,y in [('save',300),('resume',100)]})


def line(tag, row=None, pid=PID):
    return f'I/godot ({pid}): {tag}'+(' '+json.dumps(row) if row is not None else '')


def read(lines, surface):
    return s.latest('\n'.join(lines), PID, surface)


class SurfaceReceipt(unittest.TestCase):
    def test_distinct_hud_and_command_lifecycle(self):
        rows=[NATIVE,line('TARVOKA_SAFE_HUD_3D',HUD),line('TARVOKA_SAFE_HUD',dict(HUD,controls={})),NATIVE]
        self.assertEqual(read(rows,'3d'),HUD)
        with self.assertRaises(ValueError):read(rows,'command')
        rows += [line('TARVOKA_SAFE_HUD_3D_HIDDEN'),line('TARVOKA_SAFE_COMMAND',COMMAND)]
        self.assertEqual(read(rows,'command'),COMMAND)
        with self.assertRaises(ValueError):read(rows,'3d')
        rows += [line('TARVOKA_SAFE_COMMAND_UNAVAILABLE'),line('TARVOKA_SAFE_HUD_3D',HUD)]
        self.assertEqual(read(rows,'3d'),HUD)
        rows += [line('TARVOKA_SAFE_HUD_3D_UNAVAILABLE'),NATIVE]
        with self.assertRaises(ValueError):read(rows,'3d')
        self.assertEqual(read(rows+[line('TARVOKA_SAFE_HUD_3D',HUD)],'3d'),HUD)

    def test_reject_stale_foreign_conflicting_or_legacy_receipts(self):
        h=line('TARVOKA_SAFE_HUD_3D',HUD)
        c=line('TARVOKA_SAFE_COMMAND',COMMAND)
        old=line('TARVOKA_SAFE_HUD',HUD)
        changed=NATIVE.replace('1014','1000')
        for rows,surface in [([NATIVE,old],'3d'),([h,NATIVE],'3d'),([NATIVE,h,changed,NATIVE],'3d'),([NATIVE,h,line('TARVOKA_SAFE_HUD_3D_HIDDEN')],'3d'),([NATIVE,h,line('TARVOKA_SAFE_HUD_3D_UNAVAILABLE')],'3d'),([NATIVE,h,c],'command'),([NATIVE,c,h],'3d'),([NATIVE,line('TARVOKA_SAFE_HUD_3D',HUD,pid='22')],'3d'),([NATIVE,h,line('TARVOKA_SAFE_HUD_3D_HIDDEN',{})],'3d'),([NATIVE,line('TARVOKA_SAFE_COMMAND',{**COMMAND,'snapshot':'wrong'})],'command'),([NATIVE,line('TARVOKA_SAFE_COMMAND',{**COMMAND,'screen':'home'})],'command'),([NATIVE,c,line('TARVOKA_SAFE_COMMAND_UNAVAILABLE')],'command')]:
            with self.subTest(rows=rows),self.assertRaises(ValueError):read(rows,surface)
        dup=c.replace('"screen": "command"','"screen": "command", "screen": "command"')
        with self.assertRaises(ValueError):read([NATIVE,dup],'command')

    def test_actual_invalidation_and_malformed_receipts(self):
        c=line('TARVOKA_SAFE_COMMAND',COMMAND)
        for invalid in (line('TARVOKA_SAFE_COMMAND_INVALID'),line('TARVOKA_SAFE_COMMAND_INVALID',{}), 'I/TARVOKA_SAFE_INSETS (11): unavailable', 'I/godot (11): TARVOKA_SAFE_COMMAND_INVALID broken'):
            with self.subTest(invalid=invalid),self.assertRaises(ValueError):read([NATIVE,c,invalid],'command')
        self.assertEqual(read([NATIVE,c,line('TARVOKA_SAFE_COMMAND_INVALID'),c],'command'),COMMAND)

    def test_hud_geometry_uses_actual_bounds(self):
        self.assertEqual(s.hud_geometry(HUD,NAV,'end_turn_button',[2130,930]),[2100,900,2175,975])
        for row, target, point in [({**HUD,'hud':[0,0,1520,720]},'end_turn_button',None),(HUD,'missing',None),(HUD,'end_turn_button',[2175,930]),(HUD,'end_turn_button',[True,930]),({**HUD,'controls':{'end_turn_button':[1400,600,50,50],'menu_button':[1420,610,50,50]}},'end_turn_button',None),({**HUD,'controls':{'end_turn_button':[1510,600,50,50]}},'end_turn_button',None)]:
            with self.subTest(row=row,target=target,point=point),self.assertRaises(ValueError):s.hud_geometry(row,NAV,target,point)

    def test_four_tab_geometry_is_not_four_tab_touch_authority(self):
        for tab in range(1, 4):
            row = {**COMMAND, 'tab': tab, 'controls': {}}
            self.assertEqual(read([NATIVE,line('TARVOKA_SAFE_COMMAND',row)],'command'),row)
            with self.assertRaises(ValueError):s.command_geometry(row,NAV,'save')
        for tab in (True, -1, 4, '0'):
            with self.assertRaises(ValueError):read([NATIVE,line('TARVOKA_SAFE_COMMAND',{**COMMAND,'tab':tab})],'command')
        with self.assertRaises(ValueError):s.command_geometry({**COMMAND,'tabs':[0,0,1520,720]},NAV,'save')

    def test_command_hit_uses_clip_and_margin(self):
        row=copy.deepcopy(COMMAND)
        self.assertEqual(s.command_geometry(row,NAV,'save',[400,480]),[330,450,645,531])
        row['controls']['save']['clip']=[250,300,150,54]
        self.assertEqual(s.command_geometry(row,NAV,'save',[400,480]),[375,450,600,531])
        with self.assertRaises(ValueError):s.command_geometry(row,NAV,'save',[350,480])
        with self.assertRaises(ValueError):s.command_geometry(row,NAV,'resume',[400,480])
        with self.assertRaises(ValueError):s.command_geometry(row,NAV,'save',[400,531])

    def test_reject_command_geometry_mutations(self):
        for key,val in [('snapshot','x'),('viewport',[0,0,1280,720]),('safe',[0,0,1520,720]),('root',[0,0,1600,720]),('controls',{})]:
            with self.subTest(key=key),self.assertRaises(ValueError):s.command_geometry({**COMMAND,key:val},NAV,'save')
        for field,val in [('disabled',True),('scroll','false'),('rect',[220,300,210,0]),('rect',[220,100,210,54]),('clip',[0,0,2000,720]),('clip',[220,300,20,20]),('rect',[220,670,210,54]),('rect',[True,300,210,54])]:
            row=copy.deepcopy(COMMAND);row['controls']['save'][field]=val
            with self.subTest(field=field,val=val),self.assertRaises(ValueError):s.command_geometry(row,NAV,'save')
        with self.assertRaises(ValueError):s.command_geometry(COMMAND,[0,1000,2280,1080],'save')
        with self.assertRaises(ValueError):s.command_geometry(COMMAND,NAV,'save',[True,480])


if __name__=='__main__':unittest.main()
