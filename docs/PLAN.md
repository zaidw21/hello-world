# Quran Scroll — Locked Plan (POC)

Status: **LOCKED for POC** · Last updated: 2026-11-30

A vertical, short-form feed app (iOS + Android) for Quran ayat, authentic hadith and Islamic history — built to be shared.

---

## 1. Locked decisions

| # | Decision | Answer |
|---|---|---|
| 1 | Religious framing | Mainstream Sunni, non-sectarian. Scholar/reviewer available. |
| 2 | Voice for hadith & history | AI voice (TTS) for now |
| 3 | Language | English only (Arabic for Quran/hadith originals) |
| 4 | Monetization | None — this is a POC. Free tiers only. |
| 5 | Own social channels / auto-posting | Future scope |
| — | Working name | "Quran Scroll" (placeholder; repo renamed later) |
| — | Platforms | iOS + Android from one codebase |

## 2. Content principles (non-negotiable)

1. Every hadith shows **collection + number + grade**. Only **sahih / hasan** hadith.
2. **No visual depiction** of prophets, companions, Ahl al-Bayt, or human faces. Backgrounds: nature, sky, water, architecture, calligraphy, maps, abstract.
3. Audio is **recitation, voice, or vocal-only**. No instrumental music.
4. Every ayah links to **"Read in context"**; no clip cuts an ayah mid-meaning.
5. Every hadith/history script is **approved by the reviewer** before publishing.
6. Quran text is used **unmodified** with source attribution.

## 3. Feed content formats

| Format | Length | Composition | POC target count |
|---|---|---|---|
| Ayah video | 10–45s | Recitation + word-highlighted Arabic + English translation over footage | 30 |
| Ayah card | static | Arabic + translation + audio (bundled, works offline) | all 6,236 (from DB) |
| Hadith short | 15–40s | Animated text + AI voice + source & grade | 15 |
| History episode | 45–90s | AI-narrated scripted series, "Part N" hooks | 1 series × 5 episodes |

Default feed mix: ~45% ayah video, ~10% ayah card, ~25% hadith, ~20% history.

## 4. POC feature scope

### In
- Vertical full-screen paged feed (For You mix), instant swipe with next-2 video preload
- Ayah card + ayah video, hadith short, history episode renderers
- Action rail: Like · Save · Share · Context (ayah) / Source (hadith) / Series (history)
- **Share as video** (pre-rendered MP4 with watermark) + **share as image** to system share sheet / WhatsApp
- Deep links: `quranscroll://item/<id>` (universal links later)
- "Read in context" sheet for ayat (surrounding ayat from bundled DB)
- History series view + "Next episode" auto-advance
- Library: Liked, Saved (on-device)
- Settings: theme (dark default / light), autoplay, translation toggle
- Onboarding: pick 3+ topics (drives feed weights)

### Out (future scope)
Accounts & sync · push notifications / daily ayah · streaks · search · surah browser · multiple reciters picker · offline video downloads · widgets · tafsir · word-by-word · memorization · creator submissions · UGC · auto-posting to TikTok/IG/YT · Ramadan Wrapped · gift-an-ayah · monetization · non-English languages · learned ranking.

## 5. Content sourcing

| Content | Source | Notes |
|---|---|---|
| Quran Arabic | Tanzil.net Uthmani text | Unmodified, attributed |
| Quran English | Public-domain translation for POC (e.g. Pickthall / Yusuf Ali); evaluate licensing Saheeh International / The Clear Quran / Quran Foundation API before launch | Licensing risk tracked |
| Recitation audio | EveryAyah.com per-ayah MP3 (one reciter, e.g. Mishary Alafasy) | Check reciter terms before launch |
| Word timings | Quran Foundation API segments or forced alignment | Needed for word highlight |
| Hadith | sunnah.com API (key requested) or open `hadith-api` dataset; curated from 40 Nawawi, Riyad as-Salihin, Bukhari, Muslim | Grade always shown |
| History scripts | LLM-drafted from cited classical sources (Ibn Hisham, Ibn Kathir, ar-Raheeq al-Makhtum) → reviewer approval | POC series: Seerah, Makkah period (5 eps) |
| AI voice | OpenAI TTS or ElevenLabs free tier | Pronunciation dictionary for Arabic names |
| Footage | Pexels / Pixabay (free license), filtered per principle #2 | Track per-asset license |

