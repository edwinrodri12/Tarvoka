import unittest
from unittest.mock import MagicMock
from player_inbox import PlayerInbox
from authority_worker import PostgresStore
from match_service import MatchService


def ident(n):
    return f"00000000-0000-0000-0000-{n:012d}"


A, B = ident(100), ident(101)
PATH = '/v1/inbox/matches'
AUTH = 'Bearer verified'


def match(n):
    return {'id':ident(n),'opponent':B,'ruleset':'v1','seat':0,'revision':3,'active_seat':1,'winner':-1}


def page(items, cursor=None):
    return {'ok':True,'items':items,'next':cursor}


class InboxTests(unittest.TestCase):
    def setUp(self):
        self.store=MagicMock()
        self.engine=MagicMock()
        self.auth=MagicMock(return_value=A)
        self.inbox=PlayerInbox(self.store)
        self.service=MatchService(self.store,self.engine,self.auth,'v1',inbox=self.inbox)
        self.store.list_inbox.return_value=page([match(1)])

    def test_match_list_without_engine(self):
        self.assertEqual(self.service.handle('GET',PATH,AUTH),(200,page([match(1)])))
        self.store.list_inbox.assert_called_once_with(A,'matches',None)
        self.engine.assert_not_called()
        self.engine.view.assert_not_called()

    def test_invitation_list(self):
        item={'id':ident(2),'opponent':B,'ruleset':'v1','direction':'incoming','template':'map-v1','expires_epoch':1800000000}
        self.store.list_inbox.return_value=page([item])
        self.assertEqual(self.service.handle('GET','/v1/inbox/invitations',AUTH),(200,page([item])))
        self.store.list_inbox.assert_called_once_with(A,'invitations',None)

    def test_cursor(self):
        items=[match(i) for i in range(2,34)]
        self.store.list_inbox.return_value=page(items,ident(33))
        self.assertEqual(self.service.handle('GET',PATH+'/after/'+ident(1),AUTH),(200,page(items,ident(33))))
        self.store.list_inbox.assert_called_once_with(A,'matches',ident(1))

    def test_privacy_and_unexpected_keys(self):
        for key in ('snapshot','contacts','seat1','credits'):
            self.store.list_inbox.return_value=page([{**match(1),key:'private'}])
            self.assertEqual(self.inbox.list(A,'matches'),{'ok':False,'code':'unavailable'})
        self.store.list_inbox.return_value={**page([]),'snapshot':'private'}
        self.assertFalse(self.inbox.list(A,'matches')['ok'])

    def test_malformed_and_duplicate_pages(self):
        for result in (page([match(2),match(1)]),page([match(1),match(1)]),page([match(1)],ident(1)),page([match(i) for i in range(33)]),page([{**match(1),'seat':True}]),page([{**match(1),'opponent':A}]),page([{**match(1),'revision':-1}])):
            self.store.list_inbox.return_value=result
            self.assertFalse(self.inbox.list(A,'matches')['ok'])
        self.store.list_inbox.return_value=page([match(1)])
        self.assertFalse(self.inbox.list(A,'matches',ident(1))['ok'])

    def test_bad_invitation_fields(self):
        item={'id':ident(1),'opponent':B,'ruleset':'v1','direction':'incoming','template':'map-v1','expires_epoch':1800000000}
        for change in ({'direction':'public'},{'template':'../map'},{'expires_epoch':True}):
            self.store.list_inbox.return_value=page([{**item,**change}])
            self.assertFalse(self.inbox.list(A,'invitations')['ok'])

    def test_actor_and_route_bound(self):
        self.assertEqual(self.service.handle('GET',PATH,'invalid')[0],401)
        self.assertEqual(self.service.handle('GET',PATH+'?actor='+B,AUTH)[0],404)
        self.assertEqual(self.service.handle('GET',PATH+'/after/'+'x'*36,AUTH)[0],404)
        self.assertEqual(self.service.handle('POST',PATH,AUTH,b'{}')[0],405)
        self.assertEqual(self.service.handle('GET',PATH,AUTH,b'{}')[0],400)
        self.store.list_inbox.assert_not_called()

    def test_disabled_and_database_failure(self):
        self.service.inbox=None
        self.assertEqual(self.service.handle('GET',PATH,AUTH)[0],404)
        self.store.list_inbox.side_effect=RuntimeError('secret')
        self.assertEqual(self.inbox.list(A,'matches'),{'ok':False,'code':'unavailable'})

    def test_empty_and_invalid_kind(self):
        self.store.list_inbox.return_value=page([])
        self.assertEqual(self.inbox.list(A,'matches'),page([]))
        self.assertEqual(self.inbox.list(A,'public'),{'ok':False,'code':'invalid_request'})

    def test_bound_db_call(self):
        conn=MagicMock(); cursor=conn.cursor.return_value.__enter__.return_value
        cursor.fetchone.return_value=(page([]),)
        store=PostgresStore(lambda:conn)
        self.assertEqual(store.list_inbox(A,'matches',None),page([]))
        query,args=cursor.execute.call_args.args
        self.assertNotIn(A,query)
        self.assertEqual(args,(A,'matches',None))
        conn.commit.assert_called_once()
        conn.close.assert_called_once()


if __name__=='__main__': unittest.main(verbosity=2)
