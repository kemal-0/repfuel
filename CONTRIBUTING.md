# Contributing

Issues and pull requests are welcome. For larger changes, open an issue first so we can agree on the approach.

## Setup

Requires Flutter 3.47 or later. Only Android is supported.

```
flutter pub get
flutter run
flutter test
```

[docs/infra.md](docs/infra.md) describes how data is stored and which network requests the app makes.

## Pull requests

- Keep each pull request to one change, with tests where it makes sense.
- `flutter analyze` and `flutter test` must pass.
- Use short conventional commit messages, such as `feat: add rest day targets` or `fix: keep units when editing`.
- Add user-facing changes to [CHANGELOG.md](CHANGELOG.md), written for people who use the app.

## Versions and tags

Releases use `vMAJOR.MINOR.PATCH` tags, matching `version` in `pubspec.yaml` without the `v`.

- **Patch** (`v1.2.1`): bug fixes only.
- **Minor** (`v1.3.0`): new features. Existing data keeps working.
- **Major** (`v2.0.0`): a change that breaks something users depend on, such as dropping support for older backups or Android versions.

The Android version code is built from the version (`1.2.3` becomes `10203`). Minor and patch must stay below 100, and versions can't have suffixes such as `-beta`.

To release, bump `version`, add a matching section to `CHANGELOG.md`, commit, and push the tag. The release workflow refuses a tag that doesn't match `pubspec.yaml` or has no changelog section. It then builds the signed APK and publishes that changelog section as the release notes. Tags are never moved or reused: a bad release gets a new patch version.
