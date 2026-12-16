import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import MagicMock

from godot_process_engine import GodotProcessEngine
from projection_worker import view_match

MATCH = '00000000-0000-0000-0000-000000000001'
ACTOR = '00000000-0000-0000-0000-000000000002'

PEER = '''import json,sys,pathlib
source,target=map(pathlib.Path,sys.argv[1:])
data=json.loads(source.read_text())
assert source.stat().st_mode & 0o077 == 0
assert set(data)=={"snapshot","seat","revision","op"}
assert data["op"]=="view" and data["snapshot"]=="private" and data["seat"]==1
view={"version":1,"revision":data["revision"],"active_seat":0,"winner":-1,
      "terrain":[["unknown"]*10 for _ in range(8)],"fog":[["unknown"]*10 for _ in range(8)],"units":[]}
view["units"]=[{"id":"map_1","faction":1,"hp":10,"pos":[9,7],"role":"line"}]
view["terrain"][7][9]="plain"
view["fog"][7][9]="visible"
target.write_text(json.dumps({"ok":True,"view":view}))
'''


class ProjectionProcessTests(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.TemporaryDirectory()
        self.addCleanup(self.folder.cleanup)
        self.peer = Path(self.folder.name) / 'worker.py'
        self.peer.write_text(PEER)
        self.engine = GodotProcessEngine([sys.executable, str(self.peer)], timeout=3)
        self.store = MagicMock()
        self.store.load.return_value = {'ok': True, 'code': 'ready', 'seat': 1,
                                        'revision': 5, 'ruleset': 'v1', 'snapshot': 'private'}

    def call(self):
        return view_match(self.store, self.engine, match_id=MATCH, actor_id=ACTOR, ruleset='v1')

    def test_real_child_view(self):
        reply = self.call()
        self.assertTrue(reply['ok'])
        self.assertEqual(reply['view']['revision'], 5)
        self.assertEqual(reply['view']['units'][0]['id'], 'map_1')
        self.assertNotIn('snapshot', reply)

    def test_private_field_from_child(self):
        self.peer.write_text(PEER.replace('"view":view}', '"view":view,"snapshot":"private"}'))
        self.assertEqual(self.call(), {'ok': False, 'code': 'unavailable'})

    def test_child_failure_is_generic(self):
        self.peer.write_text('raise RuntimeError("private details")')
        self.assertEqual(self.call(), {'ok': False, 'code': 'unavailable'})


if __name__ == '__main__':
    unittest.main(verbosity=2)
