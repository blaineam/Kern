#!/usr/bin/env python3
"""Localization gate for Kern's String Catalog.

1.1.1 shipped with English on localized screens: keys existed in code but had
no translations. This fails when
  * any translatable catalog key lacks a translated value in a shipped locale,
  * a translation's format specifiers (%@, %lld, %d, %%, positional) differ
    from the source key's,
  * a literal UI string in Kern/**/*.swift (Text("…"), Button("…"), …) has no
    catalog entry at all.
Exit 0 = clean, 1 = gaps (each printed).
"""
import glob
import json
import os
import re
import sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
CATALOG = os.path.join(ROOT, "Kern/Resources/Localizable.xcstrings")
LOCALES = ["de", "es", "fr", "it", "ja", "ko", "pt-BR", "zh-Hans"]
SPEC = re.compile(r"%(?:\d+\$)?(?:lld|ld|d|@|f|\.\d+f|%)")
UI_LITERAL = re.compile(
    r'\b(?:Text|Button|Label|Toggle|Section|navigationTitle|String\(localized:|LocalizedStringKey\()'
    r'\s*\(?\s*"((?:[^"\\]|\\.)*)"')


def specs(s):
    return sorted(m.group(0).replace("$", "").lstrip("%0123456789") for m in SPEC.finditer(s))


def values(loc):
    unit = loc.get("stringUnit")
    if unit:
        yield unit.get("state"), unit.get("value", "")
    for kind in loc.get("variations", {}).values():
        for case in kind.values():
            yield from values(case)


def main():
    strings = json.load(open(CATALOG, encoding="utf-8"))["strings"]
    problems = []
    for key, entry in strings.items():
        if entry.get("shouldTranslate") is False:
            continue
        if not re.search(r"[A-Za-z]", key):
            continue  # pure format/punctuation keys like "+%lld" need no translation
        locs = entry.get("localizations", {})
        for lang in LOCALES:
            if lang not in locs:
                problems.append(f"[{lang}] missing translation: {key!r}")
                continue
            for state, value in values(locs[lang]):
                if state not in ("translated", None):
                    problems.append(f"[{lang}] state={state}: {key!r}")
                if not value.strip():
                    problems.append(f"[{lang}] empty value: {key!r}")
                elif specs(value) != specs(key):
                    problems.append(f"[{lang}] format specifiers {specs(value)} != {specs(key)}: {key!r}")

    for path in sorted(glob.glob(os.path.join(ROOT, "Kern/**/*.swift"), recursive=True)):
        text = open(path, encoding="utf-8").read()
        for m in UI_LITERAL.finditer(text):
            key = m.group(1)
            if "\\(" in key or not re.search(r"[A-Za-z]", key):
                continue
            # The literal is read from source, where a line break is written \n; the catalog holds the break itself.
            if key.replace("\\n", "\n") not in strings:
                rel = os.path.relpath(path, ROOT)
                problems.append(f"not in catalog ({rel}): {key!r}")

    # The shared paywall lines (MillerSuite SuiteCopy) are looked up by their English text at
    # runtime, so each must be a catalog key. Skipped where the shared package is not checked out.
    copy = os.path.join(ROOT, "..", "_shared/MillerSuite/Sources/MillerSuite/Copy.swift")
    if os.path.exists(copy):
        for name in ("supportNote", "subscriptionOnly"):
            m = re.search(r'static let ' + name + r' = "((?:[^"\\]|\\.)*)"', open(copy, encoding="utf-8").read())
            if m and m.group(1) not in strings:
                problems.append(f"SuiteCopy.{name} is not a catalog key (rerun scripts/add_pack_strings.py): {m.group(1)[:50]!r}")
    if problems:
        print(f"xcstrings: {len(problems)} problem(s)")
        for p in problems:
            print("  " + p)
        return 1
    print(f"xcstrings: {len(strings)} keys complete in {len(LOCALES)} locales; UI literals all cataloged")
    return 0


if __name__ == "__main__":
    sys.exit(main())
