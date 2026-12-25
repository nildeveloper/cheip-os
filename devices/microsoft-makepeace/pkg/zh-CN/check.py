#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Check the zh overlay before changing an isolated build tree."""
from collections import Counter
from pathlib import Path
import re
import sys
import polib
from fontTools.ttLib import TTFont

here = Path(__file__).resolve().parent
def require(test, detail):
    if not test:
        raise SystemExit(str(detail))

pot = polib.pofile(sys.argv[1])
po = polib.pofile(str(here / "cheip-shell.po"))
keys = lambda entries: {(e.msgctxt, e.msgid) for e in entries}
require(len(po) == len(keys(po)), "duplicate keys")
require(keys(pot) <= keys(po), "translation template changed")
require(len(pot) == 1263 and po.metadata.get("Language") == "zh", "unexpected template or language")
require(not po.fuzzy_entries() and not po.untranslated_entries(), "missing translations")
cmap = TTFont(sys.argv[2]).getBestCmap()
glyphs = set()
for entry in po:
    a, b = entry.msgid, entry.msgstr
    pattern = r"%[1-9][0-9]*|\{[^{}]*\}|\n"
    require(Counter(re.findall(pattern, a)) == Counter(re.findall(pattern, b)), a)
    require(re.match(" *",a)[0] == re.match(" *",b)[0] and re.search(" *$",a)[0] == re.search(" *$",b)[0], a)
    glyphs.update(b)
prev = ""
count = 0
for row in Path(sys.argv[3]).read_text().splitlines():
    key, *words = row.split()
    require(prev < key and re.fullmatch("[a-z]{1,24}",key) and words, key)
    require(len(words) == len(set(words)), key)
    prev = key
    for word in words:
        require(re.fullmatch("[一-鿿]{1,5}",word), word)
        glyphs.update(word)
        count += 1
missing = sorted(c for c in glyphs if ord(c) >= 32 and ord(c) not in cmap)
require(not missing, missing)
print(f"PASS {len(pot)} template entries, {len(po)} translations, {count} candidates, no missing glyphs")
