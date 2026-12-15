import unittest
from unittest.mock import MagicMock
from public_rooms import PublicRooms
from match_service import MatchService

A,B,I=[f'00000000-0000-0000-0000-{n:012d}' for n in range(1,4)]

class RecoveryTests(unittest.TestCase):
    def test_recovery_route_and_scope(self):
        store=MagicMock()
        rooms=PublicRooms(store,{},'qa-v1')
        ticket={"id":I,"template":"plain","mode":"quick"}
        store.recover_public_ticket.return_value={"ok":True,"ticket":ticket}
        service=MatchService(store,None,lambda token:A if token=='valid' else None,'qa-v1',rooms=rooms)
        route='/v1/rooms/active'
        self.assertEqual(service.handle('GET',route,'Bearer valid'),(200,{"ok":True,"ticket":ticket}))
        store.recover_public_ticket.assert_called_once_with(A,'qa-v1')
        self.assertEqual(service.handle('GET',route,'Bearer invalid')[0],401)
        self.assertEqual(service.handle('POST',route,'Bearer valid',b'{}')[0],405)
        self.assertEqual(service.handle('GET',route,'Bearer valid',b'{}')[0],400)
        self.assertEqual(store.recover_public_ticket.call_count,1)
        for malformed in (dict(ticket,actor=B),dict(ticket,snapshot='secret'),dict(ticket,id='bad'),dict(ticket,mode='unknown')):
            store.recover_public_ticket.return_value={"ok":True,"ticket":malformed}
            self.assertFalse(rooms.recover(A)['ok'])
        store.recover_public_ticket.return_value={"ok":True,"ticket":None}
        self.assertEqual(rooms.recover(A),{"ok":True,"ticket":None})

if __name__=='__main__': unittest.main(verbosity=2)
