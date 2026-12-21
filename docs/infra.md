# Storage and services

The app runs only on the phone. It has no backend.

## Local storage

SQLite database `calory_tracker.db`, schema version 11:

| Tables | Holds |
| --- | --- |
| `foods` | Food database, per 100 g or ml, with category, cup weight, an optional local image and raw/cooked style variants (`parent_id`, `variant`) |
| `entries` | Logged food, with a snapshot of its nutrition and where it came from (AI, preset) |
| `presets`, `preset_items` | Saved meals |
| `day_goals` | The target, mode, tolerance and custom range in force on each day, and whether that day was adjusted by hand |
| `weights` | Weigh-ins |
| `measurement_types`, `measurements` | Body measurements |
| `program`, `program_days` | The weekly split |
| `day_swaps` | Dates that follow another weekday of the split, from swapping days. Not in backups |
| `exercise_defs`, `exercises`, `set_logs` | Exercise catalog, slots on each day, logged sets |
| `workouts` | Each workout's start, end, rest time and whether it was saved |

Other storage:

- Food images are files in the app's documents directory.
- The starter food list is a bundled asset, `assets/food_dbs/starter.json.gz`: gzipped JSON with one entry per food (name, category, basis, cuisine) and its variants (macros per 100, piece and cup weight, micronutrients, and `usda:<fdc_id>` or `estimate` as the source).
- Settings are in SharedPreferences.
- AI and Unsplash keys are in Android secure storage.

Hit or miss for a day is derived from its entries and its `day_goals` row. A day with no exercises in the split is a rest day.

## Backups

Backups are manual files that you export and keep yourself. The app does not upload them anywhere.

- Format 6 is a zip containing `data.json` and an `images/` folder.
- You choose which data to include and an optional date range.
- Android's automatic cloud backup is turned off, so the database only leaves the phone in a file you export.
- Encryption is optional: AES-256-GCM with a PBKDF2 key from your passphrase.
- Restoring replaces only the sections and dates in the file.
- Older formats restore as a full replacement of the sections they contain.

## Network

The app makes requests only for these features:

| Service | Used for |
| --- | --- |
| Anthropic or OpenAI | AI features and checking a key before it is saved, only with your own key |
| Unsplash | Picking food photos and checking the key, only with your own key |
| GitHub | Checking for a newer release, once a day unless turned off, and when you tap Check now |
| OpenFoodFacts | Product images for foods added before barcode scanning was removed |
| Your own Repfuel server | Only after you pair it: checking the pairing code, and uploading a gzipped copy of the database when you leave the app after a change or tap Sync now |
| GitHub (raw.githubusercontent.com) | Reading `food_dbs/index.json` when the food import screen opens, and downloading a listed food database you pick. The bundled starter list works offline |

AI requests time out after 90 seconds and retry up to three times on connection errors and busy responses.

## Android integrations

- `flutter_local_notifications` schedules the rest alert. The full-screen option needs the alarm and full-screen permissions on recent Android versions, and only takes over the screen while the phone is locked or the screen is off.
- During a workout, and on its summary, the app can show over the lock screen. It stops once you leave the workout and the screen turns off or you switch apps.
- `home_widget` provides the workout and food widgets. They refresh when the app is opened or resumed, and switch to the new day's plan after midnight.
- `local_auth` asks for fingerprint, face or the screen lock before a full API key is shown.
