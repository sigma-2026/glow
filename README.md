<div align="center">

<img src="docs/hero-banner.png" alt="Glow — Local-first personal health journal" width="100%">

<br><br>

**A calm, zero-account health journal where logging takes two seconds.**<br>
A meal is a photo. Sleep and water are two big Yes/No cards. Weight is a quick tap on the arrows.

[English](README.md) · [简体中文](README.zh-CN.md)

**MIT License** · **Flutter 3.50** · **17 Languages** · **Zero `INTERNET` Permission** · **[Download APK](#download-android-apk)**

</div>

<br>

## Why Glow?

Most health apps turn daily living into a spreadsheet — scanning barcodes, counting grams, nagging about broken streaks, and uploading your body data to someone else's cloud.

Glow goes the opposite way:

- **2-second logging, thumb-first**: Every action opens in a bottom sheet within easy reach. Photos are the primary path; no calorie math, no bloated forms.
- **No guilt, no streak anxiety**: Your windowsill herb grows by *cumulative logged days*. Miss a week? Nothing wilts, nothing resets, no coins disappear.
- **Truly private by architecture**: Glow does **not** request Android's `INTERNET` permission. No accounts, no telemetry, no cloud sync — your records and compressed photos never leave your phone.

## In Action

<p align="center">
  <img src="docs/demo.gif" alt="Glow walkthrough animation" width="92%">
</p>

## Screenshots

<table align="center">
  <tr>
    <td align="center" width="25%">
      <img src="docs/screenshots/home-light.png" alt="Home — Light Mode" width="100%"><br>
      <sub><b>Home · Light</b></sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/screenshots/home-dark.png" alt="Home — Dark Mode" width="100%"><br>
      <sub><b>Home · Dark</b></sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/screenshots/record-sheet.png" alt="Bottom Capture Sheet" width="100%"><br>
      <sub><b>Quick Capture Sheet</b></sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/screenshots/charts-dark.png" alt="Weight Trend Chart" width="100%"><br>
      <sub><b>Trends & Stats</b></sub>
    </td>
  </tr>
</table>

<p align="center">
  <img src="docs/screenshots/home-zh-dark.png" alt="Chinese Dark Mode with Planted Basil" width="24%">
  &nbsp;&nbsp;
  <img src="docs/screenshots/garden-picker.png" alt="Windowsill Herb Garden Picker" width="24%">
</p>

## The Windowsill Herb Garden

Log *anything* on a given day — a meal, a glass of water, a weigh-in — and your plant quietly grows one step closer to maturity. After **30 cumulative days**, it joins your herbarium and you pick the next herb.

<p align="center">
  <img src="assets/plants/basil_0.svg" width="76" alt="Day 0">&nbsp;&nbsp;&nbsp;
  <img src="assets/plants/basil_1.svg" width="76" alt="Day 3">&nbsp;&nbsp;&nbsp;
  <img src="assets/plants/basil_2.svg" width="76" alt="Day 10">&nbsp;&nbsp;&nbsp;
  <img src="assets/plants/basil_3.svg" width="76" alt="Day 19">&nbsp;&nbsp;&nbsp;
  <img src="assets/plants/basil_4.svg" width="76" alt="Day 30">
  <br>
  <sub><b>Basil</b> (0 → 3 → 10 → 19 → 30 days) · Plus <b>Mint</b> <img src="assets/plants/mint_4.svg" width="22" align="absmiddle"> and <b>Rosemary</b> <img src="assets/plants/rosemary_4.svg" width="22" align="absmiddle"></sub>
</p>

## Everything Inside

| Module | Log in a tap | Insights & Extras |
| --- | --- | --- |
| **Weight** | Arrow nudges or numeric input (0.1 kg precision) | Trend chart, range switch, goal progress |
| **Meals** | Camera (primary) / gallery / text across 5 meal types | Daily timeline, healthy-choice tags |
| **Exercise** | Photo / 1-tap check-in with optional note / text | Daily timeline & editable notes |
| **Sleep** | Two big Yes/No cards (target bedtime) | Completion rate & history grid |
| **Water** | Two big Yes/No cards (daily target) | Completion rate & history grid |
| **Fasting** | Custom window + manual start/end | Live status, history, auto-end on today's meal |
| **Overview & Share** | — | Calendar/list views, privacy-aware share cards |
| **Widgets & Backup** | 5 Android home widgets (direct SQLite) | Full ZIP backup, Excel export, one-tap wipe |

## Privacy by Default

| Question | Glow |
| --- | --- |
| Requires an account or sign-in? | **No** |
| Requests Android `INTERNET` permission? | **No** |
| Uploads data to any server or analytics SDK? | **No** |
| Android / iOS system cloud auto-backup? | **Disabled** ([details](docs/privacy-backup.md)) |
| Can you export and delete everything anytime? | **Yes** — full ZIP (data + photos) & Excel |

## Download (Android APK)

Signed release APKs are published on the repository's **Releases** page:

- **`arm64-v8a`** — recommended for almost all modern Android phones (smallest size)
- **`armeabi-v7a`** — older 32-bit Android devices
- **`x86_64`** — emulators & x86 tablets
- **`universal`** — works on any Android device if you're unsure

Each release includes `SHA256SUMS.txt` so you can verify your download.

## Build from Source

```bash
# Requires Flutter 3.50 (see BUILD.md)
flutter pub get
./tool/i18n/gen.sh          # Generates app_localizations*.dart & validates 17 ARBs
flutter run
```

Run checks and tests locally:

```bash
flutter analyze --no-fatal-infos
flutter test                # 114 unit & contract tests
```

<details>
<summary><b>Project Structure & Tech Stack</b></summary>

<br>

- **Flutter 3.50 / Dart 3.13+**, `flutter_riverpod`, `sqflite`, `flutter_image_compress`
- `fl_chart`, `table_calendar`, `flutter_animate`, `excel`, `syncfusion_flutter_xlsio`
- Native Kotlin Android home widgets (`RemoteViews` reading the same local SQLite)
- Official `gen-l10n` across **17 languages** (including Arabic RTL & 2.5× font scaling)

```text
lib/
  core/            Theme tokens, router, shared providers, services, widgets
  data/            Core data models & repositories
  features/
    home/          Dashboard (herb garden, today summary, weight card)
    quick_record/  Bottom capture sheet & fast camera
    meal/ exercise/ sleep/ water/ weight/ fasting/
    data_overview/ charts/ share/ garden/ settings/
  l10n/            17 ARB files (generated Dart files are gitignored)
android/           Kotlin widgets, signing config, backup rules
ios/               Runner project & backup exclusion config
tool/              Release, i18n, and asset scripts
docs/              Architecture specs, privacy policy, publishing guide
test/              114 unit & contract tests
```

</details>

<details>
<summary><b>Release Workflow (Maintainers)</b></summary>

<br>

- **GitHub Actions**: Pushing a `v*` tag triggers [`.github/workflows/release.yml`](.github/workflows/release.yml) to build signed split-ABI + universal APKs, generate `SHA256SUMS.txt`, and publish the release (requires repo signing secrets).
- **Offline local signing**: Run `./tool/build_release.sh` then `./tool/publish_release.sh <tag>` (see [docs/github-publish.md](docs/github-publish.md)).

</details>

## Contributing, Security & License

- Contributions & translations are warmly welcome — see [CONTRIBUTING.md](CONTRIBUTING.md).
- Report security or data-integrity issues privately via [SECURITY.md](SECURITY.md).
- Licensed under the **[MIT License](LICENSE)** — please keep attribution (`sigmaliu` / `sigma-2026/glow`). Provided *AS IS* without warranty.

> **Third-party notice**: `syncfusion_flutter_xlsio` uses Syncfusion's commercial license. Downstream distributors should confirm their own licensing eligibility.
