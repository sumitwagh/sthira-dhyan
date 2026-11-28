# स्थिर (Sthira) — मराठी ध्यान आणि ज्ञान

Available in **Marathi and English** (switch under Settings → भाषा / Language, or on the first onboarding screen).

A Marathi meditation learning app: a 5-level, 28-lesson course, guided sessions with Marathi narration,
pranayama pacing, procedurally generated Indian music (tanpura, bansuri in Raga Bhupali) and nature sounds,
plus 32 lessons of practical wisdom from the Bhagavad Gita, Upanishads, Ramayana, Mahabharata, Chanakya Niti,
Yoga Sutras and Ayurveda.

## Structure
- `index.html` — the whole app (static, no build step needed to deploy)
- `audio/{female,male}/*.mp3` — narration packs, one per guided session plus lesson introductions
- `src/` — editable sources (`bash src/build.sh` concatenates them and rebuilds `index.html`)
- `voice/` — narration pipeline (AI4Bharat Indic-TTS Marathi FastPitch + HiFi-GAN, MIT licence)

## Languages
- Marathi is the original; English lives in `src/en/*.json` as overlays (same ids/structure, text only) and is
  merged in at runtime. The iOS app ships the merged copies (`Resources/Data/*-en.json`).
- Sanskrit verses stay in Sanskrit; translations, explanations, quizzes and guided-session scripts are translated.
- Marathi narration is pre-recorded; in English the device's own text-to-speech voice reads the guidance.

## Account & sync
- Email/password sign-in (Supabase Auth). Each user's data lives in one row of `public.sthira_sync`
  (`state` + `journal` JSON, row-level security: users can only read/write their own row).
- The website and the iPhone app use the same account and the same merge rules
  (`src/sync.js` ⇄ `ios/Sthira/Core/Sync.swift`): sessions/journal/tests are unioned, first-time records keep
  the earliest date, settings follow the most recently edited device, journal deletions and "reset all" propagate.
- Without signing in, everything still works offline and stays on the device.

## Notes
- Progress is always saved in the browser (localStorage) too.
- Narration is synthetic (AI4Bharat Indic-TTS, trained on native Marathi speakers' recordings).
- All music and nature sounds are generated in the browser with the Web Audio API; no recorded audio is used.

## Deploy
Static site. On Vercel: framework preset "Other", no build command, output directory = repository root.
