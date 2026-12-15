#!/usr/bin/env python3
import hashlib
import math
import struct
import unittest

import audit_sfx_stereo_archive as stereo


class StereoCapture(unittest.TestCase):
    def fixture(self,name='single_tank',left=.1,right=.1):
        voices,effects,quiet=stereo.SCENARIOS[name];rate=22050;count=30000 if not quiet else 10000
        raw=struct.pack('<ff',left,right)*count
        l,r=struct.unpack('<ff',raw[:8])
        row={'name':name,'rate':rate,'frames':count,'requested_voices':voices,'effects_percent':effects,'quiet':quiet,'peak':max(abs(l),abs(r)),'rms':math.sqrt((l*l+r*r)/2),'near_fullscale_frames':0,'overrange_frames':0}
        return raw,row,dict(row,sha256=hashlib.sha256(raw).hexdigest())

    def test_two_active_channels(self):
        row=stereo.metrics(*self.fixture(left=.1,right=.2))
        self.assertGreater(row['max_lr_difference'],.09)
        self.assertEqual(set(row['channels']),{'left','right'})

    def test_silent_channels(self):
        row=stereo.metrics(*self.fixture('idle',0,0))
        self.assertEqual(row['channels']['left']['peak'],0)

    def test_reject_channel_defects(self):
        for args in (('single_tank',0,.1),('single_tank',.1,.99),('single_tank',float('nan'),.1),('muted',0,.1)):
            with self.subTest(args=args),self.assertRaises(ValueError):stereo.metrics(*self.fixture(*args))

    def test_reject_metadata_and_digest(self):
        for field,value in [('requested_voices',0),('rate',1),('frames',2),('peak',.5),('near_fullscale_frames',1)]:
            with self.subTest(field=field):
                raw,row,proof=self.fixture();row[field]=proof[field]=value
                with self.assertRaises(ValueError):stereo.metrics(raw,row,proof)
        raw,row,proof=self.fixture();proof['sha256']='0'*64
        with self.assertRaises(ValueError):stereo.metrics(raw,row,proof)

if __name__=='__main__':unittest.main()
