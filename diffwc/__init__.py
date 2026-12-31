#!/usr/bin/env python3
"""diffwc reference implementation: parse, validate, render, stub.

No third-party dependencies. See SPEC.md for the format.
"""
import sys
import re
import argparse

__version__ = "0.2.0"
FORMAT_VERSION = 1  # the "v1" in "#!diffwc v1"; see SPEC.md

TAGS = {"merge", "move", "inline", "doc", "ws", "lint", "risk", "note"}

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

    def flush():
        c = _mk_comment(buf)
        buf.clear()
        return c

    for raw in text.split("\n"):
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
            f = FileDiff(raw, flush())
            doc.files.append(f)
            h = None
            continue
        if raw.startswith("--- "):
            if f is None:
                f = FileDiff("", flush())
                doc.files.append(f)
            f.old = raw[4:]
            continue
        if raw.startswith("+++ "):
            if f:
                f.new = raw[4:]
            continue
        if re.match(r"^(index |old mode|new mode|similarity|dissimilarity|"
                    r"rename |copy |new file|deleted file|Binary )", raw):
            continue
        if raw.startswith("@@"):
            c = flush()
            m = re.match(r"^@@+\s*-(\d+)(?:,\d+)?\s+\+(\d+)(?:,\d+)?\s*@@+(.*)$", raw)
            old_n = int(m.group(1)) if m else 0
            new_n = int(m.group(2)) if m else 0
            h = Hunk(raw, (m.group(3).strip() if m else ""), c)
            if f:
                f.hunks.append(h)
            continue
        if h is not None:
            first = raw[:1]
            if first == "+":
                kind, txt = "add", raw[1:]
            elif first == "-":
                kind, txt = "del", raw[1:]
            elif first == "\\":
                h.rows.append(Row("meta", raw, None, None))
                continue
            else:
                kind, txt = "ctx", (raw[1:] if first == " " else raw)
            lc = None
            if buf:
                lc = _mk_comment(buf)
                buf.clear()
            if kind == "add":
                h.rows.append(Row(kind, txt, None, new_n, lc)); new_n += 1; f.adds += 1
            elif kind == "del":
                h.rows.append(Row(kind, txt, old_n, None, lc)); old_n += 1; f.dels += 1
            else:
                h.rows.append(Row(kind, txt, old_n, new_n, lc)); old_n += 1; new_n += 1
    return doc


def validate(doc):
    errs = []
    if not doc.files:
        errs.append("no files found (not a diff?)")
    for f in doc.files:
        if not f.hunks and not f.comment:
            errs.append("file %s: no hunks" % f.path)
    return errs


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
              "doc": DIM, "ws": DIM, "lint": DIM, "note": DIM}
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
    ps = sub.add_parser("stub", help="turn a .diff into a .diffwc skeleton")
    ps.add_argument("file", nargs="?", default="-")
    a = ap.parse_args(argv)

    if a.cmd == "stub":
        data = sys.stdin.read() if a.file == "-" else open(a.file, encoding="utf-8").read()
        sys.stdout.write(stub(data))
        return 0

    text = open(a.file, encoding="utf-8").read()
    doc = parse(text)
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
