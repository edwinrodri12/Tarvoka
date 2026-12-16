"""Regression for psql invocation; actual database races are separate QA."""
import subprocess
import unittest
from unittest.mock import patch
from test_online_match_race import psql


class PsqlHarnessTests(unittest.TestCase):
    def test_stream_multi_statement_transaction(self):
        sql = "SET ROLE service_role; BEGIN; SELECT 'accepted'; SELECT pg_sleep(0.1); COMMIT;"
        with patch('test_online_match_race.subprocess.run', return_value=subprocess.CompletedProcess([], 0, 'accepted\n\n', '')) as run:
            self.assertEqual(psql(sql), ['accepted'])
        command = run.call_args.args[0]
        self.assertEqual(command[-2:], ['-f', '-'])
        self.assertNotIn('-c', command)
        self.assertEqual(run.call_args.kwargs['input'], sql)
        self.assertTrue(run.call_args.kwargs['check'])

    def test_preserve_multiple_rows(self):
        with patch('test_online_match_race.subprocess.run', return_value=subprocess.CompletedProcess([], 0, 'accepted\n\nstale_revision\n', '')):
            self.assertEqual(psql('SELECT 1; SELECT 2;'), ['accepted', 'stale_revision'])

    def test_propagate_database_error(self):
        with patch('test_online_match_race.subprocess.run', side_effect=subprocess.CalledProcessError(3, ['psql'])):
            with self.assertRaises(subprocess.CalledProcessError):
                psql('invalid sql')


if __name__ == '__main__':
    unittest.main(verbosity=2)
