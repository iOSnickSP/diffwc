import sublime
import sublime_plugin
import re
import html as _html

TAGCOL = {
    "merge": "#e3b341", "move": "#6ea8ff", "inline": "#7ee787",
    "doc": "#d2a8ff", "ws": "#9aa4af", "lint": "#9aa4af",
    "risk": "#ff7b72", "note": "#9aa4af",
    "suggest": "#66cc8c",
}

_phantoms = {}
_state = {}


def is_diffwc(view):
    if view.match_selector(0, "source.diffwc"):
        return True
    name = view.file_name() or ""
    return name.endswith(".diffwc")


def comment_blocks(view):
    groups = []
    cur = []
    meta_zone = True
    for region in view.lines(sublime.Region(0, view.size())):
        s = view.substr(region)
        if s.startswith("diff ") or s.startswith("--- "):
            meta_zone = False
        if s.startswith("#%"):
            t = s[2:].lstrip()
            if meta_zone and re.match(r"^[A-Za-z][\w-]*:\s+", t) and not t.startswith("["):
                continue
            cur.append((region, t))
        elif cur:
            groups.append(cur)
            cur = []
    if cur:
        groups.append(cur)

    out = []
    for group in groups:
        joined = " ".join(t for _, t in group).strip()
        m = re.match(r"^\[([A-Za-z]+)\]\s*(.*)$", joined)
        if m:
            tag = m.group(1).lower()
            body = m.group(2)
            if tag not in TAGCOL:
                tag = "note"
        else:
            tag, body = "note", joined
        begin = group[0][0].begin()
        after = view.full_line(group[-1][0]).end()
        out.append({"region": sublime.Region(begin, after),
                    "after": after, "tag": tag, "text": body})
    return out


def card_html(tag, text):
    col = TAGCOL.get(tag, "#9aa4af")
    return (
        '<body id="diffwc">'
        '<style>'
        'div.card{background-color:#13263b;padding:3px 8px;margin:1px 0;'
        'border-radius:4px;border-left:3px solid %s;}'
        'span.tag{color:%s;font-weight:bold;}'
        'span.txt{color:#dcebfb;}'
        '</style>'
        '<div class="card"><span class="tag">[%s]</span> <span class="txt">%s</span></div>'
        '</body>'
    ) % (col, col, tag, _html.escape(text))


def render_cards(view):
    ps = _phantoms.get(view.id())
    if ps is None:
        ps = sublime.PhantomSet(view, "diffwc_cards")
        _phantoms[view.id()] = ps
    phs = []
    regions = []
    for b in comment_blocks(view):
        phs.append(sublime.Phantom(sublime.Region(b["after"]),
                                   card_html(b["tag"], b["text"]),
                                   sublime.LAYOUT_BLOCK))
        regions.append(b["region"])
    ps.update(phs)
    for r in regions:
        view.fold(r)


def clear_cards(view):
    ps = _phantoms.get(view.id())
    if ps:
        ps.update([])
    view.unfold(sublime.Region(0, view.size()))


class DiffwcToggleCardsCommand(sublime_plugin.TextCommand):
    def run(self, edit):
        vid = self.view.id()
        if _state.get(vid):
            _state[vid] = False
            clear_cards(self.view)
            sublime.status_message("diffwc: cards off")
        else:
            _state[vid] = True
            render_cards(self.view)
            sublime.status_message("diffwc: cards on")


class DiffwcFoldMovesCommand(sublime_plugin.TextCommand):
    def run(self, edit):
        view = self.view
        lines = view.lines(sublime.Region(0, view.size()))
        total = len(lines)
        index_of = {lines[i].begin(): i for i in range(total)}
        folded = 0
        for b in comment_blocks(view):
            if b["tag"] != "move":
                continue
            idx = index_of.get(b["after"])
            if idx is None or not view.substr(lines[idx]).startswith("@@"):
                continue
            j = idx + 1
            while j < total:
                s = view.substr(lines[j])
                if s.startswith("@@") or s.startswith("diff ") or s.startswith("#%"):
                    break
                j += 1
            view.fold(sublime.Region(lines[idx].end(), lines[j - 1].end()))
            folded += 1
        sublime.status_message("diffwc: folded %d move hunk(s)" % folded)


class DiffwcUnfoldAllCommand(sublime_plugin.TextCommand):
    def run(self, edit):
        self.view.unfold(sublime.Region(0, self.view.size()))
        _state[self.view.id()] = False
        ps = _phantoms.get(self.view.id())
        if ps:
            ps.update([])
        sublime.status_message("diffwc: unfolded")