Pipeline: **Source → script/metadata (JSON) → review → Remotion render → MP4 + thumbnail → hosting → manifest**.

## 6. Tech stack

| Layer | Choice |
|---|---|
| App | Expo (latest SDK) + React Native + TypeScript |
| Navigation | expo-router |
| Feed | @shopify/flash-list (paged) + react-native-reanimated |
| Video | expo-video (preload next 2) |
| Audio (ayah cards) | expo-audio |
| Local data | expo-sqlite with bundled read-only `quran.db` |
| User state | zustand + react-native-mmkv |
| Share image | @shopify/react-native-skia |
| Share/deep links | expo-sharing, expo-linking |
| Backend (POC) | **Supabase free tier**: Postgres (content metadata, feed), Storage (MP4s). Upgrade to Cloudflare Stream / Mux (HLS) after POC. |
| Content admin (POC) | JSON files in repo + review checklist in PRs. CMS (Payload) post-POC. |
| Rendering | Remotion (local / CI render) + ffmpeg |
| Feed ranking | Rule-based: topic weights × format mix × no-repeat window |
| Builds | EAS Build (cloud) → TestFlight / Play internal testing |
| Monitoring | Sentry (free tier) |

## 7. Architecture

```
content/                      ← source of truth for POC content (reviewed via PR)
  hadith/*.json  history/<series>/*.json  ayah-videos/*.json  footage/licenses.json
pipeline/                     ← Node/TS: build DB, fetch audio, TTS, Remotion render, upload
  build-db/   tts/   render/ (Remotion compositions)   publish/
apps/mobile/                  ← Expo app
  app/ (expo-router)  (tabs)/feed · library · settings  onboarding · item/[id] · series/[id]
  src/features/ feed · player · share · context · library · onboarding
  src/data/ quran.db · repos · api (Supabase) · stores
  src/design/ tokens · typography · themes
docs/PLAN.md
```

```
[Tanzil · EveryAyah · sunnah.com · scripts · footage]
        → content/*.json (reviewed) → pipeline (TTS → Remotion → MP4)
        → Supabase Storage + items table
        → Mobile app: GET feed → preload → play → share/deep link
```

**Core table `items`:** `id, type (ayah_video|ayah_card|hadith|history), title, topics[], video_url, thumb_url, duration_s, payload jsonb (arabic, translation, reference, grade, series_id, episode), reviewed_by, published_at`.

## 8. Design

- Mood: calm, reverent, cinematic. Dark-first.
- Layout: full-bleed media, bottom gradient scrim, text centered; right-side action rail; type badge (Quran / Hadith / History) top-left.
- Type: Arabic — KFGQPC Uthmanic Hafs; translation — Literata; UI — Inter.
- Palette: ink `#0E1412`, night green `#13302A`, sand `#EFE6D2`, gold accent `#C9A45C`.
- Motion: soft fades, word-by-word highlight synced to recitation, no flashy transitions.
- Accessibility: Dynamic Type, screen-reader labels, reduce-motion, captions always on (all videos carry burned-in text).
- Share watermark: small wordmark + short link bottom-center.

## 9. POC milestones

| # | Milestone | Done when |
|---|---|---|
| M0 | Repo + scaffolding | Monorepo, Expo app boots on iOS/Android, `quran.db` builds from Tanzil |
| M1 | **Render pipeline spike** | 5 ayah videos + 2 hadith shorts + 1 history episode rendered and reviewed for quality |
| M2 | Feed | Swipeable mixed feed playing from Supabase, preload works smoothly |
| M3 | Actions | Like/Save/Library, Context sheet, series navigation |
| M4 | Virality | Share video/image, deep links open the item |
| M5 | Content fill + test build | Full POC content set, EAS internal builds on both stores' test tracks |

## 10. Risks & open items

- Translation licensing before any public launch.
- Reciter / audio terms for redistribution in rendered videos.
- AI voice pronunciation of Arabic names/terms → custom lexicon + reviewer check.
- Reviewer throughput is the content bottleneck.
- Video hosting cost grows with usage → move to Stream/Mux post-POC.
- Apple Developer account ($99/yr) needed for TestFlight.
