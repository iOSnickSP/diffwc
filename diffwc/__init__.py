#!/usr/bin/env python3
"""diffwc reference implementation: parse, validate, check, strip, render, stub.

No third-party dependencies. See SPEC.md for the format.
"""
import sys
import re
import argparse

__version__ = "0.5.0"
FORMAT_VERSION = 1  # the "v1" in "#!diffwc v1"; see SPEC.md

TAGS = {"merge", "move", "inline", "doc", "ws", "lint", "risk", "note", "suggest"}

HUNK_RE = re.compile(r"^@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@(.*)$")

RESET = "\033[0m"; DIM = "\033[2m"; BOLD = "\033[1m"
GRN = "\033[32m"; RED = "\033[31m"; CYN = "\033[36m"; YEL = "\033[33m"; BLU = "\033[34m"


class Comment:
    def __init__(self, tag, text):
        self.tag = tag
        self.text = text


class Row:
    def __init__(self, kind, text, old_n, new_n, comment=None):
        self.kind = kind      # add | del | ctx | meta
        self.text = text
        self.old_n = old_n
        self.new_n = new_n
        self.comment = comment


class Hunk:
    def __init__(self, header, section, comment):
        self.header = header
        self.section = section
        self.comment = comment
        self.rows = []
        self.old_len = self.new_len = None  # as declared by the header

    def lines(self, kind):
        return [r.text for r in self.rows if r.kind == kind]


class FileDiff:
    def __init__(self, header, comment):
        self.header = header
        self.comment = comment
        self.old = ""
        self.new = ""
        self.hunks = []
        self.adds = 0
        self.dels = 0

    @property
    def path(self):
        return re.sub(r"^[ab]/", "", self.new or self.old or self.header)


class Document:
    def __init__(self):
        self.meta = {}
        self.files = []
        self.dangling = None  # a trailing comment with nothing to attach to


def _mk_comment(buf):
    text = "\n".join(buf).strip()
    if not text:
        return None
    m = re.match(r"^\[([A-Za-z]+)\]\s*([\s\S]*)$", text)
    if m:
        tag = m.group(1).lower()
        if tag not in TAGS:
            tag = "note"
        return Comment(tag, m.group(2).strip())
    return Comment("note", text)


def parse(text):
    doc = Document()
    buf = []
    f = None
    h = None
    old_n = new_n = 0
    # Lines the current hunk still owes, per its header. While any remain, a
    # "--- x" line is a deleted "-- x", not a file header.
    old_left = new_left = 0

    def flush():
        c = _mk_comment(buf)
        buf.clear()
        return c

    def new_file(header):
        nonlocal f, h
        f = FileDiff(header, flush())
        h = None
        doc.files.append(f)

    for line in text.split("\n"):
        raw = line[:-1] if line.endswith("\r") else line
        if raw.startswith("#!diffwc"):
            continue
        if raw.startswith("#%"):
            t = raw[2:]
            if t.startswith(" "):
                t = t[1:]
            mm = re.match(r"^([A-Za-z][\w-]*):\s+(.*)$", t)
            if f is None and mm and not t.startswith("["):
                doc.meta[mm.group(1).lower()] = mm.group(2)
                continue
            buf.append(t)
            continue
        if raw.startswith("diff --git"):
            new_file(raw)
            continue
        if raw.startswith("@@"):
            m = HUNK_RE.match(raw)
            h = Hunk(raw, m.group(5).strip() if m else "", flush())
            old_n = new_n = old_left = new_left = 0
            if m:
                old_n, new_n = int(m.group(1)), int(m.group(3))
                old_left = h.old_len = int(m.group(2) or 1)
                new_left = h.new_len = int(m.group(4) or 1)
            if f is None:
                new_file("")
            f.hunks.append(h)
            continue
        if old_left <= 0 and new_left <= 0:
            if raw.startswith("--- "):
                if f is None or f.old or f.hunks:
                    new_file("")
                elif buf:
                    c = flush()
                    if f.comment and c:
                        f.comment.text += "\n" + c.text
                    else:
                        f.comment = f.comment or c
                f.old = raw[4:]
                h = None
                continue
            if raw.startswith("+++ ") and h is None:
                if f:
                    f.new = raw[4:]
                continue
            if raw == "-- ":  # mail signature closing a format-patch file
                h = None
                continue
        if h is None:
            continue
        first = raw[:1]
        if first == "\\":
            h.rows.append(Row("meta", raw, None, None))
            continue
        if first not in ("+", "-", " ") and not (raw == "" and old_left > 0 and new_left > 0):
            if raw:
                h = None  # prose after the hunk, e.g. the next mail in a series
            continue
        txt = line[1:]
        lc = flush()
        if first == "+":
            h.rows.append(Row("add", txt, None, new_n, lc)); new_n += 1; new_left -= 1; f.adds += 1
        elif first == "-":
            h.rows.append(Row("del", txt, old_n, None, lc)); old_n += 1; old_left -= 1; f.dels += 1
        else:
            h.rows.append(Row("ctx", txt, old_n, new_n, lc))
            old_n += 1; new_n += 1; old_left -= 1; new_left -= 1
    doc.dangling = flush()
    return doc


