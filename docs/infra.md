# Storage and services

The app runs only on the phone. It has no backend.

## Local storage

SQLite database `calory_tracker.db`, schema version 8:

| Tables | Holds |
| --- | --- |
| `foods` | Food database, per 100 g or ml, with an optional local image |
| `entries` | Logged food, with a snapshot of its nutrition |
| `meal_photos` | Camera photos attached to a meal on a day |
| `day_goals` | The target, mode and tolerance in force on each day |
| `weights` | Weigh-ins |
| `measurement_types`, `measurements` | Body measurements |
| `program`, `program_days` | The weekly split |
| `exercise_defs`, `exercises`, `set_logs` | Exercise catalog, slots on each day, logged sets |

Other storage:

- Food and meal photos are files in the app's documents directory.
- Settings are in SharedPreferences.
- AI API keys are in Android secure storage.

Hit or miss for a day is derived from its entries and its `day_goals` row. A rest day is derived from a day having no exercises.

## Backups

Backups are manual files that you export and keep yourself. The app does not upload them anywhere.

- Format 4 is a zip containing `data.json` and an `images/` folder.
- You choose which data to include and an optional date range.
- Android's automatic cloud backup is turned off, so the database only leaves the phone in a file you export.
- Encryption is optional: AES-256-GCM with a PBKDF2 key from your passphrase.
- Restoring replaces only the sections and dates in the file.
- Older formats restore as a full replacement of the sections they contain.

## Network

The app makes requests only for these features:

| Service | Used for |
| --- | --- |
| OpenFoodFacts | Product images for foods added before barcode scanning was removed |
| Anthropic or OpenAI | AI features, only with your own key |

Each request checks connectivity first and has a timeout. AI requests time out after 90 seconds.

## Android integrations

- `flutter_local_notifications` schedules the rest alert. The full-screen option needs the alarm and full-screen permissions on recent Android versions, and only takes over the screen while the phone is locked or the screen is off. The app is allowed over the lock screen only when opened by that alert.
- `home_widget` provides the workout and diet widgets. They refresh when the app is opened or resumed. Between refreshes they switch to the new day's plan and an empty diet line after midnight.
