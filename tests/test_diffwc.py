import os
import re
import unittest

import diffwc

HERE = os.path.dirname(__file__)
SAMPLE = os.path.join(HERE, os.pardir, "examples", "sample.diffwc")


class SampleParseTest(unittest.TestCase):
    def setUp(self):
        with open(SAMPLE, encoding="utf-8") as fh:
            self.doc = diffwc.parse(fh.read())

    def test_single_file(self):
        self.assertEqual(len(self.doc.files), 1)

    def test_hunk_count(self):
        self.assertEqual(len(self.doc.files[0].hunks), 3)

    def test_metadata(self):
        self.assertEqual(self.doc.meta.get("title"), "Example — split price calculation")

    def test_hunk_tags_in_order(self):
        tags = [h.comment.tag for h in self.doc.files[0].hunks]
        self.assertEqual(tags, ["doc", "inline", "move"])

    def test_add_del_counts(self):
        f = self.doc.files[0]
        self.assertEqual((f.adds, f.dels), (6, 6))

    def test_path_strips_prefix(self):
        self.assertEqual(self.doc.files[0].path, "src/pricing.py")

    def test_validate_clean(self):
        self.assertEqual(diffwc.validate(self.doc), [])


class PlainDiffTest(unittest.TestCase):
    def test_plain_unified_diff_has_no_comments(self):
        text = "diff --git a/x.py b/x.py\n--- a/x.py\n+++ b/x.py\n@@ -1 +1 @@\n-a\n+b\n"
        doc = diffwc.parse(text)
        self.assertEqual(len(doc.files), 1)
        self.assertIsNone(doc.files[0].hunks[0].comment)
        self.assertEqual((doc.files[0].adds, doc.files[0].dels), (1, 1))


class CommentAttachmentTest(unittest.TestCase):
    def test_line_comment_attaches_to_next_line(self):
        text = (
            "diff --git a/x b/x\n--- a/x\n+++ b/x\n@@ -1,2 +1,2 @@\n"
            "#% [risk] changes behaviour\n-old\n+new\n ctx\n"
        )
        doc = diffwc.parse(text)
        rows = doc.files[0].hunks[0].rows
        self.assertEqual(rows[0].kind, "del")
        self.assertIsNotNone(rows[0].comment)
        self.assertEqual(rows[0].comment.tag, "risk")

    def test_unknown_tag_falls_back_to_note(self):
        text = "diff --git a/x b/x\n--- a/x\n+++ b/x\n#% [bogus] hi\n@@ -1 +1 @@\n-a\n+b\n"
        doc = diffwc.parse(text)
        self.assertEqual(doc.files[0].hunks[0].comment.tag, "note")


class VersionTest(unittest.TestCase):
    def test_changelog_latest_release_matches_package(self):
        with open(os.path.join(HERE, os.pardir, "CHANGELOG.md"), encoding="utf-8") as fh:
            latest = re.search(r"^## \[(\d+\.\d+\.\d+)\]", fh.read(), re.M).group(1)
        self.assertEqual(latest, diffwc.__version__)


if __name__ == "__main__":
    unittest.main()