def validate(doc):
    """Structural errors: is this a well-formed diff with attached comments?"""
    errs = []
    if not doc.files:
        errs.append("no files found (not a diff?)")
    for f in doc.files:
        for h in f.hunks:
            where = "%s %s" % (f.path, h.header)
            if h.old_len is None:
                errs.append("%s: unsupported hunk header" % where)
                continue
            ctx = len(h.lines("ctx"))
            got = (ctx + len(h.lines("del")), ctx + len(h.lines("add")))
            if got != (h.old_len, h.new_len):
                errs.append("%s: header declares %d old / %d new lines, body has %d / %d"
                            % ((where, h.old_len, h.new_len) + got))
    if doc.dangling:
        errs.append("comment at end of file attaches to nothing: %s" % doc.dangling.text)
    return errs


def strip(data):
    """Drop every diffwc line from ``data`` (bytes), leaving the plain diff."""
    return b"\n".join(ln for ln in data.split(b"\n")
                      if not ln.startswith((b"#%", b"#!diffwc")))


class Finding:
    """One result of ``check``. status: error | failed | verified | review"""
    def __init__(self, status, where, text):
        self.status = status
        self.where = where
        self.text = text


def _solid(lines):
    return [ln.rstrip() for ln in lines if ln.strip()]


def _runs(hunk, kind):
    """Non-blank lines of ``kind``, split wherever another kind interrupts."""
    runs, cur = [], []
    for r in hunk.rows:
        if r.kind == kind:
            cur.append(r.text)
        elif cur and r.kind != "meta":
            runs.append(cur); cur = []
    runs.append(cur)
    return [run for run in map(_solid, runs) if run]


def _count(blocks, run):
    n = len(run)
    return sum(b[i:i + n] == run for b in blocks for i in range(len(b) - n + 1))


def _move_problem(doc, hunk):
    """Every added run must be deleted verbatim elsewhere in the diff, and vice versa."""
    body = {k: [_solid(h.lines(k)) for f in doc.files for h in f.hunks] for k in ("add", "del")}
    for kind, other, verb in (("add", "del", "deleted"), ("del", "add", "added")):
        for run in _runs(hunk, kind):
            found = _count(body[other], run)
            if not found:
                return "not a pure move: block starting %r is not %s verbatim in this diff" % (
                    run[0].strip(), verb)
            if found < _count(body[kind], run):
                return "not a pure move: block starting %r is %s fewer times than it is %s" % (
                    run[0].strip(), verb, "added" if kind == "add" else "deleted")
    return None


def _ws_problem(hunk):
    old, new = ("".join("".join(hunk.lines(k)).split()) for k in ("del", "add"))
    return None if old == new else "not whitespace-only: visible characters differ"


def check(doc):
    """Structure, coverage, and the claims a machine can settle.

    ``move`` and ``ws`` are verified against the diff. Any other rationale is
    returned as ``review``: a claim that a reader still has to judge.
    """
    out = [Finding("error", "", e) for e in validate(doc)]
    for f in doc.files:
        if not f.hunks and not f.comment:
            out.append(Finding("error", f.path, "no rationale"))
        if f.comment and f.comment.text.startswith("TODO"):
            out.append(Finding("error", f.path, "unfilled stub"))
        for h in f.hunks:
            where = "%s:%s" % (f.path, h.rows[0].new_n or h.rows[0].old_n if h.rows else "?")
            comments = [c for c in [h.comment] + [r.comment for r in h.rows] if c]
            rationale = [c for c in comments if c.tag != "suggest"]
            if not rationale:
                out.append(Finding("error", where, "no rationale"))
            for c in comments:
                if c.text.startswith("TODO"):
                    out.append(Finding("error", where, "unfilled stub"))
                    continue
                claim = "[%s] %s" % (c.tag, " ".join(c.text.split()))
                if c is h.comment and c.tag in ("move", "ws"):
                    problem = _move_problem(doc, h) if c.tag == "move" else _ws_problem(h)
                    if problem:
                        out.append(Finding("failed", where, "%s -- %s" % (claim, problem)))
                    else:
                        out.append(Finding("verified", where, claim))
                else:
                    out.append(Finding("review", where, claim))
    return out


def _wrap(s, width):
    out, cur = [], ""
    for w in s.split():
        if len(cur) + len(w) + 1 > width:
            out.append(cur); cur = w
        else:
            cur = (cur + " " + w).strip()
    if cur:
        out.append(cur)
    return out or [""]


