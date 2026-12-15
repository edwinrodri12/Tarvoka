import unittest
from unittest.mock import MagicMock
from player_inbox import PlayerInbox
from match_service import MatchService

def ident(n): return f'00000000-0000-0000-0000-{n:012d}'
A,B=ident(100),ident(101)

def row(n,epoch=1700000000):
    return {'id':ident(n),'opponent':B,'ruleset':'v1','seat':0,'revision':1,
            'winner':0,'reason':'surrender','ended_epoch':epoch}

def page(items,cursor=None): return {'ok':True,'items':items,'next':cursor}

class HistoryTests(unittest.TestCase):
    def setUp(self):
        self.store=MagicMock()
        self.inbox=PlayerInbox(self.store)
        self.service=MatchService(self.store,None,lambda _:A,'v1',inbox=self.inbox)
    def test_route_and_order(self):
        data=page([row(1,1700000001),row(3),row(2)])
        self.store.list_match_history.return_value=data
        self.assertEqual(self.service.handle('GET','/v1/inbox/history','Bearer verified'),(200,data))
        self.store.list_match_history.assert_called_once_with(A,None)
        self.assertEqual(self.service.handle('POST','/v1/inbox/history','Bearer verified',b'{}')[0],405)
    def test_privacy_and_cursor(self):
        for items in ([row(1),row(2)],[row(1),row(1)], [dict(row(1),snapshot='private')], [dict(row(1),winner=-1)], [dict(row(1),reason='fake')]):
            self.store.list_match_history.return_value=page(items)
            self.assertFalse(self.inbox.list(A,'history')['ok'])
        self.store.list_match_history.return_value=page([row(1)])
        self.assertFalse(self.inbox.list(A,'history',ident(1))['ok'])
        items=[row(n) for n in range(32,0,-1)]
        self.store.list_match_history.return_value=page(items,ident(1))
        self.assertTrue(self.inbox.list(A,'history')['ok'])

if __name__=='__main__': unittest.main(verbosity=2)
