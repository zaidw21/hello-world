import json
import shutil
import sys
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))

import validate_content  # noqa: E402


@pytest.fixture
def content(tmp_path):
    dst = tmp_path / "content"
    shutil.copytree(ROOT / "game" / "content", dst)
    return dst


def edit_level(content, fn):
    path = content / "levels" / "level_03_night.json"
    level = json.loads(path.read_text(encoding="utf-8"))
    fn(level)
    path.write_text(json.dumps(level), encoding="utf-8")


def test_shipped_content_is_valid(content):
    report = validate_content.validate(content)
    assert report.errors == []


def test_companion_cannot_speak(content):
    edit_level(content, lambda l: l["beats"][0]["lines"].append({"speaker": "abu_bakr", "text": "L3_S1_NANA"}))
    report = validate_content.validate(content)
    assert any("abu_bakr" in e for e in report.errors)


def test_unsourced_beat_is_rejected(content):
    edit_level(content, lambda l: l["beats"][2].pop("source"))
    report = validate_content.validate(content)
    assert any("every event must be sourced" in e for e in report.errors)


def test_revelation_needs_quran_source(content):
    def change(level):
        rev = next(b for b in level["beats"] if b["type"] == "revelation")
        rev["source"] = "3.4"  # a hadith row
    edit_level(content, change)
    report = validate_content.validate(content)
    assert any("tagged quran" in e for e in report.errors)


def test_missing_string_key(content):
    edit_level(content, lambda l: l["beats"][0]["lines"].append({"speaker": "nana", "text": "NO_SUCH_KEY"}))
    report = validate_content.validate(content)
    assert any("NO_SUCH_KEY" in e for e in report.errors)


def test_arena_out_of_bounds(content):
    edit_level(content, lambda l: l["beats"][1]["arena"].update(start=[5000, 10]))
    report = validate_content.validate(content)
    assert any("outside" in e for e in report.errors)


def test_arabic_missing_is_only_a_warning(content):
    report = validate_content.validate(content)
    assert any("Tanzil" in w for w in report.warnings)


def edit_badr(content, fn):
    path = content / "levels" / "level_04_badr.json"
    level = json.loads(path.read_text(encoding="utf-8"))
    fn(level)
    path.write_text(json.dumps(level), encoding="utf-8")


def test_mercy_needs_a_merciful_choice(content):
    def change(level):
        battle = next(b for b in level["beats"] if b["type"] == "battle")
        for c in battle["mercy"]["choices"]:
            c["ok"] = False
    edit_badr(content, change)
    report = validate_content.validate(content)
    assert any("merciful choice" in e for e in report.errors)


def test_conscript_needs_mercy_moment(content):
    def change(level):
        battle = next(b for b in level["beats"] if b["type"] == "battle")
        battle.pop("mercy")
    edit_badr(content, change)
    report = validate_content.validate(content)
    assert any("mercy moment" in e for e in report.errors)
