# Repfuel

A playful Android app for people who lift: it logs meals with AI-estimated macros, runs your training split set by set, and tracks your progress with a daily ring.

Everything stays on your phone. There is no account, no server and no ads. AI is optional and uses your own Claude or OpenAI key.

<p align="center">
  <img src="docs/images/01-diary.png" width="260" alt="Diary with the daily calorie ring">
  <img src="docs/images/02-ai.png" width="260" alt="AI photo estimate labelling each food">
  <img src="docs/images/03-workout.png" width="260" alt="Guided workout, one set at a time">
</p>
<p align="center">
  <img src="docs/images/04-summary.png" width="260" alt="Workout summary">
  <img src="docs/images/05-stats.png" width="260" alt="Weight trend and streaks">
  <img src="docs/images/06-widgets.png" width="260" alt="Home screen widgets">
</p>

## Install

Download the latest APK from [Releases](../../releases) and open it on your phone. Android may ask you to allow installs from your browser or file manager.

The app checks GitHub for a new release once a day and offers the download link. Install the new APK over the old one and your data stays. You can turn the check off or run it by hand under Profile, Updates.

## Features

**Food**
- Your own food database with photos, categories, cup weights and variants such as raw and cooked.
- A starter list of about 1000 everyday foods and dishes from around the world. Search it, filter by category and import only the ones you want, from the setup wizard or My food database. Foods you already have are skipped.
- Select several foods to delete them at once, or empty the whole food database.
- Log in grams, ounces, millilitres, cups, spoons or pieces. Switching units converts the amount.
- Meal presets you can tweak each time you log them.
- Meals sorted by time, with meal names and order you choose.
- Micronutrients on every food, filled by AI or by hand.
- Entries keep their numbers even if a food is changed or deleted later.

**AI (optional, bring your own key)**
- Photograph a meal or describe it, or both. Each food is labelled on the photo, then you review everything before it is logged.
- Fill in a new food from its name or a photo, using a cheaper, faster model.
- Ask about your food database and approve each add, edit or delete.
- Rate your day, and turn a pasted split into a program.

**Goals**
- Calorie and protein targets with cut, maintain, bulk or your own calorie range, and a suggested target from your height, weight, age and activity.
- Adjust the target for a single day, or set a lower one for rest days.
- Calendar marks, goal and logging streaks, and small celebrations when you hit a target.

**Training**
- Weekly split with weighted, bodyweight, timed and distance exercises.
- Guided workouts with a rest timer, hold-to-repeat buttons and suggested weights for each exercise.
- A summary when you finish: time, rest, volume and how it compares to the same workout on average. Save it or discard it.
- Shows over the lock screen during a workout.
- Swap two days for one week without touching your split.
- Every past workout, and history per exercise with edit and delete.

**Tracking and data**
- Weight trend with a goal date, plus body measurements.
- kg or lb, cm or inches.
- Home screen widgets for today's workout and today's food.
- Several colour palettes, light and dark.
- Backups you export yourself, optionally encrypted.

## AI and privacy

Requests go straight from your phone to the provider you pick, using your own key. Nothing goes through a server of ours.

| Feature | What is sent |
| --- | --- |
| Estimate a meal | Your photos (resized to at most 1280 px) and text, plus the names and macros of your saved foods |
| Fill in a food | The food's name, or its photo |
| Ask about my foods | Your request, plus the names and macros of your saved foods |
| Rate my day | A summary of that day |
| Split import | The text you pasted |
| Saving a key | A request that lists the provider's models, to check the key works |

The starter foods need no key and are built into the app. The import screen also reads the list of extra food databases from this repository on GitHub.

Requests can be cancelled. Keys are kept in Android secure storage, are never included in backups, and need your fingerprint, face or screen lock to be shown in full.

## Building

Requires Flutter 3.47 or later. Only Android is supported.

```
flutter pub get
flutter run
```

Run the tests one file at a time, because the test files share a database:

```
flutter test -j 1
```

To release, bump `version` in `pubspec.yaml`, add a section for it to [CHANGELOG.md](CHANGELOG.md) and push a matching tag such as `v1.0.2`. The release workflow checks both, runs the tests, builds a signed APK and publishes the changelog section as the release notes. The app shows the same notes before updating and once after.

Release builds are signed with `android/key.properties` (`storeFile`, `storePassword`, `keyAlias`, `keyPassword`) when it exists, and with the debug key otherwise. That file and the keystore are not tracked.

See [docs/infra.md](docs/infra.md) for how data is stored.

### Starter foods

The starter list is `assets/food_dbs/starter.json.gz`, built from `tool/starter_foods/seed.csv` by `tool/starter_foods/build.py`. Nutrition comes from USDA FoodData Central SR Legacy (public domain) where a row has an `fdc_id`, and from estimates otherwise, mostly for regional dishes.

```
python tool/starter_foods/build.py --usda <folder with the SR Legacy CSV files>
```

The script also updates `food_dbs/index.json`, the catalog the app reads from GitHub. Add an entry there to offer another food database.

## License

GPL-3.0. See [LICENSE](LICENSE).
