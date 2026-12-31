import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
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
        self.assertEqual((f.adds, f.dels), (8, 12))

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


def _doc(*hunks):
    head = "diff --git a/x b/x\n--- a/x\n+++ b/x\n"
    return diffwc.parse(head + "".join(hunks))


def _statuses(doc):
    return [x.status for x in diffwc.check(doc)]


class ParserEdgeTest(unittest.TestCase):
    def test_deleted_double_dash_line_is_content(self):
        f = _doc("@@ -1,2 +1 @@\n--- old note\n select 1;\n").files[0]
        self.assertEqual((f.path, f.dels), ("x", 1))
        self.assertEqual(f.hunks[0].rows[0].text, "-- old note")

    def test_plain_multi_file_diff(self):
        one = "--- a/%s\n+++ b/%s\n@@ -1 +1 @@\n-a\n+b\n"
        doc = diffwc.parse(one % ("p", "p") + "#% [note] second\n" + one % ("q", "q"))
        self.assertEqual([f.path for f in doc.files], ["p", "q"])
        self.assertEqual(doc.files[1].comment.text, "second")

    def test_format_patch_signature_is_ignored(self):
        self.assertEqual(diffwc.validate(_doc("@@ -1 +1 @@\n-a\n+b\n-- \n2.50.1\n\n")), [])

    def test_wrong_hunk_counts_are_invalid(self):
        self.assertTrue(diffwc.validate(_doc("@@ -1,5 +1 @@\n-a\n+b\n")))
        self.assertTrue(diffwc.validate(_doc("@@ -1 +1 @@\n-a\n+b\n+c\n")))

    def test_dangling_comment_is_invalid(self):
        self.assertTrue(diffwc.validate(_doc("@@ -1 +1 @@\n-a\n+b\n#% lost\n")))


class CheckTest(unittest.TestCase):
    ADD = "@@ -1 +1,3 @@\n z\n+def f():\n+    return 1\n"
    DEL = "#% [note] old place\n@@ -9,3 +11 @@\n-def f():\n-    return 1\n y\n"

    def test_missing_and_unfilled_rationale(self):
        self.assertEqual(_statuses(_doc("@@ -1 +1 @@\n-a\n+b\n")), ["error"])
        stub = diffwc.stub("diff --git a/x b/x\n--- a/x\n+++ b/x\n@@ -1 +1 @@\n-a\n+b\n")
        self.assertEqual(_statuses(diffwc.parse(stub)), ["error", "error"])

    def test_suggest_is_not_a_rationale(self):
        doc = _doc("#% [suggest] use c\n@@ -1 +1 @@\n-a\n+b\n")
        self.assertEqual(_statuses(doc), ["error", "review"])

    def test_true_move(self):
        doc = _doc("#% [move] f\n" + self.ADD, self.DEL)
        self.assertEqual(_statuses(doc), ["verified", "review"])

    def test_false_moves(self):
        edited = self.ADD.replace("return 1", "return 2")
        self.assertEqual(_statuses(_doc("#% [move] f\n" + edited, self.DEL))[0], "failed")
        swapped = "@@ -1 +1,3 @@\n z\n+    return 1\n+def f():\n"
        self.assertEqual(_statuses(_doc("#% [move] f\n" + swapped, self.DEL))[0], "failed")
        twice = _doc("#% [move] f\n" + self.ADD, "#% [move] f\n" + self.ADD, self.DEL)
        self.assertEqual(_statuses(twice)[:2], ["failed", "failed"])

    def test_whitespace_claim(self):
        hunk = "#%% [ws] reindent\n@@ -1 +1 @@\n-a = 1\n+  a = %s\n"
        self.assertEqual(_statuses(_doc(hunk % 1)), ["verified"])
        self.assertEqual(_statuses(_doc(hunk % 2)), ["failed"])


class CommandLineTest(unittest.TestCase):
    def run_cli(self, *args, **kw):
        return subprocess.run([sys.executable, "-m", "diffwc"] + list(args),
                              cwd=os.path.join(HERE, os.pardir),
                              stdout=subprocess.PIPE, stderr=subprocess.PIPE, **kw)

    def test_check_against_detects_an_altered_diff(self):
        plain = self.run_cli("strip", SAMPLE).stdout
        ok = self.run_cli("check", SAMPLE, "--against", "-", input=plain)
        self.assertEqual(ok.returncode, 0, ok.stdout)
        bad = self.run_cli("check", SAMPLE, "--against", "-", input=plain.replace(b"min", b"max"))
        self.assertEqual(bad.returncode, 1)

    @unittest.skipUnless(shutil.which("git"), "needs git")
    def test_stripped_diff_applies_with_git(self):
        old, new = b"a\r\n-- b\nc\xff\n", b"a\r\n++ b\nd\n"
        with tempfile.TemporaryDirectory() as tmp:
            def git(*args, **kw):
                return subprocess.run(("git",) + args, cwd=tmp, check=True,
                                      stdout=subprocess.PIPE, **kw).stdout
            path = os.path.join(tmp, "f")
            git("init", "-q")
            git("config", "core.autocrlf", "false")
            with open(path, "wb") as fh:
                fh.write(old)
            git("add", "f")
            with open(path, "wb") as fh:
                fh.write(new)
            diff = git("diff", "--no-ext-diff", "--no-color")
            stubbed = self.run_cli("stub", input=diff).stdout
            self.assertIn(b"#% [note] TODO", stubbed)
            stripped = self.run_cli("strip", input=stubbed).stdout
            self.assertEqual(stripped, diff)
            git("checkout", "-q", "f")
            git("apply", "-", input=stripped)
            with open(path, "rb") as fh:
                self.assertEqual(fh.read(), new)


class VersionTest(unittest.TestCase):
    def test_changelog_latest_release_matches_package(self):
        with open(os.path.join(HERE, os.pardir, "CHANGELOG.md"), encoding="utf-8") as fh:
            latest = re.search(r"^## \[(\d+\.\d+\.\d+)\]", fh.read(), re.M).group(1)
        self.assertEqual(latest, diffwc.__version__)

    def test_claude_plugin_matches_package(self):
        path = os.path.join(HERE, os.pardir, ".claude-plugin", "plugin.json")
        with open(path, encoding="utf-8") as fh:
            self.assertEqual(json.load(fh)["version"], diffwc.__version__)


if __name__ == "__main__":
    unittest.main()
