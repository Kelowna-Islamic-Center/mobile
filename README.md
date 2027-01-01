# Kelowna Islamic Center Flutter Mobile App

The KIC Mobile App is a public facing Flutter-based application used by Kelowna Islamic Center community members to see prayer times on thier phones.

The full documentation for this repository can be found on the [**Official Documentation Website**](https://kelowna-islamic-center.github.io/documentation/kiosk-app/).

[![Read the Documentation](https://img.shields.io/badge/Read%20the%20Full%20Documentation-4CAF50?style=for-the-badge)](https://kelowna-islamic-center.github.io/documentation/mobile-app/)

## Contents

- [Features](#features)
- [What This Branch Adds](#what-this-branch-adds)
  - [1. Athan reminders and flip clock](#1-athan-reminders-and-flip-clock)
    - [Where to find it](#where-to-find-it)
    - [Test build](#test-build)
  - [2. Galaxy Watch app](#2-galaxy-watch-app)
- [Prerequisites](#prerequisites)
- [Getting Started](#getting-started)
- [Environment Setup](#environment-setup)
- [Build & Distribution](#build--distribution)
- [Project Source Structure](#project-source-structure)
- [License](#license)

## Features

- Fully Cross-platform (Android & iOS)
- Real-time synchronized masjid announcements
- Cloud messaging enabled announcement notifications
- Locally scheduled platform native Athan & Iqamah reminder notifications
- Fully internationalized with multi-language support (Current full Arabic and English support)
- Admin tools for creating and editing announcements
- Offline support for devices with limited connectivity

## What This Branch Adds

This is the `add-flipclock-reminders-galaxyWear` branch of a personal fork. It isn't part of the official app. Most of the additions are for Android only.

There are two parts. They began as two branches:

1. Athan reminders and flip clock, from `athan-reminders-and-flip-clock`
2. Galaxy Watch app, from `add-flipclock-reminders-galaxyWear`

`add-flipclock-reminders-galaxyWear` contains both, and all new work happens there. So work on part 2 also updates part 1. The branch `athan-reminders-and-flip-clock` no longer changes.

### 1. Athan reminders and flip clock

**Athan alerts and reminders**

- A reminder a chosen number of minutes before the athan, the same for all prayers or different for each
- A reminder before Jumuah. On Fridays it replaces the one before Duhr.
- A reminder never interrupts an athan that is playing. It comes without sound then.
- A pause for an hour, until tomorrow, 3 days or a week, in the settings and in the menu of the wall clock. The main screen and the wall clock show until when. The alerts come back by themselves.
- Athan and reminder can be turned on or off for each prayer, in the settings or with the icons beside the prayer times
- One athan sound for all prayers, or a different one for each
- An own audio file for each athan and for the reminder
- Alarm or notification volume for each. The alarm volume also works while the device is muted.
- A stop button in the app while a sound plays

![The wall clock with the prayer times, the moon phase and the Hijri date](docs/screenshots/wall-clock.jpg)

**Prayer times**

- A warning when the times on the screen aren't those of today, for example "Times from Dec 28. Connect to the internet."
- The time left until iftar, from Fajr to Maghrib. Choose *Off*, *Ramadan only* or *Always* in the settings under *General*.
- Both are on the prayer screen and on the wall clock

**Settings page**

- Divided into sections that open and close: general, athan, reminder, iqamah and announcements, wall clock, information

![The settings page with its sections closed, and with the reminder section open](docs/screenshots/settings.jpg)

**Wall clock, for a tablet in landscape**

- A flip clock beside the prayer times. Choose it in the settings under *Wall clock (landscape)*, *Landscape design*.
- A black background, the default picture or an own picture
- The moon phase and the Hijri date. The date changes at Maghrib and can be corrected by a day, in the settings under *General*. The correction also moves Ramadan for the iftar countdown.
- Options for the time format, seconds, date and iqamah times
- Dims at night. It's off until you choose one of these:
  - *Fixed hours*: from 10 PM to 6 AM, or your own times
  - *Isha to Fajr*: starts 30 minutes after Isha, or 0 to 120 minutes
- A slider sets how dark. The first tap in the dark only makes the screen bright, for 30 seconds. It's also bright while an athan or reminder plays.
- Dimming never makes the screen brighter than the brightness set on the device. With adaptive brightness on, some devices could be darker without it.

Most of it can be changed with a tap on the wall clock itself. The same options are in the settings under *Wall clock (landscape)*. The hours for dimming are only there, under *Night*.

| Tap on | What it does |
| --- | --- |
| The clock | Shows the choices for it: size, text color, background color and its transparency, seconds and date on or off, dimming at night |
| *Athan* above the prayer times | Shows the choices for the prayer times: left or right of the clock, text color, transparency, iqamah times, moon and Hijri date on or off |
| The next prayer | Shows the colors for it |
| The moon or the Hijri date | Shows the choices for them: above or below the prayer times, size up to extra large, on or off |
| Anywhere else | Shows the menu, also to pause the alerts, and the icons to turn the athan and the reminder of each prayer on or off |

![The choices for the clock, with other colors and an extra large moon](docs/screenshots/wall-clock-choices.jpg)

The other screens support landscape as well.

#### Where to find it

- `lib/services/prayer_alert_scheduler_service.dart` – Decides which alerts are due and schedules them
- `lib/services/alert_pause_service.dart` – The pause
- `lib/services/athan_alarm_service.dart` – Connection to the native alarms
- `packages/athan_alarm/` – Native Android alarms and sound playback, also after a restart
- `lib/services/kelowna_timezone.dart` – Kelowna's time. It stays at UTC-7 all year since March 2026, which older time zone data doesn't know.
- `lib/sections/wall_clock/` – The wall clock. `night_schedule.dart` decides when it is night.
- `lib/services/screen_dimmer.dart` – How dark the screen is at night
- `lib/sections/prayer/times_warning.dart` and `iftar_countdown.dart` – When the warning and the iftar countdown show

#### Test build

GitHub builds an APK for testing after each push to `add-flipclock-reminders-galaxyWear`, except when only the watch app changed. It installs on Android 8 or newer.

- **Download:** [kelowna-prayer-times-with-flipclock.apk](https://github.com/engasa/Kelowa-Prayer-Times-mobile/releases/download/test-builds/kelowna-prayer-times-with-flipclock.apk). The address is always the same, and you don't need to sign in. The [release page](https://github.com/engasa/Kelowa-Prayer-Times-mobile/releases/tag/test-builds) says from which commit it is.
- Every build is signed with the same [permanent key](wear/README.md#permanent-key), so a new version installs over the last one. A version from before December 31, 2026 has another key: uninstall it once.

The test build uses placeholder Firebase files (see `.github/`), so prayer times and alerts work, but announcements, admin sign-in and changing the language in the app don't. It can't be used for the Play Store, or to update the app from there: uninstall that one first.

### 2. Galaxy Watch app

A standalone Wear OS app in the `wear/` folder, written in Kotlin. It doesn't need a phone. See [wear/README.md](wear/README.md) for what it does, and how to download, install and build it.

- Next prayer with a countdown, the times of the day and the Hijri date
- Athan and reminder on or off for each prayer, with vibration or sound. Each prayer has its own reminder time.
- Alerts can be paused for an hour, until tomorrow, for 3 days or for a week
- The time left until iftar, and a warning when the times are old
- A tile with a countdown and the five times of the day
- Three complications for the watch face: the past athan, the next athan and the countdown to it

## Prerequisites

- [Flutter SDK](https://docs.flutter.dev/get-started/install) (latest stable)  
- Firebase project configured with:  
  - Cloud Messaging
  - Firestore
  - Authentication (for admin tools)

## Getting Started

Clone the repository and install dependencies:

```bash
git https://github.com/Kelowna-Islamic-Center/mobile
cd mobile
flutter pub get
````

Run the app in debug mode:

```bash
flutter run
```

## Environment Setup

Add a `.env` file or configure `firebase_options.dart` with your Firebase project credentials using the FlutterFire CLI:

```bash
flutterfire configure
```

## Build & Distribution

For Android:

```bash
flutter build apk --release
```

For iOS:

```bash
flutter build ios --release
```

For more details, see [Building & Distribution Documentation](https://kelowna-islamic-center.github.io/documentation/mobile-app/development/building/).

## Project Source Structure

- `assets` - App assets
- `android` - Android build configuration files and platform native support
- `ios` - iOS build configuration files
- `fonts` - App wide fonts
- `lib/sections/` – UI controllers (business logic)
- `lib/structs/` – Models and structures
- `lib/services/` – Background Services
- `packages/athan_alarm/` – Native Android alarms and sound playback
- `docs/screenshots/` – Pictures for this file
- `test/` – Automated tests, run with `flutter test`
- `lib/l10n` - Localization files for per language translations
- `lib/locales/` - Locale provider for app wide locales
- `lib/theme/` – Theme providers for app wide theming

## License

GPL-v3

The moon picture (`assets/images/moon.jpg`) is by NASA's Scientific Visualization Studio.
