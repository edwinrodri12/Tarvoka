"""Authenticated competitive pilot. No admission or admin mutation routes."""
import re
import hashlib
from invitation_service import uid, TEMPLATE
from player_inbox import integer

SEASON=re.compile(r"[a-z0-9_-]{1,32}",re.ASCII)
HANDLE=re.compile(r"[a-z][a-z0-9_]{2,23}",re.ASCII)

def _fail(code="unavailable"):
    return {"ok":False,"code":code}

def stats(data,own=False):
    keys={"rating","games","wins"}|({"opted_in"} if own else {"handle"})
    if type(data) is not dict or set(data)!=keys:
        return False
    if not (integer(data["rating"],100,3000) and integer(data["games"],0,2147483647)
            and integer(data["wins"],0,data["games"])):
        return False
    if own:
        return type(data["opted_in"]) is bool
    return type(data["handle"]) is str and HANDLE.fullmatch(data["handle"]) is not None and data["games"]>=5

class RankedService:
    def __init__(self,store,ruleset,catalogue=None):
        self.store,self.ruleset=store,ruleset
        self.catalogue=dict(catalogue or {})
        self.digests={name:hashlib.sha256(snapshot.encode('utf-8')).hexdigest() for name,snapshot in self.catalogue.items()}

    def view(self,actor):
        try:
            actor=uid(actor)
            result=self.store.ranked_view(actor,self.ruleset)
            if type(result) is not dict or set(result)!={"ok","season","own","leaders"} or result["ok"] is not True:
                return _fail()
            season,own,leaders=result["season"],result["own"],result["leaders"]
            if type(leaders) is not list or len(leaders)>32:
                return _fail()
            if season is None:
                return result if own is None and not leaders else _fail()
            if type(season) is not str or not SEASON.fullmatch(season) or (own is not None and not stats(own,True)):
                return _fail()
            previous=None
            seen=set()
            for item in leaders:
                if not stats(item) or item["handle"] in seen:
                    return _fail()
                key=(-item["rating"],-item["games"],item["handle"])
                if previous is not None and key<=previous:
                    return _fail()
                previous=key
                seen.add(item["handle"])
            return result
        except Exception:
            return _fail()

    def consent(self,actor,data):
        try:
            actor=uid(actor)
            if type(data) is not dict or set(data)!={"season","opted_in"} or type(data["season"]) is not str or not SEASON.fullmatch(data["season"]) or type(data["opted_in"]) is not bool:
                return _fail("invalid_request")
            result=self.store.ranked_consent(actor,self.ruleset,data["season"],data["opted_in"])
            if type(result) is dict and set(result)=={"ok","season","opted_in"} and result["ok"] is True and result["season"]==data["season"] and result["opted_in"] is data["opted_in"]:
                return result
            return _fail()
        except Exception:
            return _fail()

    @staticmethod
    def ticket(value):
        if type(value) is not dict or set(value)!={"id","season","template","status","match_id"}:
            raise ValueError("ticket")
        uid(value["id"])
        if type(value["season"]) is not str or not SEASON.fullmatch(value["season"]) or type(value["template"]) is not str or not TEMPLATE.fullmatch(value["template"]):
            raise ValueError("ticket context")
        if value["status"] not in ("waiting","matched","cancelled","expired"):
            raise ValueError("ticket status")
        if value["status"]=="matched":
            uid(value["match_id"])
        elif value["match_id"] is not None:
            raise ValueError("unexpected match")
        return value.copy()

    def queue_context(self,actor):
        try:
            result=self.store.ranked_queue_context(uid(actor),self.ruleset)
            if type(result) is not dict or set(result)!={"ok","season","digests","ticket","can_enqueue"} or result["ok"] is not True or type(result["can_enqueue"]) is not bool:
                return _fail()
            season,digests=result["season"],result["digests"]
            if type(digests) is not list or len(digests)>128 or any(type(d) is not str or not re.fullmatch("[0-9a-f]{64}",d) for d in digests):
                return _fail()
            if season is None:
                if digests or result["can_enqueue"]: return _fail()
            elif type(season) is not str or not SEASON.fullmatch(season):
                return _fail()
            return {"ok":True,"season":season,"templates":sorted(n for n,d in self.digests.items() if d in digests),
                    "turn_seconds":172800,"can_enqueue":result["can_enqueue"],"ticket":None if result["ticket"] is None else self.ticket(result["ticket"])}
        except Exception:
            return _fail()

    def queue_receipt(self,result,ident):
        if type(result) is not dict:
            return _fail()
        if result.get("ok") is False and result.get("code") in ("invalid_request","unavailable","template_unavailable","room_conflict","room_limit","consent_required"):
            return _fail(result["code"])
        if set(result)!={"ok","ticket"} or result["ok"] is not True:
            return _fail()
        ticket=self.ticket(result["ticket"])
        return {"ok":True,"ticket":ticket} if ticket["id"]==ident else _fail()

    def enqueue(self,actor,data):
        try:
            if type(data) is not dict or set(data)!={"id","season","template","turn_seconds"}:
                raise ValueError("queue envelope")
            actor,ident=uid(actor),uid(data["id"])
            season,template,seconds=data["season"],data["template"],data["turn_seconds"]
            if type(season) is not str or not SEASON.fullmatch(season) or type(template) is not str or not TEMPLATE.fullmatch(template) or type(seconds) is not int or seconds!=172800:
                raise ValueError("queue parameters")
        except (ValueError,TypeError,AttributeError):
            return _fail("invalid_request")
        try:
            if template not in self.catalogue:
                return _fail("template_unavailable")
            result=self.queue_receipt(self.store.enqueue_ranked(ident,actor,self.ruleset,season,template,seconds,self.catalogue[template]),ident)
            if result.get("ok") and (result["ticket"]["season"]!=season or result["ticket"]["template"]!=template):
                return _fail()
            return result
        except Exception:
            return _fail()

    def cancel_ticket(self,actor,data):
        try:
            if type(data) is not dict or set(data)!={"id"}:
                raise ValueError("cancel envelope")
            actor,ident=uid(actor),uid(data["id"])
        except (ValueError,TypeError,AttributeError):
            return _fail("invalid_request")
        try:
            result=self.queue_receipt(self.store.cancel_ranked_ticket(ident,actor,self.ruleset),ident)
            return _fail() if result.get("ok") and result["ticket"]["status"]=="waiting" else result
        except Exception:
            return _fail()
