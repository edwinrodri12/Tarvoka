import copy
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

from audit_ost43_artistic_review import APPROVAL, APPROVED_IDS, audit, catalog, digest, observations


class ReviewTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.repo = Path(self.tmp.name)
        root = self.repo/'assets/audio/music'
        root.mkdir(parents=True)
        self.rows = []
        for name in sorted(APPROVED_IDS)+[f'track_{i}' for i in range(41)]:
            raw = name.encode()
            (root/(name+'.ogg')).write_bytes(raw)
            self.rows.append({'id':name,'title':name,'category':'test','context':'fixture','sha256':digest(raw),'bytes':len(raw),'seconds':10,'loop':True})
        (root/'soundtrack_manifest.json').write_text(json.dumps({'tracks':self.rows}))
        (self.repo/'docs').mkdir()
        (self.repo/'docs/OST43_MASTERS.sha256').write_text(''.join(t['sha256']+'  assets/audio/music/'+t['id']+'.ogg\n' for t in self.rows))
        self.approval = self.repo/APPROVAL
        self.approval.parent.mkdir(parents=True)
        self.approval.write_text(json.dumps({'approval':'2026-12-14','status':'artistic approval; fixture','assets':{'assets/audio/music/'+t['id']+'.ogg':{'sha256':t['sha256']} for t in self.rows[:2]}}))
        self.patch = patch('audit_ost43_artistic_review.APPROVAL_SHA',digest(self.approval.read_bytes()))
        self.patch.start(); self.addCleanup(self.patch.stop)
        self.review = self.repo/'review.json'
        self.row = {'id':self.rows[2]['id'],'sha256':self.rows[2]['sha256'],'verdict':'aprobado','notes':'Review fixture'}
        self.data = {'schema':1,'scope':'manual listening','reviews':[self.row]}

    def write(self):
        self.review.write_text(json.dumps(self.data))

    def test_baseline(self):
        r = audit(self.repo)
        self.assertEqual((r['documented_approved'],r['pending_documented_approval']),(2,41))
        self.assertFalse(r['release_authorized'])

    def test_replacement_does_not_inherit_approval(self):
        music = self.repo/'assets/audio/music'
        pins = self.repo/'docs/OST43_MASTERS.sha256'
        for index in range(2):
            item = self.rows[index]
            data = (item['id'] + ' new version').encode()
            (music/(item['id']+'.ogg')).write_bytes(data)
            pins.write_text(pins.read_text().replace(item['sha256'], digest(data)))
            item.update(sha256=digest(data), bytes=len(data))
            (music/'soundtrack_manifest.json').write_text(json.dumps({'tracks':self.rows}))
            result = audit(self.repo)
            self.assertEqual(result['documented_approved'], 1-index)
            self.assertEqual(result['pending_documented_approval'], 42+index)
            self.assertIsNone(result['tracks'][index]['approval_date'])
            self.assertEqual(result['tracks'][index]['artistic_status'], 'pending_documented_approval')
            self.assertFalse(result['release_authorized'])

    def test_listening_not_approval(self):
        self.write(); r = audit(self.repo,self.review)
        self.assertEqual(r['listening_observations'],1)
        self.assertEqual(r['documented_approved'],2)
        self.assertEqual(r['tracks'][2]['artistic_status'],'pending_documented_approval')
        self.assertFalse(r['release_authorized'])

    def test_review_conflict(self):
        self.row.update(id=self.rows[0]['id'],sha256=self.rows[0]['sha256'],verdict='revisar')
        self.write(); r = audit(self.repo,self.review)
        self.assertTrue(r['tracks'][0]['review_conflict'])
        self.assertEqual(r['documented_approved'],2)

    def test_stale_hash(self):
        self.row['sha256']='0'*64; self.write()
        with self.assertRaisesRegex(ValueError,'Stale reviewed master'):
            audit(self.repo,self.review)

    def test_duplicate_track(self):
        self.data['reviews'].append(copy.deepcopy(self.row)); self.write()
        with self.assertRaisesRegex(ValueError,'duplicate reviewed track'):
            audit(self.repo,self.review)

    def test_duplicate_json_key(self):
        self.review.write_text('{"schema":1,"schema":1,"scope":"manual listening","reviews":[]}')
        with self.assertRaisesRegex(ValueError,'Duplicate JSON key'):
            audit(self.repo,self.review)

    def test_injected_approval(self):
        self.row['approval_date']='2026-12-15'; self.write()
        with self.assertRaisesRegex(ValueError,'Invalid review fields'):
            audit(self.repo,self.review)

    def test_wrong_verdict(self):
        self.row['verdict']='approved'; self.write()
        with self.assertRaisesRegex(ValueError,'Invalid listening verdict'):
            audit(self.repo,self.review)

    def test_wrong_scope(self):
        self.data['scope']='release'; self.write()
        with self.assertRaisesRegex(ValueError,'Unsupported listening report'):
            audit(self.repo,self.review)

    def test_approval_record_changed(self):
        self.approval.write_text('{}')
        with self.assertRaisesRegex(ValueError,'approval record changed'):
            audit(self.repo)

    def test_original_changed(self):
        (self.repo/'assets/audio/music'/ (self.rows[2]['id']+'.ogg')).write_bytes(b'bad')
        with self.assertRaisesRegex(ValueError,'Original master mismatch'):
            audit(self.repo)

    def test_unknown_track(self):
        self.row['id']='unknown'; self.write()
        with self.assertRaisesRegex(ValueError,'Unknown or duplicate'):
            audit(self.repo,self.review)

    def test_excess_notes(self):
        self.row['notes']='a'*4001; self.write()
        with self.assertRaisesRegex(ValueError,'Invalid listening notes'):
            audit(self.repo,self.review)


if __name__ == '__main__':
    unittest.main()
