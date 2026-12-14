<p align="center"><img src="docs/assets/logo.png" alt="ExplainMyCode logo" width="112"></p>

# ExplainMyCode

<p align="center"><b><a href="https://github.com/PiotrSmola/ExplainMyCode/releases/download/v0.1.0-beta.2/explain-my-code-v0.1.0-beta.2.apk">⬇ Download the APK (0.1.0-beta.2)</a></b><br>
<a href="https://github.com/PiotrSmola/ExplainMyCode/releases/download/v0.1.0-beta.2/explain-my-code-v0.1.0-beta.2.apk.sha256">SHA-256 checksum</a> · <a href="https://github.com/PiotrSmola/ExplainMyCode/releases/latest">latest release</a> · Android 7.0 or newer</p>

> Beta, not yet tried on a physical phone: see [What has been tested](#what-has-been-tested).

Study the code of any public GitHub repository on your Android phone. Paste a link, pick the files you
want to understand and the app turns them into short exercises with spaced repetition. Cards are made on
the phone from the text alone and work offline once the files are downloaded. Polish and English, no
account, no ads, no analytics.

<p align="center"><img src="docs/screenshots/en_04_answer.png" alt="A card asking what a fragment does, with hints to check the answer and four grades" width="300"></p>

## Features

- **Any public repository** – paste a github.com link. The app reads it anonymously through the public
  GitHub REST API: no login, no token, no allow list.
- **File picker** – suggestions from different folders; binary, generated, very large and secret-looking
  files are skipped with a reason. Only the files you pick are downloaded, all from the same commit.
- **Cards** – recall a hidden line, name the condition, explain a fragment before you see it, find where a
  line belongs, summarize a documentation section, say what changed between versions, or turn your own
  range of lines into a card.
- **Spaced repetition** – grade yourself: again in 10 minutes, hard tomorrow, then 3, 7, 14 and 30 days.
  Sessions continue after closing the app.
- **Folder map and imports** – files, sizes and languages per folder, and a graph of imports between stored
  files, found by text rules for Dart, JavaScript, TypeScript, Python, C, C++, Rust, Ruby, PHP and
  Markdown links (Go, Java, Kotlin and C# show package names only).
- **Updates** – check for a newer commit, download only the changed files, compare versions on the phone
  and get cards about the changes. Unchanged cards keep their schedule.
- **Interview practice** – open questions with an optional spoken answer of up to 90 seconds that you can
  replay or delete.
- **Browse and track** – search and filter cards, restore reported ones, see your progress, streak and the
  reviews planned for the next 7 days.
- **Export** – your own notes and grades as Markdown or JSON, saved where you choose, never with code.
- **Look and feel** – light, dark and system themes; system, Polish or English language; code size and
  wrapping; screen reader labels and large text; layouts for phones in portrait and landscape, foldables
  and tablets (a side rail on wider screens; list and details side by side on a tablet in landscape or a
  half-open foldable, split at the hinge).

## Architecture highlights

- **Feature-first layers** – each feature in `lib/features` keeps `domain` (plain models and rules), `data`
  (drift and network repositories), `application` (Riverpod providers and use cases) and `ui`; `lib/core`
  holds shared infrastructure and never imports features.
- **Read-only, anonymous network layer** – one `HttpTransport` on `dart:io`: GET only, only
  `https://api.github.com`, no `Authorization` header or cookies, redirects only within that host, ETags,
  merged duplicate requests, cancel and timeouts, size limits (8 MiB tree, 100,000 entries, 256 KiB per
  file) and rate limits with the time to retry.
- **Pinned versions** – a project points at one commit and tree. An update switches the active version only
  when every changed file is stored; otherwise it stays partial and can be retried.
- **Heuristic card generator** – language-agnostic rules (bracket matching that skips strings and comments,
  indentation, Markdown headings, config sections) instead of a compiler. A card's ID is a hash of its
  repository, path, type and fragment, so moved but unchanged code keeps its schedule.
- **SQLite via drift** – projects, versions, sources by blob SHA, cards, reviews, sessions, notes and
  recordings in one schema. A session's queue is saved after every answer.
- **Heavy work off the UI thread** – big trees, long diffs and cards for large files are computed in
  background isolates.
- **Small Kotlin bridges** – recording and playback (`MediaRecorder`, `MediaPlayer`), saving exports through
  the Storage Access Framework without a storage permission, and opening links only on `github.com`.
- **Downloaded code is data** – it is never executed. READMEs are shown as plain text, without HTML, remote
  images or a WebView.

## Tech stack

| Area | Technologies |
|---|---|
| App | Flutter 3.50, Dart 3.14, Material 3 (`material_ui`) |
| State | Riverpod 2 |
| Storage | SQLite via drift, `sqlite3_flutter_libs`, `path_provider` |
| Network | `dart:io` `HttpClient`, public GitHub REST API |
| Platform | Kotlin channels for audio, saving files and opening links |
| Languages | `flutter_localizations`, `intl`, ARB files (PL, EN) |
| Quality | `flutter_test` (unit, widget, accessibility, layout and screenshot tests), `flutter analyze`, GitHub Actions |

## What has been tested

- **Automated** – 352 unit and widget tests: the GitHub client against a fake transport, card
  generation, the scheduler, sessions, updates and exports; Flutter's accessibility guidelines (48 dp
  targets, labels, contrast) in light and dark mode and with 200% text; layouts at eight window sizes, from
  a 344 dp Galaxy Z Fold cover screen to a 1280 dp tablet, with and without a hinge.
- **By hand** – 30 generated cards from Python, JavaScript and Go projects were rated, 29 of them useful.
  The app was also built for Linux and clicked through twice in windows sized like phones, a Galaxy Z Fold
  and tablets, in both themes and languages and with large text, against a local stand-in for the GitHub
  API built from public repositories. The first pass found 33 problems with tapping, layout and wording.
  The second found 26 of them fixed, six fixed only in part or not at all, and two new ones; these were
  fixed afterwards, apart from two cosmetic points left as they are. One more is listed under Limits.
- **Not yet on real hardware** – no physical phone, foldable or tablet has run this build. Recording and
  playback, the system file picker and updating an installed beta are the parts most likely to need fixes.

## Install the beta

The newest APK is on [Releases](https://github.com/PiotrSmola/ExplainMyCode/releases/latest) as
`explain-my-code-v….apk`, with a `.sha256` checksum next to it.

1. Download the APK and compare its SHA-256 checksum with the published one.
2. Open the file on the phone. If Android asks, allow installing apps from this source (the browser or the
   file manager you used).
3. Start ExplainMyCode and try the built-in example, which works offline.

Android 7.0 or newer is required. Betas are signed with a temporary key that changes with every release, so
a new one installs only after the previous one is uninstalled. Uninstalling removes your projects and progress; the export keeps a copy of your notes and
grades, but it cannot be imported back yet.

## Contributing

Scope lives in [docs/PLAN.md](docs/PLAN.md), the technical design in [docs/REALIZACJA.md](docs/REALIZACJA.md)
and the commands in [docs/WARSZTAT.md](docs/WARSZTAT.md) (all in Polish).

## Prerequisites

- Flutter 3.50.1 (Dart 3.14)
- Android SDK with platform 36, Java 21

## Quick start

```bash
git clone https://github.com/PiotrSmola/ExplainMyCode.git
cd ExplainMyCode
flutter pub get
flutter gen-l10n
dart run build_runner build
flutter run
```

## Development commands

```bash
# quality gate (runs in CI on every pull request): locked dependencies, generated code,
# formatting, analysis and all tests
bash tool/check.sh

# screenshots (EN/PL, dark, 200% text, landscape, Galaxy Z Fold, tablet) in build/screenshots
SCREENSHOTS=1 flutter test test/screenshots

# release APK, signed with the debug key unless APP_KEYSTORE is set
flutter build apk --release --no-pub
```

## Releases

Pushing a version tag publishes a release. The tag must match `pubspec.yaml`: version `0.1.0-beta.2+3` is
released by `v0.1.0-beta.2`.

```bash
git tag -a v0.1.0-beta.2 -m "ExplainMyCode 0.1.0-beta.2" <commit on main>
git push origin v0.1.0-beta.2
```

The Release workflow runs the quality gate, builds the APK, checks its version and signature and attaches
the APK with its `.sha256` file to a new GitHub release. With the `KEYSTORE_BASE64` and `KEYSTORE_PASSWORD`
repository secrets (optionally `KEY_ALIAS`, default `beta`, and `KEY_PASSWORD`) the APK is signed with that
key, so each release installs over the previous one. Without them it is signed with a temporary debug key
that changes with every release, so a new release installs only after the old one is uninstalled.

`tool/package.sh` builds the same APK locally with your own keystore (`APP_KEYSTORE`, `APP_KEY_PASSWORD`,
optionally `APP_KEY_ALIAS`), checks the certificate, the version and the checksum, and copies the APK with
its `.sha256` file to `artifacts/`. It never publishes anything. Keystores and passwords are never committed.

## Privacy

- Requests go only to `api.github.com`, and only when you add a repository, download files or check for an
  update. They carry no account, token or cookies.
- No analytics, ads or crash reporting service. Android backup is turned off. Notes, grades and recordings
  stay in the app's private storage until you export or delete them.
- The microphone is used only after you tap Record. Recordings are never uploaded or transcribed.
- Code belongs to its authors. Each project shows the repository's license; check it before reusing code.

## Limits

- Fragments are found by text rules, not a compiler, so some cards are weak. Report a card to hide it.
- GitHub allows about 60 anonymous requests per hour from one network. When the limit is reached the app
  says when to try again, and stored cards keep working.
- GitHub does not count a request whose answer has not changed, but the app remembers those answers only
  while it runs, so the first check after a restart is counted again.
- Files over 256 KiB are skipped. Repositories whose file list is too large are browsed folder by folder.
- Only public repositories on github.com: no private repositories, other hosts or ZIP import.

## Screenshots

| Add a repository | Project | Card |
|---|---|---|
| ![Add a repository](docs/screenshots/en_01_add_repository.png) | ![Project](docs/screenshots/en_02_project.png) | ![Card](docs/screenshots/en_03_question.png) |

| Find in file | Session summary | Cards |
|---|---|---|
| ![Find in file](docs/screenshots/en_05_find_in_file.png) | ![Session summary](docs/screenshots/en_06_summary.png) | ![Cards](docs/screenshots/en_07_cards.png) |

| Folder map | Progress | Settings |
|---|---|---|
| ![Folder map](docs/screenshots/en_08_folder_map.png) | ![Progress](docs/screenshots/en_09_progress.png) | ![Settings](docs/screenshots/en_10_settings.png) |

| Code, with your own card | Dependencies | Export |
|---|---|---|
| ![Code, with your own card](docs/screenshots/en_11_source.png) | ![Dependencies](docs/screenshots/en_12_imports.png) | ![Export](docs/screenshots/en_13_export.png) |

| Dark | Polish | 200% text |
|---|---|---|
| ![Dark](docs/screenshots/dark_01_answer.png) | ![Polish](docs/screenshots/pl_01_project.png) | ![200% text](docs/screenshots/text200_01_answer.png) |

| Galaxy Z Fold cover screen | Phone in landscape |
|---|---|
| ![Galaxy Z Fold cover screen](docs/screenshots/fold_cover_01_answer.png) | ![Phone in landscape](docs/screenshots/landscape_01_answer.png) |

| Galaxy Z Fold half open | Tablet |
|---|---|
| ![Galaxy Z Fold half open](docs/screenshots/fold_half_open_01_cards.png) | ![Tablet](docs/screenshots/tablet_01_projects.png) |

[Roadmap (PL)](docs/PLAN.md) · [Implementation guide (PL)](docs/REALIZACJA.md) · [Build guide (PL)](docs/WARSZTAT.md) · [Release notes](docs/release-notes.md)
