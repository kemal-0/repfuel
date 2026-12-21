# Repfuel

An Android app for people who lift. It logs meals with AI-estimated macros, runs your training split set by set, and tracks your progress.

Your data lives on your phone. AI is optional and uses your own Claude or OpenAI key. With your own [Repfuel server](https://github.com/kemal-0/repfuel-server), AI apps like Claude or ChatGPT can answer questions about your data.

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

Download the APK from [Releases](../../releases). The app checks for new releases daily, and updates keep your data.

## Features

- **Food:** your own food database with variants and photos, plus about 1000 starter foods to import. Log in grams, ounces, cups or pieces, and save meal presets.
- **AI:** photograph or describe a meal and review each food before it's logged. AI can also fill in new foods, rate your day and turn a pasted split into a program.
- **Goals:** calorie and protein targets for cutting, maintaining or bulking, rest-day targets, streaks and a calendar.
- **Training:** a weekly split with guided workouts, a rest timer, suggested weights, workout summaries and full history.
- **Tracking:** weight trend with a goal date, body measurements, home screen widgets and encrypted backups.
- **Your own server:** sync a copy to a server you host. Claude, ChatGPT and other MCP apps can then read it.

## More

- [Contributing](CONTRIBUTING.md)
- [How data is stored and what the app sends](docs/infra.md)

## License

GPL-3.0. See [LICENSE](LICENSE).
