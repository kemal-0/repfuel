# Personal Training Tracker

A personal nutrition and training tracker for Android, built with Flutter. Everything is stored on the phone. There is no account and no server.

## Features

**Food**
- Build your own food database, with photos and per-portion entry.
- Log by grams, ounces, millilitres, litres, fluid ounces or pieces.
- One-off text entries that stay out of the food database.
- Take photos of your meals with the camera. They stay on the phone.
- Logged entries keep their numbers if a food is later changed or deleted.
- Copy a meal or a day, with undo.

**AI (optional, bring your own Claude or OpenAI key)**
- Describe a meal in text or photograph it, then review everything before it is logged.
- Ask about your food database and approve each proposed add, update or delete.
- Rate my day, and turn a pasted split into a program.

**Goals**
- Calorie and protein targets with Cut, Maintain or Bulk and a tolerance.
- Calendar marks for each day, and goal and logging streaks.

**Training**
- Weekly split with weighted, bodyweight, isometric and distance exercises. A day with no exercises is a rest day.
- Guided workouts, one set at a time, with a rest timer and notification.
- Split text import, past workout logging and per-exercise history.
- Daily and average volume for each exercise type.

**Tracking and data**
- Weight trend with goal projection and body measurements.
- kg or lb, cm or inches.
- Two home screen widgets for today's workout and today's diet.
- Light, dark, scheduled or system theme with several palettes.
- Manual backups with a choice of data and date range, optionally encrypted.

## AI and privacy

Requests go straight from the phone to the provider you choose, using your own key.

| Feature | What is sent |
| --- | --- |
| Describe a meal | Your text, plus the id, name and brand of your saved foods |
| Ask about my foods | Your request, plus the id, name, brand and macros of your saved foods |
| Estimate from a photo | That photo, resized to at most 1280 px |
| Rate my day | A summary of that day |
| Split import | The text you pasted |

Running requests can be cancelled. Food database images and photos attached to meals are never sent. API keys are kept in secure storage and are never included in backups.

## Building

Requires Flutter 3.47 or later. Only Android is supported.

```
flutter pub get
flutter run
```

Run tests one at a time, because the test files share a database:

```
flutter test -j 1
```

Release builds use `android/key.properties` (`storeFile`, `storePassword`, `keyAlias`, `keyPassword`) when it exists, and the debug key otherwise. That file is not tracked.

See [docs/infra.md](docs/infra.md) for storage details.

## License

GPL-3.0. See [LICENSE](LICENSE).
