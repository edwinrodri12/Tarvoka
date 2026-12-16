import json
from io import BytesIO
import unittest
from unittest.mock import MagicMock
from workshop_feedback import WorkshopFeedback, FeedbackStore, parse_feedback
from workshop_http import WorkshopHTTP
from http_adapter import MatchWSGI

A,I,B = [f'00000000-0000-0000-0000-{i:012d}' for i in range(1,4)]
PATH='/v1/workshop/maps/'+I
SUMMARY={'ok':True,'id':I,'count':2,'total':9,'own_rating':4,'can_rate':True}

class FeedbackTests(unittest.TestCase):
    def setUp(self):
        self.store=MagicMock()
        self.store.summary.return_value=SUMMARY
        self.store.rate.return_value=SUMMARY
        self.store.report.return_value={'ok':True,'id':I,'code':'reported'}
        self.service=WorkshopFeedback(self.store,'v1')

    def test_valid_feedback_and_identity(self):
        self.assertEqual(self.service.handle('summary',A,I),SUMMARY)
        self.assertEqual(self.service.handle('rate',A,I,b'{"rating":4}'),SUMMARY)
        self.assertEqual(self.service.handle('report',A,I,b'{"reason":"copied_content"}')['code'],'reported')
        self.store.summary.assert_called_once_with(A,'v1',I)
        self.store.rate.assert_called_once_with(A,'v1',I,4)
        self.store.report.assert_called_once_with(A,'v1',I,'copied_content')

    def test_invalid_feedback_never_reaches_store(self):
        for body in (b'{"rating":true}',b'{"rating":4.0}',b'{"rating":0}',b'{"rating":6}',b'{"rating":2,"rating":4}',b'{"rating":4,"actor":"other"}',b'{"rating":NaN}',b'x'*257,b'[]'):
            self.assertEqual(self.service.handle('rate',A,I,body)['code'],'invalid_request')
        for body in (b'{"reason":"free text"}',b'{"reason":"other","text":"hi"}',b'{"reason":null}'):
            self.assertEqual(self.service.handle('report',A,I,body)['code'],'invalid_request')
        self.assertEqual(self.service.handle('summary','bad',I)['code'],'invalid_request')
        self.assertEqual(self.service.handle('summary',A,I,b'{}')['code'],'invalid_request')
        self.assertEqual(self.store.mock_calls,[])

    def test_rating_receipt_math_and_privacy(self):
        for bad in ({**SUMMARY,'actor':A},{**SUMMARY,'id':B},{**SUMMARY,'count':True},{**SUMMARY,'count':0},{**SUMMARY,'total':10},{**SUMMARY,'own_rating':5,'total':2},{**SUMMARY,'can_rate':False},{**SUMMARY,'own_rating':True}):
            self.store.summary.return_value=bad
            self.assertFalse(self.service.handle('summary',A,I)['ok'])
        self.store.rate.return_value={**SUMMARY,'own_rating':5}
        self.assertFalse(self.service.handle('rate',A,I,b'{"rating":4}')['ok'])
        self.store.summary.return_value={'ok':True,'id':I,'count':0,'total':0,'own_rating':None,'can_rate':False}
        self.assertTrue(self.service.handle('summary',A,I)['ok'])

    def test_report_receipt_no_identity_or_private_reason(self):
        for bad in ({'ok':True,'id':I,'code':'reported','reason':'other'},{'ok':1,'id':I,'code':'reported'},{'ok':True,'id':B,'code':'reported'}):
            self.store.report.return_value=bad
            self.assertFalse(self.service.handle('report',A,I,b'{"reason":"other"}')['ok'])
        self.store.report.return_value={'ok':False,'code':'feedback_limit','private':'secret'}
        self.assertEqual(self.service.handle('report',A,I,b'{"reason":"other"}'),{'ok':False,'code':'feedback_limit'})

    def test_db_parameterization_no_review_functions(self):
        call=MagicMock(); store=FeedbackStore(call)
        store.rate(A,'v1',I,4)
        self.assertEqual(call.call_args.args[1],(A,'v1',I,4))
        self.assertNotIn(A,call.call_args.args[0])
        store.summary(A,'v1',I); self.assertEqual(call.call_args.args[1],(A,'v1',I))
        store.report(A,'v1',I,'other'); self.assertEqual(call.call_args.args[1],(A,'v1',I,'other'))
        self.assertFalse(hasattr(store,'review'))

    def test_http_feedback_optional_and_bounded(self):
        auth=MagicMock(return_value=A)
        w=WorkshopHTTP(MagicMock(),auth,feedback=self.service)
        app=MatchWSGI(MagicMock(),w)
        def request(method,path,body=b'',token='Bearer verified'):
            start=MagicMock()
            result=json.loads(b''.join(app({'REQUEST_METHOD':method,'PATH_INFO':path,'CONTENT_LENGTH':str(len(body)),'CONTENT_TYPE':'application/json','HTTP_AUTHORIZATION':token,'wsgi.input':BytesIO(body)},start)))
            return int(start.call_args.args[0].split()[0]),result
        self.assertEqual(request('GET',PATH+'/rating'),(200,SUMMARY))
        self.assertEqual(request('POST',PATH+'/rating',b'{"rating":4}'),(200,SUMMARY))
        self.assertEqual(request('POST',PATH+'/report',b'{"reason":"other"}')[0],200)
        self.assertEqual(request('POST',PATH+'/report',b'x'*257)[0],413)
        self.assertEqual(request('GET',PATH+'/rating',token='bad')[0],401)
        self.assertEqual(request('GET',PATH+'/reports')[0],404)
        self.store.report.assert_called_once_with(A,'v1',I,'other')
        w.feedback=None
        self.assertEqual(request('GET',PATH+'/rating')[0],404)

if __name__=='__main__': unittest.main(verbosity=2)