def render_ansi(doc, color=True):
    def c(code, s):
        return (code + s + RESET) if color else s
    tagcol = {"merge": YEL, "move": BLU, "inline": GRN, "risk": RED,
              "suggest": CYN, "doc": DIM, "ws": DIM, "lint": DIM, "note": DIM}
    out = []
    if "title" in doc.meta:
        out.append(c(BOLD, doc.meta["title"]))
    for k in ("commit", "author", "summary"):
        if k in doc.meta:
            out.append(c(DIM, k + ": ") + doc.meta[k])
    if doc.meta:
        out.append("")
    for f in doc.files:
        out.append(c(BOLD + CYN, "\u2500\u2500 " + f.path + "  ")
                   + c(GRN, "+%d" % f.adds) + " " + c(RED, "-%d" % f.dels))
        if f.comment:
            out.append(c(BLU, "  \u2503 [%s] " % f.comment.tag) + f.comment.text)
        for h in f.hunks:
            out.append(c(CYN, h.header))
            if h.comment:
                col = tagcol.get(h.comment.tag, DIM)
                for i, ln in enumerate(_wrap(h.comment.text, 74)):
                    pre = c(col, "  \u258e [%s] " % h.comment.tag) if i == 0 else "  \u258e        "
                    out.append(pre + ln)
            for r in h.rows:
                if r.kind == "meta":
                    out.append(c(DIM, r.text)); continue
                gutter = c(DIM, "%4s %4s " % (r.old_n or "", r.new_n or ""))
                if r.kind == "add":
                    out.append(gutter + c(GRN, "+ " + r.text))
                elif r.kind == "del":
                    out.append(gutter + c(RED, "- " + r.text))
                else:
                    out.append(gutter + "  " + r.text)
                if r.comment:
                    out.append(c(BLU, "           \u2517 [%s] " % r.comment.tag) + r.comment.text)
        out.append("")
    return "\n".join(out)


def stub(diff_text):
    out = ["#!diffwc v%d" % FORMAT_VERSION]
    for raw in diff_text.split("\n"):
        if raw.startswith("diff --git"):
            out.append("#% [note] TODO: what this file change is for")
        if raw.startswith("@@"):
            out.append("#% [note] TODO: why this hunk, why it is safe")
        out.append(raw)
    return "\n".join(out)


def _read(path):
    if path == "-":
        return sys.stdin.buffer.read()
    with open(path, "rb") as fh:
        return fh.read()


def _run_check(data, against):
    findings = check(parse(data.decode("utf-8", "replace")))
    if against is not None and strip(data).strip(b"\r\n") != against.strip(b"\r\n"):
        findings.insert(0, Finding("error", "", "the diff differs from --against"))
    labels = {"error": "ERROR   ", "failed": "FAILED  ", "verified": "verified", "review": "review  "}
    for status in ("error", "failed", "review", "verified"):
        for x in findings:
            if x.status == status:
                print("  ".join(p for p in (labels[status], x.where, x.text) if p))
    n = {k: sum(x.status == k for x in findings) for k in labels}
    bad = n["error"] + n["failed"]
    print("%s: %d error(s), %d false claim(s), %d verified, %d for the reviewer"
          % ("FAIL" if bad else "PASS", n["error"], n["failed"], n["verified"], n["review"]))
    return 1 if bad else 0


def main(argv=None):
    ap = argparse.ArgumentParser(prog="diffwc", description="diff-with-comments tool")
    ap.add_argument("--version", action="version",
                    version="diffwc %s (format v%d)" % (__version__, FORMAT_VERSION))
    sub = ap.add_subparsers(dest="cmd", required=True)
    pv = sub.add_parser("view", help="render to the terminal")
    pv.add_argument("file")
    pv.add_argument("--no-color", action="store_true")
    pw = sub.add_parser("validate", help="check a .diffwc / .diff")
    pw.add_argument("file")
    pc = sub.add_parser("check", help="verify coverage and machine-checkable claims")
    pc.add_argument("file")
    pc.add_argument("--against", metavar="DIFF",
                    help="also require the diff to match this one ('-' for stdin)")
    px = sub.add_parser("strip", help="print the plain diff, ready for git apply")
    px.add_argument("file", nargs="?", default="-")
    ps = sub.add_parser("stub", help="turn a .diff into a .diffwc skeleton")
    ps.add_argument("file", nargs="?", default="-")
    a = ap.parse_args(argv)

    if a.cmd == "stub":
        sys.stdout.buffer.write(stub(_read(a.file).decode("utf-8", "surrogateescape"))
                                .encode("utf-8", "surrogateescape"))
        return 0
    if a.cmd == "strip":
        sys.stdout.buffer.write(strip(_read(a.file)))
        return 0
    if a.cmd == "check":
        if a.file == a.against == "-":
            ap.error("only one of file and --against can be stdin")
        return _run_check(_read(a.file), None if a.against is None else _read(a.against))

    doc = parse(_read(a.file).decode("utf-8", "replace"))
    if a.cmd == "validate":
        errs = validate(doc)
        if errs:
            print("INVALID")
            for e in errs:
                print("  -", e)
            return 1
        print("OK: %d file(s), %d hunk(s)"
              % (len(doc.files), sum(len(f.hunks) for f in doc.files)))
        return 0
    if a.cmd == "view":
        print(render_ansi(doc, color=not a.no_color))
        return 0
    return 0


if __name__ == "__main__":
    sys.exit(main())
