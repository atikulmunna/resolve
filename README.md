# Resolve

[![Download APK](https://img.shields.io/badge/⬇_Download-APK_v2.0.1-34d399?style=for-the-badge&logo=android&logoColor=white)](https://github.com/atikulmunna/resolve/releases/download/v2.0.1/resolve-v2.0.1.apk)
[![Also on Uptodown](https://img.shields.io/badge/Also_on-Uptodown-3DB5FF?style=for-the-badge&logo=uptodown&logoColor=white)](https://resolve.en.uptodown.com/android)

**Resolve** is a streak timer for quitting one bad habit. From the moment you commit, a live clock counts up, and every clean day adds a ring to your own tree on true AMOLED black. If you relapse, the clock starts again and the tree keeps a scar, but every ring you earned stays. No feeds, no accounts, no noise.

> [!NOTE]
> Version 2 is on GitHub first. Until it reaches Uptodown, you get 1.0.0 there, with the earlier glass-dial design.

## Screenshots

<div align="center">
<table>
  <tr>
    <td><img src="assets/home.jpg" width="135" alt="Home: a tree of green rings above a count of 41 days" /></td>
    <td><img src="assets/craving.jpg" width="135" alt="Craving mode: breathing rings and a countdown" /></td>
    <td><img src="assets/letter-sealed.jpg" width="135" alt="A sealed letter to yourself: an envelope with a green seal of tree rings" /></td>
    <td><img src="assets/letter-opened.jpg" width="135" alt="A letter to yourself, opened during a craving" /></td>
    <td><img src="assets/journey-milestones.jpg" width="135" alt="Journey: 87 of 90 days clean, and the milestones" /></td>
  </tr>
</table>
</div>

## Reading the tree

- **A ring** is a clean day. The current streak is bright, earlier tries are quieter.
- **A red scar** is a relapse. Later rings grow around it.
- **A light** is a craving you beat. The stronger it was, the bigger the light.
- **The line around the edge** is the current minute.

Scars and lights sit at the time of day they happened, with midnight at the top and the day running clockwise, so your difficult hours become visible. Drag across the rings to see any day. When space runs out, the oldest days merge into weekly, four-week and then yearly rings.

## Features

- **Live streak timer:** days, hours, minutes and seconds since you committed. Already clean for a while? Set the day you stopped.
- **Craving mode:** one tap starts 4-7-8 breathing, with your own reason for quitting on screen. You can follow it with your eyes closed: a tap in your hand marks every change, two mean hold. When the craving has passed, you can note how strong it was and what set it off.
- **A letter to yourself:** write it on a good day and seal it. It opens only during a craving.
- **Danger hours:** once your history shows a pattern, Resolve can send a silent notification shortly before the hours that are usually hard. Off until you say yes.
- **Honest relapse logging:** log how you feel and what happened, right away or for an earlier date.
- **Days clean:** "87 of 90 days clean" instead of a success rate. A relapse costs you that one day, not the ones before it.
- **Milestones:** from the first day to a year, and every year after that.
- **Journey:** your record, your milestones, your hard hours on a 24-hour dial, what usually sets a craving off, and every try so far.
- **A picture to share:** this streak or your whole tree. It never contains your habit's name, your reason or your notes.
- **Home-screen widget:** your own tree with live seconds. Made larger, it also has a button straight into breathing. It never shows your habit's name.
- **Backup and restore:** save everything to a file and restore it on any Android phone with Resolve.

## Privacy

- **Everything stays on your phone.** No backend, no analytics, no sign-up, and the release build has no internet permission.
- **App lock:** open Resolve with your fingerprint, face or PIN. Breathing never needs unlocking.
- **Discreet icon:** your launcher can show a plain icon called "Rings" instead.
- **Quiet notifications:** they never mention your habit, a craving or a relapse.
- **Android's own backup** includes your data only when it is end-to-end encrypted with your screen lock. Otherwise nothing is uploaded.

## How it works

- **The streak is never a stored counter.** It is always `now() - startedAt`, in UTC, so it stays correct after a force-quit, a reboot or days without opening the app.
- **The tree is drawn once.** Finished rings are rendered into an image and reused. Each frame paints only what moves, all driven by one clock that stops in the background.
- **Your history is hard to lose.** The habit, relapses, cravings and your letter are saved together in one write, and the previous version is kept as a fallback. A damaged entry is skipped instead of taking the streak with it.
- **The widget counts on its own.** It is native Kotlin and works out the days from the same start time, so it doesn't need the app to be running. The app draws its tree two weeks ahead.
- **Fully offline.** Danger hours and everything in Journey are worked out on the phone each time.

## Tech stack

| Area | Tools |
|---|---|
| App | **Flutter (Dart)** |
| Native widget | **Kotlin**: `AppWidgetProvider`, `RemoteViews`, `Chronometer` |
| App lock | Android's own `BiometricPrompt` |
| Custom rendering | `CustomPainter`: growth rings, breathing rings, hour dial, shared picture |
| Persistence | `shared_preferences` |
| Notifications | `flutter_local_notifications` + `timezone` |
| Build | Gradle (Kotlin DSL) |

All fonts are bundled, so nothing is fetched at runtime.

## Build and run

```bash
flutter pub get
flutter run                                    # debug, on a connected device
flutter run --dart-define=SEED_DEMO=true       # the same, filled with sample data
flutter test
flutter build apk --release
```

Debug builds install as a separate app, "Resolve Demo", so they never touch the data in the real one. Release builds are signed with the key in `android/key.properties`, or with the debug key if that file is missing.

**Requirements:** Flutter 3.50 or later. The app runs on Android 7.0 and later, portrait only.

## Project structure

```
lib/
├── core/         streak and clean-day math, milestones, danger hours, app lock, notifications, widget
├── data/         storage, habit store, backup
├── models/       habit, relapse, craving, letter, mood
├── features/     home, craving, letter, relapse, journey, milestone, share, lock, create, onboarding, recovery
├── theme/        palette, typography
└── widgets/      shared components
android/app/src/main/kotlin/    home-screen widget, app lock, launcher icon
test/                           unit and widget tests
tool/app_icon.py                draws the app icon
```
