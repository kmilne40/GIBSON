from __future__ import annotations

import re
import sqlite3
import threading
from pathlib import Path
from typing import Any

# This project has accumulated ~190 markdown docs (root + docs/) with no way
# to browse or search them short of grepping the repo by hand. DOCS_INDEX.md
# already hand-categorizes most of them -- this reuses that categorization
# rather than inventing a second taxonomy, and falls back to an
# "Uncategorized" bucket for anything DOCS_INDEX.md hasn't caught up with
# yet (new docs land there until someone adds a DOCS_INDEX.md row for them).

FALLBACK_CATEGORY = "Uncategorized"

# Private-use-area sentinels around a search snippet's matched terms --
# guaranteed not to occur in real document text, so callers can safely
# html-escape a whole snippet first and only then swap these two
# characters for <mark>/</mark>, instead of having to parse real markup
# out of FTS5's snippet() output.
SNIPPET_OPEN = "\ue000"
SNIPPET_CLOSE = "\ue001"

_CATEGORY_HEADING = re.compile(r"^##\s+(.*\S)\s*$")
_INDEX_ROW = re.compile(r"^\|\s*\[([^\]]+)\]\(([^)]+)\)\s*\|\s*(.*?)\s*\|\s*$")
_HEADING_LINE = re.compile(r"^#{1,2}\s+(.*\S)\s*$")


def _parse_docs_index(index_path: Path) -> dict[str, str]:
    """Maps a doc's repo-relative path to the DOCS_INDEX.md category it's listed under."""
    category_for_path: dict[str, str] = {}
    if not index_path.exists():
        return category_for_path
    current = FALLBACK_CATEGORY
    for line in index_path.read_text(encoding="utf-8", errors="ignore").splitlines():
        heading = _CATEGORY_HEADING.match(line)
        if heading:
            current = heading.group(1)
            continue
        row = _INDEX_ROW.match(line)
        if row and row.group(2) != "Description":
            category_for_path[row.group(2)] = current
    return category_for_path


def _discover_md_files(root: Path) -> list[Path]:
    # DOCS_INDEX.md is the index itself, not a doc to browse -- excluded.
    files = [p for p in root.glob("*.md") if p.name != "DOCS_INDEX.md"]
    docs_dir = root / "docs"
    if docs_dir.is_dir():
        files.extend(docs_dir.rglob("*.md"))
    return files


def _title_for(body: str, fallback: str) -> str:
    for line in body.splitlines():
        m = _HEADING_LINE.match(line)
        if m:
            return m.group(1)
    return fallback


class DocsLibrary:
    """In-memory, search-indexed view of this repo's own markdown docs.

    Built once from the files on disk at startup; `path` values only ever
    come from that fixed, pre-walked set, so looking a path up later (to
    serve its content) can never escape the repo or read an arbitrary file
    -- there's no second filesystem read driven by request input.
    """

    def __init__(self, docs: list[dict[str, Any]]):
        self._docs: dict[str, dict[str, Any]] = {d["path"]: d for d in docs}
        self._lock = threading.Lock()
        self._conn = sqlite3.connect(":memory:", check_same_thread=False)
        self._conn.execute(
            "CREATE VIRTUAL TABLE docs USING fts5(path UNINDEXED, title, category UNINDEXED, body)"
        )
        with self._conn:
            self._conn.executemany(
                "INSERT INTO docs (path, title, category, body) VALUES (?, ?, ?, ?)",
                [(d["path"], d["title"], d["category"], d["body"]) for d in docs],
            )

    def categories(self) -> dict[str, list[dict[str, Any]]]:
        by_cat: dict[str, list[dict[str, Any]]] = {}
        for d in sorted(self._docs.values(), key=lambda d: (d["category"].lower(), d["title"].lower())):
            by_cat.setdefault(d["category"], []).append(d)
        return by_cat

    def get(self, path: str) -> dict[str, Any] | None:
        return self._docs.get(path)

    def search(self, query: str, limit: int = 40) -> list[dict[str, Any]]:
        # Extracting plain word tokens (rather than passing the raw query
        # straight into MATCH) sidesteps FTS5 query-syntax errors and
        # injection on arbitrary user input -- punctuation just drops out.
        tokens = re.findall(r"\w+", query.strip())[:12]
        if not tokens:
            return []
        match_expr = " OR ".join(f'"{t}"*' for t in tokens)
        with self._lock:
            try:
                rows = self._conn.execute(
                    "SELECT path, title, category, "
                    "snippet(docs, 3, ?, ?, '\u2026', 24) "
                    "FROM docs WHERE docs MATCH ? ORDER BY rank LIMIT ?",
                    (SNIPPET_OPEN, SNIPPET_CLOSE, match_expr, limit),
                ).fetchall()
            except sqlite3.OperationalError:
                return []
        return [{"path": p, "title": t, "category": c, "snippet": s} for p, t, c, s in rows]


