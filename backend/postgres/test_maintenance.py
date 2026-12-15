import unittest
from unittest.mock import MagicMock
from maintenance import run,ROLE,TABLES

SUMMARY={'ok':True,'tables':[{'table':n,'total_bytes':0,'estimated_rows':0} for n in sorted(TABLES)],'expired_pending_capped':{'invitations':0,'public_rooms':0,'ranked':0},'expired_count_cap':1025}

def receipt(n,batch=2):
    return {'ok':True,'invitations':n,'public_rooms':0,'ranked':0,'payload_bytes_removed':0,'batch_limit_per_table':batch}

class MaintenanceTests(unittest.TestCase):
    def setUp(self):
        self.connect=MagicMock()
        self.conn=self.connect.return_value.__enter__.return_value
        self.conn.execute.return_value.fetchone.side_effect=[(ROLE,False,False,False),(SUMMARY,)]

    def test_default_read_only(self):
        self.assertEqual(run(self.connect),{'before':SUMMARY,'batches':[]})
        self.assertEqual(self.conn.execute.call_count,2)
        self.conn.commit.assert_not_called()

    def test_explicit_bounded_batches(self):
        self.conn.execute.return_value.fetchone.side_effect=[(ROLE,False,False,False),(SUMMARY,),(receipt(2),),(receipt(1),),(SUMMARY,)]
        self.assertEqual(run(self.connect,apply=True,batch=2,max_batches=4),{'before':SUMMARY,'batches':[receipt(2),receipt(1)],'after':SUMMARY})
        self.assertEqual(self.conn.commit.call_count,2)

    def test_reject_elevated_role(self):
        for role in [('postgres',True,True,False),(ROLE,True,False,False),(ROLE,False,True,False),(ROLE,False,False,True)]:
            self.conn.execute.return_value.fetchone.side_effect=[role]
            with self.assertRaises(RuntimeError): run(self.connect,apply=True)
        self.conn.commit.assert_not_called()

    def test_reject_bad_limits_without_connection(self):
        for args in ({'batch':0},{'batch':257},{'batch':True},{'max_batches':17},{'apply':1}):
            with self.assertRaises(ValueError): run(self.connect,**args)
        self.connect.assert_not_called()

    def test_reject_unexpected_summary_fields(self):
        self.conn.execute.return_value.fetchone.side_effect=[(ROLE,False,False,False),(dict(SUMMARY,private_actor='sensitive'),)]
        with self.assertRaises(RuntimeError): run(self.connect,apply=True)
        self.conn.commit.assert_not_called()

    def test_invalid_sweep_never_commits(self):
        self.conn.execute.return_value.fetchone.side_effect=[(ROLE,False,False,False),(SUMMARY,),(receipt(3),)]
        with self.assertRaises(RuntimeError): run(self.connect,apply=True,batch=2)
        self.conn.commit.assert_not_called()

if __name__=='__main__': unittest.main(verbosity=2)
