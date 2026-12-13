# ExplainMyCode 0.1.0-beta.1

First beta for Android 7.0 or newer. Free, no account, no ads, no analytics.

## What you can do

- Paste a link to any public repository on github.com. The app reads it anonymously through the public GitHub REST API, without login or token, and suggests files worth studying. Binary, generated, very large and secret-looking files are skipped with a reason.
- Download only the files you pick. They stay on the phone and work offline, also after a restart.
- Study cards made on the phone from the text alone: recall a hidden line, name the condition that changes behaviour, explain a function before you see its body, find where a line belongs, summarize a documentation section. Your own range of lines can become a card too.
- Grade yourself (again, hard, know it, easy). Reviews come back after 10 minutes, the next day or 3, 7, 14 and 30 days. Sessions continue after closing the app.
- See a folder map and a graph of imports between stored files (Dart, Python, JavaScript, TypeScript, Go, Java, Kotlin, C, C++, Rust, C#, PHP, Ruby and others, found by text rules).
- Check for a newer commit, compare versions on the phone and get cards about what changed. Unchanged cards keep their schedule.
- Practise an interview: open questions with an optional spoken answer (up to 90 seconds) that you can replay or delete. Recordings never leave the phone.
- Search and filter cards, restore reported ones, follow your progress and streak.
- Export your own notes and grades as Markdown or JSON, without any code.
- Polish and English, light and dark theme, adjustable code size and wrapping, screen reader labels and large text support.

## Good to know

- Card generation uses text rules, not a compiler. Some cards may be weak; report them and they leave your sessions.
- GitHub allows about 60 anonymous requests per hour from one network. When the limit is reached the app says so and you can keep studying stored cards.
- Downloaded code is never run. Links open only github.com pages. No data is sent anywhere except the requests to api.github.com that you start.
- Checked with automated tests and release builds, not yet on a physical phone. Recording, playback and the system file picker are the parts most likely to need fixes.

## Install and update

This beta is installed outside Google Play: allow installing apps from your browser or file manager when Android asks. If you installed an earlier preview build, uninstall it first. Check the SHA-256 checksum published next to the APK before installing.
