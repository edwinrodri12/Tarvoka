"""Authenticated competitive pilot. No admission or admin mutation routes."""
import re
from invitation_service import uid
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
    def __init__(self,store,ruleset):
        self.store,self.ruleset=store,ruleset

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
