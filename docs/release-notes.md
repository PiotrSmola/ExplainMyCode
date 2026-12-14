# ExplainMyCode 0.1.0-beta.2

Beta for Android 7.0 or newer. Free, no account, no ads, no analytics. It follows the 0.1.0-beta.1 test
build, which was shared for a phone trial and not published.

## What you can do

- Paste a link to any public repository on github.com. The app reads it anonymously through the public GitHub REST API, without login or token, and suggests files worth studying. Binary, generated, very large and secret-looking files are skipped with a reason.
- Download only the files you pick. They stay on the phone and work offline, also after a restart.
- Study cards made on the phone from the text alone: recall a hidden line, name the condition that changes behaviour, explain a fragment before you see it, find where a line belongs, summarize a documentation section. Your own range of lines can become a card too.
- Grade yourself (again, hard, know it, easy). Reviews come back after 10 minutes, the next day or 3, 7, 14 and 30 days. Sessions continue after closing the app.
- See a folder map and a graph of imports between stored files, found by text rules.
- Check for a newer commit, compare versions on the phone and get cards about what changed. Unchanged cards keep their schedule.
- Practise an interview: open questions with an optional spoken answer (up to 90 seconds) that you can replay or delete. Recordings never leave the phone.
- Search and filter cards, restore reported ones, follow your progress and streak.
- Export your own notes and grades as Markdown or JSON, without any code.
- Light, dark or system theme; Polish, English or the system language; adjustable code size and wrapping; screen reader labels and large text support.

## New since the test build

- **Tablets and foldables** – on wider screens, like an opened Galaxy Z Fold or a tablet, a navigation rail replaces the bottom bar. In windows at least 840 dp wide, like a tablet in landscape, projects and cards open beside their list; a half-open foldable splits them at the fold. Text, lists and code keep a readable width. Phones in landscape show one pane with the rail.
- **Study sessions** – ending a session asks first, an unfinished session can be continued or replaced, and reporting a card can be undone. Grade buttons say when the card comes back, in a 2×2 grid that stays readable with large text. Due counts follow midnight and coming back to the app. Deleting a project or a file takes its cards out of an unfinished session.
- **Your own cards** – lines that already have cards are not added twice. The code view selects lines with a long press and follows the code size and wrapping settings.
- **Downloads and updates** – both show progress and can be cancelled. An update that cannot finish keeps the previous version, says why and can be retried. Files removed to save space can be downloaded again.
- **Links to a file** – a github.com link to a file selects that file in the picker, or says why it cannot.
- **Compare versions** – starts from the version you study, also after an update that could not finish.
- **Network** – timeouts, size limits and retries for GitHub's busy replies; a cancel stops a stalled download at once and leaves nothing behind. An update that meets a missing file keeps the previous version and tries again next time.
- **Smaller things** – deleting a project asks first and confirms when done; a failed export says so; the theme and language apply before the first frame, so a dark theme never flashes light; language names are shown in the app's language; Polish one-letter words no longer end a line; a screen reader announces the "Add a public repository" title as a heading, apart from the link field.

## Good to know

- Card generation uses text rules, not a compiler. Some cards may be weak; report them and they leave your sessions.
- GitHub allows about 60 anonymous requests per hour from one network. When the limit is reached the app says so and you can keep studying stored cards.
- Downloaded code is never run. Links open only github.com pages. No data is sent anywhere except the requests to api.github.com that you start.
- Checked with 352 automated tests, two click-throughs of a desktop build in phone, foldable and tablet window sizes, and release builds. Not yet tried on a physical phone, foldable or tablet. Recording, playback and the system file picker are the parts most likely to need fixes.

## Install and update

This beta is installed outside Google Play: allow installing apps from your browser or file manager when Android asks. Check the SHA-256 checksum published next to the APK before installing. Earlier test builds were signed with a different key, so uninstall them first; uninstalling deletes their projects and progress.
