#!/usr/bin/env python3
"""Check Seerah Journey level content against the build plan's hard lines.

Run from the repo root:  python3 tools/validate_content.py
Exits 1 on errors. Warnings (e.g. Arabic not yet imported from Tanzil) do not fail.

What it enforces:
- Only fictional characters and the narrator speak (no companion or Prophet voices).
- Every played beat points at a row in the level's source sheet, and every
  source-sheet row has a known tag (quran / sahih_hadith / seerah).
- Revelation beats name a valid surah:ayah that the sheet tags as Quran.
- Every string key used exists in strings.csv with English text.
- Arena geometry is inside the 1280x720 design space and patrols have 2+ points.
"""
from __future__ import annotations

import csv
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CONTENT = ROOT / "game" / "content"

ALLOWED_SPEAKERS = {"nana", "saif", "salma", "aman", "overseer", "abu_saif", "conscript"}
BEAT_TYPES = {"narration", "stealth", "herd", "hide", "battle", "guidance", "revelation", "today"}
BATTLE_KINDS = {"fighter", "veteran", "conscript"}
ARENA_TYPES = {"stealth", "herd", "hide"}
SOURCE_TAGS = {"quran", "sahih_hadith", "seerah"}
DESIGN_W, DESIGN_H = 1280, 720
AYAH_RE = re.compile(r"^(\d{1,3}):(\d{1,3})$")


class Report:
    def __init__(self) -> None:
        self.errors: list[str] = []
        self.warnings: list[str] = []

    def error(self, where: str, msg: str) -> None:
        self.errors.append(f"{where}: {msg}")

    def warn(self, where: str, msg: str) -> None:
        self.warnings.append(f"{where}: {msg}")


def load_strings(path: Path) -> dict[str, dict[str, str]]:
    with path.open(newline="", encoding="utf-8") as f:
        reader = csv.DictReader(f)
        return {row["keys"]: row for row in reader if row.get("keys")}


def load_sheet(path: Path) -> dict[str, dict[str, str]]:
    with path.open(newline="", encoding="utf-8") as f:
        return {row["scene"]: row for row in csv.DictReader(f)}


def in_bounds(x: float, y: float) -> bool:
    return 0 <= x <= DESIGN_W and 0 <= y <= DESIGN_H


def check_arena(where: str, kind: str, arena: dict, r: Report) -> None:
    points = [("start", arena.get("start"))]
    if kind == "stealth":
        if "goal" not in arena:
            r.error(where, "stealth arena needs a goal [x, y, radius]")
        else:
            points.append(("goal", arena["goal"][:2]))
    if kind == "herd":
        if not arena.get("tracks"):
            r.error(where, "herd arena needs tracks to cover")
        if int(arena.get("flock", 0)) < 1:
            r.error(where, "herd arena needs a flock of 1 or more")
        points += [("track", p) for p in arena.get("tracks", [])]
    if kind == "hide" and float(arena.get("duration", 0)) <= 0:
        r.error(where, "hide arena needs a positive duration")
    for w in arena.get("watchers", []):
        path = w.get("path", [])
        if len(path) < 2:
            r.error(where, "every watcher patrol needs at least 2 points")
        points += [("watcher", p) for p in path]
    for name, p in points:
        if not p or len(p) < 2 or not in_bounds(p[0], p[1]):
            r.error(where, f"{name} point {p} is outside {DESIGN_W}x{DESIGN_H}")


def collect_keys(beat: dict) -> list[str]:
    keys = [beat.get("prompt"), beat.get("meaning"), beat.get("rewind"), beat.get("title"), beat.get("button")]
    mercy = beat.get("mercy", {})
    for line in beat.get("lines", []) + beat.get("pre", []) + mercy.get("lines", []):
        keys.append(line.get("text"))
    keys.append(mercy.get("prompt"))
    for c in mercy.get("choices", []):
        keys += [c.get("text"), c.get("response")]
    for item in beat.get("items", []):
        keys += [item.get("text"), item.get("ref")]
    for c in beat.get("choices", []):
        keys += [c.get("text"), c.get("response")]
    card = beat.get("share_card", {})
    keys += [card.get("meaning"), card.get("courage")]
    return [k for k in keys if k]


