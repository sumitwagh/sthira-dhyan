# स्थिर (Sthira) — मराठी ध्यान आणि ज्ञान

A Marathi meditation learning app: a 5-level, 28-lesson course, guided sessions with Marathi narration,
pranayama pacing, procedurally generated Indian music (tanpura, bansuri in Raga Bhupali) and nature sounds,
plus 32 lessons of practical wisdom from the Bhagavad Gita, Upanishads, Ramayana, Mahabharata, Chanakya Niti,
Yoga Sutras and Ayurveda.

## Structure
- `index.html` — the whole app (static, no build step needed to deploy)
- `audio/{female,male}/*.mp3` — narration packs, one per guided session plus lesson introductions
- `src/` — editable sources (`build.sh` concatenates them into `sthira.html`)
- `voice/` — narration pipeline (AI4Bharat Indic-TTS Marathi FastPitch + HiFi-GAN, MIT licence)

## Notes
- Progress is saved in the browser (localStorage) when hosted outside Claude.
- Narration is synthetic (AI4Bharat Indic-TTS, trained on native Marathi speakers' recordings).
- All music and nature sounds are generated in the browser with the Web Audio API; no recorded audio is used.

## Deploy
Static site. On Vercel: framework preset "Other", no build command, output directory = repository root.
