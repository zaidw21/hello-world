# Seerah Journey — v1 game

A story game for Android in Godot 4.3, with the Compatibility (OpenGL ES 3) renderer for ₹10k phones.
This first commit is the start of the **vertical slice**: Level 3, *The Night*, which is playable with placeholder shapes in place of art.

## Layout

| Path | What it is |
| --- | --- |
| `project.godot` | Engine settings: landscape, Compatibility renderer, `ContentDB` and `GameState` autoloads |
| `autoload/content_db.gd` | Loads levels, strings (en → hi/ur with English fallback) and Quran text |
| `autoload/game_state.gd` | Local progress, codex, settings (music off by default; no lives, no streaks) |
| `scripts/journey_map.gd` | Main menu: levels unlock in map order (all unlocked in debug builds) |
| `scripts/level_runner.gd` | Plays a level's beats: narration → arena → revelation → Today → share card |
| `scripts/arena.gd` | The stealth, herding and hiding mechanics, drawn from level data without art |
| `content/levels/*.json` | One file per level; `index.json` lists them in map order |
| `content/sources/*.csv` | Source sheet per level: one row per scene, with tag, reference and scholar sign-off |
| `content/i18n/strings.csv` | All player-facing text: `keys,en,hi,ur` |
| `content/quran/ayat.json` | Arabic text, **empty on purpose** (see below) |

Writers edit `content/` only. The two CSVs have `.import` files set to `keep`, so Godot leaves them as plain data rather than importing them as translations.

## Content rules the validator enforces

`python3 tools/validate_content.py` (also run in CI, with `pytest tests`) fails on:

- a line spoken by anyone other than Nana or a fictional character (no companion or Prophet voices)
- a beat without a source, or a source that isn't in the level's sheet
- a revelation beat whose ayah is malformed or whose source row isn't tagged `quran`
- a string key with no English text, or arena geometry outside the 1280×720 design space

It warns, without failing, on unsigned scholar rows, missing Hindi or Urdu text, and Arabic not yet imported.

## Before this can ship

- **Quran text:** fill `ayat.json` only from Tanzil's verified Uthmani text, by script, never by hand. Until then the revelation screen shows a placeholder.
- **Recitation:** set `"audio"` on each ayah once the licensed qari recordings exist.
- **Fonts:** add the licensed Uthmani font, Noto Nastaliq Urdu and Noto Sans Devanagari, and set them in a theme.
- **Hindi and Urdu:** the writer fills the `hi` and `ur` columns.
- **Scholar sign-off:** set `scholar_check` to `signed` per row.
- **Sharing:** the share card is saved as a PNG; sending it to WhatsApp needs an Android share-intent plugin.
- **Not built yet:** the decoy mechanic (script scene 4), Dialogic 2 for branching dialogue, Supabase sync, analytics, and Levels 1 and 4.
- **Export:** in the Android export preset, add `content/*.json, content/*.csv` to *Filters to export non-resource files*.

## Running

Open `game/project.godot` in Godot 4.3+ and press Play. Keyboard arrows or touch/drag move Saif.
Headless smoke test (also in CI): `godot --headless --fixed-fps 60 --path game -s res://tests/smoke_test.gd`. It plays every level end to end and checks the arena rules (torchlight catches you, shadow hides you, reaching the goal clears the arena, the flock erases tracks).

## Look and feel (placeholder art)

Everything visual is drawn in code until the illustrator's plates arrive: `scripts/backdrop.gd` (night over Mecca, the revelation glow, Lucknow at dusk), `scripts/map_view.gd` (the Hijaz map), and `scripts/arena.gd` (rooftops, torches, watchers, the cave). `autoload/ui.gd` holds the palette, fonts (Amiri, Noto Sans, Noto Sans Devanagari, Noto Nastaliq Urdu, all SIL OFL, in `assets/fonts/`) and the theme; `autoload/fade.gd` is the jaali transition; `autoload/ambience.gd` is a generated wind sound (no music).

Screenshots of every screen, for review: `xvfb-run godot --fixed-fps 60 --resolution 960x540 --path game -s res://tests/screenshot_tour.gd -- <out_dir>`.
