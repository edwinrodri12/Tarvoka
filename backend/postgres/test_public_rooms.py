import json
import unittest
from unittest.mock import MagicMock

from match_service import MatchService
from public_rooms import PublicRooms

A,B,I,J = [f'00000000-0000-0000-0000-{n:012d}' for n in range(1,5)]
SNAPSHOT = '{"version":1,"faction":0,"winner":-1}'


class PublicRoomTests(unittest.TestCase):
    def setUp(self):
        self.store = MagicMock()
        self.rooms = PublicRooms(self.store, {"plain": SNAPSHOT}, "qa-v1")
        self.store.create_public_ticket.return_value = {"ok":True,"code":"waiting","id":I}
        self.store.act_public_ticket.return_value = {"ok":True,"code":"matched","id":I,"match_id":I}
        self.store.list_public_rooms.return_value = {"ok":True,"items":[],"next":None}

    def test_server_pinned_template_and_actor(self):
        data = {"id":I,"template":"plain","mode":"quick"}
        self.assertEqual(self.rooms.create(A,data)["code"],"waiting")
        self.store.create_public_ticket.assert_called_once_with(I,A,"plain","qa-v1","quick",SNAPSHOT)
        for extra in ({"actor":B},{"snapshot":"fake"},{"ruleset":"other"},{"mode":True},{"id":"../bad"}):
            self.assertEqual(self.rooms.create(A,dict(data,**extra))["code"],"invalid_request")
        self.assertEqual(self.rooms.create(A,dict(data,template="missing"))["code"],"template_unavailable")
        self.assertEqual(self.store.create_public_ticket.call_count,1)

    def test_reject_leaky_receipts(self):
        self.store.act_public_ticket.return_value["snapshot"]="secret"
        self.assertEqual(self.rooms.act(A,I,"status",{}),{"ok":False,"code":"unavailable"})
        self.store.act_public_ticket.return_value={"ok":True,"id":I,"code":"matched","match_id":J}
        self.assertFalse(self.rooms.act(A,I,"join",{})["ok"])
        self.assertEqual(self.rooms.act(A,I,"status",{})["match_id"],J)
        self.assertFalse(self.rooms.act(A,I,"cancel",{"actor":B})["ok"])

    def test_list_privacy_and_ordering(self):
        item={"id":I,"template":"plain","expires":1800000000}
        self.store.list_public_rooms.return_value={"ok":True,"items":[item],"next":None}
        self.assertEqual(self.rooms.list(A,None)["items"],[item])
        for bad in ([dict(item,actor=B)],[dict(item,expires=True)],[item,item],[dict(item,id="bad")]):
            self.store.list_public_rooms.return_value={"ok":True,"items":bad,"next":None}
            self.assertFalse(self.rooms.list(A,None)["ok"])
        self.store.list_public_rooms.return_value={"ok":True,"items":[item],"next":I}
        self.assertFalse(self.rooms.list(A,None)["ok"])
        self.store.list_public_rooms.return_value={"ok":True,"items":[item],"next":None}
        self.assertFalse(self.rooms.list(A,I)["ok"])

    def test_authenticated_routes_and_methods(self):
        service=MatchService(self.store,None,lambda token: A if token=="valid" else None,
                             "qa-v1",rooms=self.rooms)
        call=lambda method,path,body=b"":service.handle(method,path,"Bearer valid",body)
        raw=json.dumps({"id":I,"template":"plain","mode":"room"}).encode()
        self.assertEqual(call("POST","/v1/rooms",raw)[0],200)
        self.assertEqual(call("GET","/v1/rooms")[0],200)
        self.assertEqual(call("GET","/v1/rooms/after/"+I)[0],200)
        self.store.list_public_rooms.assert_called_with(A,"qa-v1",I)
        self.assertEqual(call("GET","/v1/rooms/"+I)[0],200)
        self.assertEqual(call("POST","/v1/rooms/"+I+"/join",b"{}")[0],200)
        self.assertEqual(call("GET","/v1/rooms/"+I+"/join")[0],405)
        self.assertEqual(call("POST","/v1/rooms/after/"+I,b"{}")[0],405)
        self.assertEqual(call("POST","/v1/rooms/"+I+"/cancel",b'{"actor":"bad"}')[0],400)
        self.assertEqual(call("POST","/v1/rooms",b'{"id":1,"id":2}')[0],400)
        self.assertEqual(call("GET","/v1/rooms",b"{}")[0],400)
        self.assertEqual(service.handle("GET","/v1/rooms","Bearer invalid")[0],401)
        self.assertEqual(MatchService(self.store,None,lambda _:A,"qa-v1").handle("GET","/v1/rooms","Bearer valid")[0],404)

    def test_error_mapping_and_transport_exception(self):
        service=MatchService(self.store,None,lambda _:A,"qa-v1",rooms=self.rooms)
        raw=json.dumps({"id":I,"template":"plain","mode":"room"}).encode()
        for code,status in (("room_conflict",409),("room_limit",429)):
            self.store.create_public_ticket.return_value={"ok":False,"code":code}
            self.assertEqual(service.handle("POST","/v1/rooms","Bearer valid",raw)[0],status)
        self.store.create_public_ticket.side_effect=RuntimeError("private")
        self.assertEqual(self.rooms.create(A,json.loads(raw)),{"ok":False,"code":"unavailable"})


if __name__=="__main__":
    unittest.main(verbosity=2)
