import unittest
from check_sql_delimiters import issues


class DelimiterTests(unittest.TestCase):
    def test_detect_regression(self):
        self.assertEqual(issues('RETURNS jsonb LANGUAGE sql AS $\nSELECT 1;\n$;'),[1,3])

    def test_matching_and_tagged_bodies(self):
        self.assertEqual(issues('AS $$\nSELECT 1;\n$$;\nDO $tag$\nBEGIN NULL; END;\n$tag$;'),[])

    def test_unclosed_or_wrong_tag(self):
        self.assertEqual(issues('AS $$\nSELECT 1;'),[1])
        self.assertEqual(issues('AS $tag$\nSELECT 1;\n$$;'),[1,3])

    def test_comments_and_regex_anchors(self):
        self.assertEqual(issues("-- AS $\nAS $$\nSELECT '^[a-z]+$';\n$$;"),[])


if __name__ == '__main__': unittest.main(verbosity=2)