def check_level(path: Path, content: Path, strings: dict, ayat: dict, r: Report) -> None:
    where = path.name
    level = json.loads(path.read_text(encoding="utf-8"))
    for key in ("id", "number", "title", "courage", "source_sheet", "beats"):
        if key not in level:
            r.error(where, f"missing '{key}'")
    if r.errors and any(e.startswith(where) for e in r.errors):
        return

    sheet_path = content / level["source_sheet"]
    if not sheet_path.exists():
        r.error(where, f"source sheet {level['source_sheet']} not found")
        sheet = {}
    else:
        sheet = load_sheet(sheet_path)
        for scene, row in sheet.items():
            if row.get("tag") not in SOURCE_TAGS:
                r.error(sheet_path.name, f"scene {scene} has unknown tag '{row.get('tag')}'")
            if not row.get("reference"):
                r.error(sheet_path.name, f"scene {scene} has no reference")
            if row.get("scholar_check") != "signed":
                r.warn(sheet_path.name, f"scene {scene} not yet signed off by the scholars")

    keys = [level["title"], level["courage"], level.get("map", {}).get("place")]
    seen_ids = set()
    for i, beat in enumerate(level["beats"]):
        bw = f"{where} beat {beat.get('id', i)}"
        kind = beat.get("type")
        if kind not in BEAT_TYPES:
            r.error(bw, f"unknown type '{kind}'")
            continue
        if beat.get("id") in seen_ids:
            r.error(bw, "duplicate beat id")
        seen_ids.add(beat.get("id"))

        if kind != "today":
            src = beat.get("source")
            if not src:
                r.error(bw, "no source: every event must be sourced")
            elif src not in sheet:
                r.error(bw, f"source '{src}' is not in the source sheet")

        for line in beat.get("lines", []) + beat.get("pre", []) + beat.get("mercy", {}).get("lines", []):
            speaker = line.get("speaker")
            if speaker not in ALLOWED_SPEAKERS:
                r.error(bw, f"speaker '{speaker}' is not allowed: only the narrator and "
                            "fictional characters have voices")

        if kind in ARENA_TYPES:
            check_arena(bw, kind, beat.get("arena", {}), r)
        if kind == "battle":
            waves = beat.get("battle", {}).get("waves", [])
            if not waves or any(not w for w in waves):
                r.error(bw, "a battle needs one or more non-empty waves")
            for w in waves:
                for k in w:
                    if k not in BATTLE_KINDS:
                        r.error(bw, f"unknown fighter kind '{k}'")
            has_conscript = any("conscript" in w for w in waves)
            mercy = beat.get("mercy")
            if has_conscript and not mercy:
                r.error(bw, "a conscript needs a mercy moment")
            if mercy:
                if mercy.get("source") not in sheet:
                    r.error(bw, "the mercy moment's source is not in the source sheet")
                if not any(c.get("ok") for c in mercy.get("choices", [])):
                    r.error(bw, "the mercy moment needs a merciful choice that moves the story on")
        if kind == "guidance" and not beat.get("items"):
            r.error(bw, "a guidance card needs items")

        if kind == "revelation":
            ref = beat.get("ayah", "")
            m = AYAH_RE.match(ref)
            if not m or not (1 <= int(m.group(1)) <= 114):
                r.error(bw, f"ayah '{ref}' is not a valid surah:ayah")
            elif sheet.get(beat.get("source"), {}).get("tag") != "quran":
                r.error(bw, "revelation beat's source row must be tagged quran")
            if ref and not ayat.get(ref, {}).get("arabic"):
                r.warn(bw, f"Arabic for {ref} not imported from Tanzil yet")
        if kind == "today" and len(beat.get("choices", [])) < 2:
            r.error(bw, "a Today scene needs at least 2 choices")
        keys += collect_keys(beat)

    for key in filter(None, keys):
        if not strings.get(key, {}).get("en"):
            r.error(where, f"string key '{key}' has no English text in strings.csv")
        else:
            for loc in ("hi", "ur"):
                if not strings[key].get(loc):
                    r.warn(where, f"'{key}' has no {loc} translation yet")


def validate(content: Path = CONTENT) -> Report:
    r = Report()
    strings = load_strings(content / "i18n" / "strings.csv")
    ayat = json.loads((content / "quran" / "ayat.json").read_text(encoding="utf-8")).get("ayat", {})
    index = json.loads((content / "levels" / "index.json").read_text(encoding="utf-8"))
    for slot in index.get("upcoming", []):
        for key in (slot.get("title"), slot.get("courage"), slot.get("blurb"), slot.get("map", {}).get("place")):
            if key and not strings.get(key, {}).get("en"):
                r.error("index.json", f"upcoming level string '{key}' has no English text")
    for name in index.get("levels", []):
        path = content / "levels" / name
        if not path.exists():
            r.error("index.json", f"{name} not found")
            continue
        check_level(path, content, strings, ayat, r)
    return r


def main() -> int:
    r = validate()
    missing_tr = [w for w in r.warnings if "translation yet" in w]
    for w in r.warnings:
        if w not in missing_tr:
            print(f"warning  {w}")
    if missing_tr:
        print(f"warning  {len(missing_tr)} strings still need Hindi or Urdu")
    for e in r.errors:
        print(f"ERROR    {e}")
    print(f"{len(r.errors)} errors, {len(r.warnings)} warnings")
    return 1 if r.errors else 0


if __name__ == "__main__":
    sys.exit(main())
