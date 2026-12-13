# ExplainMyCode

Study the code of any public GitHub repository on your Android phone. Paste a link, pick the files you want to understand and the app turns them into short exercises with spaced repetition. Cards are made on the phone from the text alone and work offline once the files are downloaded.

No APK has been published yet.

<p>
  <img src="docs/screenshots/project.png" width="200" alt="Project with its study files and cards">
  <img src="docs/screenshots/explain-card.png" width="200" alt="A card asking what a function does, with self-check hints">
  <img src="docs/screenshots/locate-card.png" width="200" alt="A card asking which part of the file contains a line">
  <img src="docs/screenshots/progress.png" width="200" alt="Progress with reviews planned for the next days">
</p>

## Features

- Any public repository on github.com, read anonymously through the public REST API: no login, no token, no allow list.
- File picker with suggestions; binary, generated, very large and secret-looking files are skipped with a reason.
- Card types: recall a hidden line, name a condition, explain a function before seeing its body, find where a line belongs, summarize a documentation section, cards about what changed between versions, and your own line ranges.
- Spaced repetition: again in 10 minutes, hard tomorrow, then 3, 7, 14 and 30 days. Sessions survive closing the app.
- Folder map and a graph of imports between stored files, found by text rules for common languages.
- Updates: check for a newer commit, compare versions on the phone, keep the schedule of unchanged cards.
- Interview practice with an optional spoken answer that stays on the phone.
- Search, filters, reported cards, progress and streak, export of your own notes and grades without code.
- Polish and English, light and dark theme, adjustable code size, screen reader labels, large text.

## Privacy and limits

- Downloaded code is never executed; READMEs are shown as plain text. Requests go only to api.github.com and only when you start them.
- No account, analytics or ads. Notes, grades and recordings stay on the device until you export or delete them.
- Fragments are found by heuristics, not a compiler, so some cards are weak; report them to hide them.
- GitHub allows about 60 anonymous requests per hour from one network. Stored cards keep working when the limit is reached.
- Android 7.0 or newer.

## Status

Beta. Checked with unit and widget tests, accessibility checks (tap targets, labels, contrast, 200% text) and release builds. Not yet tried on a physical phone. Details in the [release notes](docs/release-notes.md).

## Build

Use Flutter 3.50.1, Dart 3.14 and JDK 21 with the Android SDK.

    bash tool/check.sh
    flutter build apk --release --no-pub

Signed betas are built with `tool/package.sh` and your own key, see the build guide.

[Roadmap (PL)](docs/PLAN.md) · [Implementation guide (PL)](docs/REALIZACJA.md) · [Build guide (PL)](docs/WARSZTAT.md) · [Release notes](docs/release-notes.md)