# Vendored verbatim: snarkdown v2.0.0 (https://github.com/developit/snarkdown),
# MIT License, Jason Miller. A ~2KB markdown-to-HTML renderer, run client-side
# so the backend here only ever has to hand over raw markdown text, not grow
# its own markdown-to-HTML conversion. The docs it renders are this repo's
# own, authored by the project's own maintainers, not user/network input --
# the same trust level the rest of this dashboard already extends to its own
# simulation state, so snarkdown's raw-HTML passthrough isn't a new XSS
# surface here the way it would be for arbitrary third-party markdown.
SNARKDOWN_JS = r"""!function(e,n){"object"==typeof exports&&"undefined"!=typeof module?module.exports=n():"function"==typeof define&&define.amd?define(n):(e=e||self).snarkdown=n()}(this,function(){var e={"":["<em>","</em>"],_:["<strong>","</strong>"],"*":["<strong>","</strong>"],"~":["<s>","</s>"],"\n":["<br />"]," ":["<br />"],"-":["<hr />"]};function n(e){return e.replace(RegExp("^"+(e.match(/^(\t| )+/)||"")[0],"gm"),"")}function r(e){return(e+"").replace(/"/g,"&quot;").replace(/</g,"&lt;").replace(/>/g,"&gt;")}return function t(o,a){var c,s,l,g,u,p=/((?:^|\n+)(?:\n---+|\* \*(?: \*)+)\n)|(?:^``` *(\w*)\n([\s\S]*?)\n```$)|((?:(?:^|\n+)(?:\t|  {2,}).+)+\n*)|((?:(?:^|\n)([>*+-]|\d+\.)\s+.*)+)|(?:!\[([^\]]*?)\]\(([^)]+?)\))|(\[)|(\](?:\(([^)]+?)\))?)|(?:(?:^|\n+)([^\s].*)\n(-{3,}|={3,})(?:\n+|$))|(?:(?:^|\n+)(#{1,6})\s*(.+)(?:\n+|$))|(?:`([^`].*?)`)|(  \n\n*|\n{2,}|__|\*\*|[_*]|~~)/gm,f=[],i="",d=a||{},m=0;function h(n){var r=e[n[1]||""],t=f[f.length-1]==n;return r?r[1]?(t?f.pop():f.push(n),r[0|t]):r[0]:n}function $(){for(var e="";f.length;)e+=h(f[f.length-1]);return e}for(o=o.replace(/^\[(.+?)\]:\s*(.+)$/gm,function(e,n,r){return d[n.toLowerCase()]=r,""}).replace(/^\n+|\n+$/g,"");l=p.exec(o);)s=o.substring(m,l.index),m=p.lastIndex,c=l[0],s.match(/[^\\](\\\\)*\\$/)||((u=l[3]||l[4])?c='<pre class="code '+(l[4]?"poetry":l[2].toLowerCase())+'"><code'+(l[2]?' class="language-'+l[2].toLowerCase()+'"':"")+">"+n(r(u).replace(/^\n+|\n+$/g,""))+"</code></pre>":(u=l[6])?(u.match(/\./)&&(l[5]=l[5].replace(/^\d+/gm,"")),g=t(n(l[5].replace(/^\s*[>*+.-]/gm,""))),">"==u?u="blockquote":(u=u.match(/\./)?"ol":"ul",g=g.replace(/^(.*)(\n|$)/gm,"<li>$1</li>")),c="<"+u+">"+g+"</"+u+">"):l[8]?c='<img src="'+r(l[8])+'" alt="'+r(l[7])+'">':l[10]?(i=i.replace("<a>",'<a href="'+r(l[11]||d[s.toLowerCase()])+'">'),c=$()+"</a>"):l[9]?c="<a>":l[12]||l[14]?c="<"+(u="h"+(l[14]?l[14].length:l[13]>"="?1:2))+">"+t(l[12]||l[15],d)+"</"+u+">":l[16]?c="<code>"+r(l[16])+"</code>":(l[17]||l[1])&&(c=h(l[17]||"--"))),i+=s,i+=c;return(i+o.substring(m)+$()).replace(/^\n+|\n+$/g,"")}});"""


def build_library(repo_root: Path) -> DocsLibrary:
    category_for_path = _parse_docs_index(repo_root / "DOCS_INDEX.md")
    docs: list[dict[str, Any]] = []
    for file_path in _discover_md_files(repo_root):
        rel = file_path.relative_to(repo_root).as_posix()
        try:
            body = file_path.read_text(encoding="utf-8", errors="ignore")
        except OSError:
            continue
        docs.append({
            "path": rel,
            "title": _title_for(body, rel),
            "category": category_for_path.get(rel, FALLBACK_CATEGORY),
            "body": body,
        })
    return DocsLibrary(docs)
