#!/usr/bin/env python3
"""Writes the Hank scenes file for Kern's store screenshots (the same six scenes, devices and
locales as capture_screenshots.sh). Usage: kern_scenes.py <out.json> <device:UDID>... [--locales big8|"de-DE fr-FR"]"""
import json, os, sys

BUNDLE = "com.blainemiller.Kern"
SCENES = [
    ("home-ocean", "-KernLaunchRoute home -KernWorld ocean"),
    ("wheel-sunset", "-KernLaunchRoute wheel -KernWorld sunset -KernDemoSolve 3"),
    ("search-forest", "-KernLaunchRoute search -KernWorld forest -KernDemoSolve 3"),
    ("chain-library", "-KernLaunchRoute chain -KernWorld library -KernDemoSolve 6"),
    ("complete-printshop", "-KernLaunchRoute chain -KernWorld printshop -KernDemoSolve 999"),
    ("home-midnight", "-KernLaunchRoute home -KernWorld midnight"),
]
# App Review screenshots for the in-app purchases (not part of the store set):
# KERN_SCENE_SET=review selects them instead of the six store scenes.
REVIEW_SCENES = [
    ("packs-sheet", "-KernLaunchRoute packs -KernWorld ocean"),
    ("packs-everyworld", "-KernLaunchRoute packs -KernWorld ocean -PaywallFocus com.blainemiller.Kern.allworlds"),
    ("packs-study", "-KernLaunchRoute packs -KernWorld ocean -PaywallFocus com.blainemiller.Kern.pack.study"),
    ("packs-playerwon", "-KernLaunchRoute packs -KernWorld ocean -PaywallFocus com.blainemiller.Kern.suite.playerwon.yearly"),
]
if os.environ.get("KERN_SCENE_SET") == "review":
    SCENES = REVIEW_SCENES
BIG8 = "de-DE fr-FR es-ES it ja ko pt-BR zh-Hans".split()
# the iPad nav bar sits inside the default OCR strip, so scan a shallower band there
STRIP = {"iphone-6.9": 0.06, "ipad-13": 0.032}


def lang_locale(l):
    """ASC locale -> (AppleLanguages value, AppleLocale), as capture-lib's cap_locale_args."""
    special = {"zh-Hans": ("zh-Hans", "zh_CN"), "pt-BR": ("pt-BR", "pt_BR"), "it": ("it", "it_IT"), "ja": ("ja", "ja_JP"), "ko": ("ko", "ko_KR")}
    return special.get(l, (l.split("-")[0], l.replace("-", "_")))


def scenes(extra):
    return [{"name": n, "settle": True, "steps": [{"do": "launch", "app": f"{BUNDLE} {extra} {a}".replace("  ", " ")}, {"do": "wait", "ms": 5000}]} for n, a in SCENES]


def main():
    out, rest = sys.argv[1], sys.argv[2:]
    locales = []
    if "--locales" in rest:
        i = rest.index("--locales")
        v = rest[i + 1]
        locales = BIG8 if v == "big8" else v.split()
        rest = rest[:i] + rest[i + 2:]
    skip_base = "--skip-base" in rest
    rest = [r for r in rest if r != "--skip-base"]
    targets = []
    for spec in rest:
        key, udid = spec.split(":", 1)
        base = {"device": f"sim:{udid}", "boot": True, "appearance": "light",
                "guard": {"appName": "Kern", "strip": STRIP.get(key, 0.06)},
                "seed": [{"domain": BUNDLE, "key": "kern.music.enabled", "kind": "bool", "value": "false"}]}
        if not skip_base:
            targets.append({**base, "key": key, "language": {"lang": "en", "locale": "en_US"}})
        for l in locales:
            lang, loc = lang_locale(l)
            targets.append({**base, "key": f"{key}/{l}", "language": {"lang": lang, "locale": loc}})
    # launch arguments differ per locale, so each target carries its own scene list
    for t in targets:
        if "/" in t["key"]:
            lang, loc = lang_locale(t["key"].split("/", 1)[1])
            t["scenes"] = scenes(f"-AppleLanguages ({lang}) -AppleLocale {loc}")
        else:
            t["scenes"] = scenes("")
    json.dump({"targets": targets, "scenes": scenes("")}, open(out, "w"), indent=1)


main()
