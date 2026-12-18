# Contributing to Glow

Thank you for your interest in improving Glow! Every contribution — bug fixes, UI polish, documentation, and translations — is welcome.

## Development Setup

1. Install **Flutter 3.50** (see [BUILD.md](BUILD.md) for version notes).
2. Fork and clone the repository:
   ```bash
   git clone https://github.com/<your-username>/glow.git
   cd glow
   ```
3. Install dependencies and generate localization files:
   ```bash
   flutter pub get
   ./tool/i18n/gen.sh
   ```
   > Generated `lib/l10n/app_localizations*.dart` files are intentionally gitignored. Always run `./tool/i18n/gen.sh` before running `flutter analyze` or `flutter test`.
4. Run the app:
   ```bash
   flutter run
   ```

## Before Opening a Pull Request

Run both checks locally and ensure they pass:

```bash
./tool/i18n/gen.sh
flutter analyze --no-fatal-infos
flutter test
```

## Architecture & Conventions

- **Feature-first layout**: Place feature UI under `lib/features/<name>/presentation/`, state/providers under `providers/`, and pure domain logic under `logic/` so it stays easily unit-testable.
- **No direct repository calls from UI**: Pages and widgets should interact with data through Riverpod providers (shared providers such as `daily_summary_provider.dart` live in `lib/core/providers/`).
- **Keep files focused**: If a page grows large, split private sub-widgets into a sibling `widgets/` directory (e.g. via `part` / `part of` or standalone widgets).
- **Data refresh contract**: If you add a new `FutureProvider` that caches database state, register it in `lib/core/providers/data_refresh.dart`. The contract test `test/data_refresh_test.dart` enforces this so backup import and wipe never leave stale UI data.
- **Offline-first privacy**: Do not add `INTERNET` permission, analytics SDKs, or remote network calls.

## Translations (17 Languages)

Glow manages all UI copy via ARB files in `lib/l10n/`.

1. Edit the relevant `.arb` file(s).
2. Run `./tool/i18n/gen.sh` (which runs `tool/i18n/check_arb.py` to verify placeholders and keys across languages).
3. Test RTL layout visually when updating Arabic (`ar`).

## Submitting Changes

- Keep PRs focused on a single fix or feature.
- Explain *why* the change is needed, and attach before/after screenshots for UI changes (light and dark mode if relevant).
- Commit messages follow a concise Conventional Commits style (`feat:`, `fix:`, `refactor:`, `docs:`, `test:`).
