# Kelowna prayer times for Galaxy Watch

A standalone Wear OS app that shows the Kelowna prayer times and alerts you. It doesn't need a phone. It is made for the Galaxy Watch 5 and works on Wear OS 3 and newer (Android 11 to 16).

## Contents

- [What it does](#what-it-does)
- [Install on a watch over Wi-Fi](#install-on-a-watch-over-wi-fi)
  - [Recommended: always open the alert screen](#recommended-always-open-the-alert-screen)
  - [If the update is refused](#if-the-update-is-refused)
- [Main screen](#main-screen)
- [Settings](#settings)
- [Tile and complications](#tile-and-complications)
- [How alerts work](#how-alerts-work)
  - [Pause](#pause)
  - [Without permission](#without-permission)
  - [Test the alerts](#test-the-alerts)
- [How the prayer times are fetched and kept](#how-the-prayer-times-are-fetched-and-kept)
  - [Dates and time zone](#dates-and-time-zone)
- [How the code is organised](#how-the-code-is-organised)
- [Build and test](#build-and-test)
  - [Screenshot tests](#screenshot-tests)
  - [Test on simulated watches](#test-on-simulated-watches)
  - [Build on GitHub](#build-on-github)
  - [Permanent key](#permanent-key)
  - [Sign an APK on your own computer](#sign-an-apk-on-your-own-computer)

## What it does

- Main screen with the next prayer and a countdown, and below it today's times. On Fridays with Jumuah
- The Hijri date, and a countdown to iftar in Ramadan
- Settings, in English or Arabic
- The times are saved for offline use
- Athan and reminder alerts with vibration or sound, also after a restart. Each prayer has its own reminder time
- Alerts can be paused for an hour, until tomorrow, for 3 days or for a week
- A tile with the next prayer, a countdown and the five times of the day
- Three complications for the watch face: **Past athan**, **Next athan** and **Countdown to athan**
- A page to test the alerts

## Install on a watch over Wi-Fi

You need `adb` on your computer. It is part of the [Android SDK Platform-Tools](https://developer.android.com/tools/releases/platform-tools). The computer and the watch must be on the same Wi-Fi.

Menu names can differ a little between watch versions.

1. On the watch, open **Settings > About watch > Software information** and tap **Software version** seven times. This turns on developer mode.
2. Open **Settings > Developer options** and turn on **ADB debugging**, then **Wireless debugging**.
3. In **Wireless debugging**, tap **Pair new device**. The watch shows a code, an IP address and a pairing port. Use them on the computer, and type the code when asked:

   ```bash
   adb pair WATCH_IP:PAIRING_PORT
   ```

4. Go back to the **Wireless debugging** screen. It shows the same IP address with a **different port**. Connect to that one:

   ```bash
   adb connect WATCH_IP:PORT
   ```

5. Download [kelowna-prayer-times-watch.apk](https://github.com/engasa/Kelowa-Prayer-Times-mobile/releases/download/test-builds/kelowna-prayer-times-watch.apk) and install it from the folder it is in.

   ```bash
   adb install -r kelowna-prayer-times-watch.apk
   ```

6. Turn **Wireless debugging** off again. It drains the battery.

You pair only once. For the next version, repeat steps 4 to 6. The port can change each time.

If `adb` reports more than one device, add `-s WATCH_IP:PORT` after `adb`.

### Recommended: always open the alert screen

This lets the app open the alert screen by itself when an alert starts. Without it, some watches show only a dot for a new notification, and you have to swipe up to reach **Stop**. The watch has no setting for it. Run the command once while the watch is connected, after step 5:

```bash
adb shell appops set com.kelownamasjid.kelowna_islamic_center.wear SYSTEM_ALERT_WINDOW allow
```

Android calls this permission "display over other apps", but the app never does that. Updates keep it; after you uninstall the app, run the command again.

### If the update is refused

If `adb` shows `INSTALL_FAILED_UPDATE_INCOMPATIBLE`, the installed version is signed with another key. This happens once when changing to the [permanent key](#permanent-key). Without a permanent key it can happen again and again, because GitHub deletes the test key after about a week without a build. Uninstall the app first, then install it again. This deletes its settings.

```bash
adb uninstall com.kelownamasjid.kelowna_islamic_center.wear
```

## Main screen

- The countdown shows minutes, and seconds in the last minute. The ring fills from the previous prayer to the next.
- On Fridays it counts down to Jumuah instead of Duhr.
- In summer, Isha can be after midnight. The list then stays on the evening before until Isha has come.
- The Hijri date is below the clock, and with the year above the list. It is from the Umm al-Qura calendar, as in the mobile app, and changes at Maghrib. The table in `time/HijriDate.kt` ends with the year 1500 (2077).
- Below the countdown there are up to three lines, only when they are needed. With three, the Hijri date makes room:
  1. In yellow, if the times aren't the right ones for today: the saved times are from another date, or Asr is still for the other calculation. The list says it too. It goes away after an update.
  2. Until when the alerts are paused: the time, or the date if it is more than a day. Tap it to change that.
  3. The countdown to iftar, from Fajr until Maghrib. It gives way to the other two. When Maghrib is the next prayer, there is no second countdown: the large one is for iftar too, and the line below it says "Iftar at" instead of "at".
- The small time at the top is the watch's own clock. Prayer times are always in Kelowna's time. If the two differ, a line above the list says "Times are in Kelowna time". This happens while you travel, and in winter if the time zone data on the watch is old. The countdown is still right.
- **While the display is dimmed:** on Wear OS 6 and newer the app stays visible. It then changes about once a minute, shows whole minutes instead of seconds, and draws only thin lines for the ring and the next prayer. On older versions the watch shows a blurred picture of the app with the time. When you raise your wrist, the countdown is right again at once.

## Settings

Scroll down on the main screen, below today's times. **Pause alerts** comes first, see [below](#pause). Changes are saved at once. Swipe right to go back.

| Setting | Choices | At first |
| --- | --- | --- |
| Athan | On or off for each prayer | All on |
| Reminder | For each prayer and for Jumuah: off, or 5, 10, 15, 20, 30, 45 or 60 minutes before | All off |
| Alert type | Vibrate or sound, for athan and reminder | Vibrate |
| Calculation | Hanafi or Hanbali. Only changes Asr, and needs a connection | Hanafi |
| Iftar countdown | Off, Ramadan only or always | Ramadan only |
| Hijri date | A day earlier, as calculated or a day later. Also decides when Ramadan is | As calculated |
| Language | The watch's language, English or Arabic | The watch's language, or English if it is neither |

- Shurooq has no alert. On Fridays the athan is at Duhr, not at Jumuah, so the switch for Duhr counts.
- On Fridays there is no reminder before Duhr, but one before Jumuah. The entry for Jumuah does nothing on other days.
- The first version had one reminder time for all prayers. After the update every prayer has that time, and Jumuah is on if Duhr was.
- If Android doesn't allow something that alerts need, a yellow button shows above the settings while an alert is on. Tap it to open the watch's setting for it.

## Tile and complications

- **Tile:** swipe from the watch face to the end of the tiles, add a tile and choose **Next prayer**. It shows the next prayer, the time left and the five times of the day. On Fridays Jumuah takes the place of Duhr.
- **Complications:** hold the watch face, customize it, tap a place for a complication and choose **Past athan**, **Next athan** or **Countdown to athan**. They show athans, so on Fridays it is Duhr. Most places show the time without AM or PM. They show no warning when the saved times are old. A tap opens the app, which does.
- **Countdown to athan** shows the time left, and where the watch face has room also the name of the prayer, an icon and a ring that fills up from the last athan to the next.
- A yellow warning sign on the tile means that the times aren't the right ones for today, for example after more than a day without a connection, or while Asr is still for the other calculation. It goes away after an update.
- Tap any of them to open the app.

The watch gets the next 48 hours at once and changes them at the prayer by itself. The app also asks for an update at every prayer and when the times, the language or the clock change. This works with all alerts off. Some watch faces only use these updates.

The watch counts down by itself, without waking the app:

- **Tile:** this needs a watch with a newer version of tiles. An older one shows the tile without the countdown. If the watch's language is Arabic, some watches write the countdown with Arabic digits.
- **Countdown to athan:** the watch face writes the time left, in the language of the watch. If that is English it is "1h 24m". Other languages are too long for hours and minutes, so there it is "in 1:24", with the "in" in the language of the app.
- **Ring:** the watch face gets 20 steps from each athan to the next. For watch faces that can't use them, the watch also asks the app for the ring about every 30 minutes.

If they ask you to open the app, there are no saved times, or the app couldn't update them for two days, for example after a force stop.

## How alerts work

- The app plans the alerts of the next 48 hours and saves this plan. It plans again after every alert and prayer, and whenever the times or the settings change.
- Each alert has an alarm of the kind that alarm clock apps use, because Android delays it least while the watch saves battery. The watch may show it as the next alarm.
- The app also wakes at every prayer without an alert, to keep its times up to date.
- The alarms only wake the app. What it does then comes from the saved plan, so an alert doesn't come twice.
- After a restart, an app update or a change of the clock, the app sets its alarms again. This works before the watch is unlocked.
- If the watch was off or busy, an alert still comes up to 10 minutes late. After that it is skipped. If several are due, only the latest comes.
- A reminder never interrupts an athan, also if both are due at once. It then shows only as a quiet notification. An athan does replace a reminder.

| Alert | Vibrate | Sound |
| --- | --- | --- |
| Athan | 30 seconds | The athan once, about 3 minutes |
| Reminder | Twice, briefly | The watch's notification sound, at most 10 seconds |

The sound uses the alarm volume. If that is 0 or the sound can't be played, the watch vibrates instead. A reminder shows for 15 seconds, then a quiet notification stays until the athan or Jumuah.

When an alert starts, the display turns on and there is a notification with a **Stop** button (**OK** for a reminder). Depending on the watch, the notification shows at once, or you have to swipe up on the watch face. On some watches the alert screen opens instead. It always opens if you allow it with [this command](#recommended-always-open-the-alert-screen). If the Prayer Times app itself is open, the alert shows in it.

While the alert is on the screen, its notification is a quiet one. Otherwise the watch would show it over the **Stop** button for a moment. If the alert screen hasn't opened after 3 seconds, the app posts a normal one.

If the display is still off after 2 seconds, the app turns it on itself. Android 13 doesn't let it, so there the display may stay off until you raise your wrist.

Wear OS shows a notification at once only if it has a sound or a vibration. That is why the alerts' notification channel has a vibration of 1 ms, although the app does the real vibration itself. Android can't change a channel that exists, so changing its sound or vibration needs a new channel id.

### Pause

- A pause leaves out every athan and reminder whose own time is before its end. It doesn't change the switches, and it doesn't stop an alert that is already running. Test alerts still come.
- The alerts after the end are planned like all others, so they come back without opening the app, also after a restart.
- **1 hour** ends at a whole minute, and **Until tomorrow** at midnight in Kelowna.
- A pause doesn't count before its start, except in the 10 minutes before it, for small corrections of the clock. So if the clock was ahead when you paused and is right again, the alerts come back at once. When the time of that pause comes, alerts can be left out, but only for its length.

### Without permission

- **Notifications off:** alerts still vibrate or play, but the watch may not show them. Open the app to stop the alert.
- **Alert screen not allowed to open by itself** (Android 14 and newer): there is only the notification with its button, unless you used [this command](#recommended-always-open-the-alert-screen).
- **Exact alarms off** (only possible on Android 12): alerts can be late, and there is only a notification that vibrates.

If the app is force-stopped in the watch's settings, Android removes its alarms. Open the app once to set them again.

### Test the alerts

Open the app and scroll down to **Test alert**.

- **Athan now** and **Reminder now** show the alert at once.
- **Athan in 1 minute** and **Athan in 15 minutes** set a real alarm. Use the longer one, leave the app and let the screen turn off, to see whether the alert comes on time while the watch sleeps.
- **Next alert** is what comes next, tests included.
- **Last alerts** has the last 20, the newest first, with the planned time and how late the vibration or sound started. A few seconds are normal. **Missed** means that an alert didn't come, for example because the watch was off or a newer alert took its place. **Only a notification** means that a reminder came during an athan, or that Android didn't let the alert start.
- A yellow line at the top shows what Android doesn't allow the app. Tap it to open the setting.

## How the prayer times are fetched and kept

- The watch fetches the times of today and tomorrow itself, over any internet connection it has.
- It checks every 8 hours, and again when the calculation method (Hanafi or Hanbali) changes. It downloads only if something is missing. Android can delay this while the watch saves battery.
- If an answer is missing the time of an athan, the app ignores it, keeps the saved times and tries again later.
- It keeps the times of the last week. Without a connection for longer, it uses the latest times it has.
- Times and settings can be read after a restart, before the watch is unlocked.

### Dates and time zone

- Kelowna stays on UTC-7 all year since March 2026. The app has this rule built in, because the time zone data on a watch may be older. The time zone set on the watch doesn't matter.
- The server doesn't know this rule yet. In winter its day starts an hour late, at 1:00 AM in Kelowna. The app takes this into account, so times are saved under the right date. It fetches the new day after 1:00 AM.
- If the server is corrected, change the zone in `data/ServerDay.kt`.

## How the code is organised

`wear/` is a Gradle project of its own, separate from the Flutter app. All code is in the module `app`, in the package `com.kelownamasjid.wear`:

| Folder | What it holds |
| --- | --- |
| `time/` | Prayers and times: Kelowna's time, which athan or prayer is past or next, the Friday rules, the Hijri date. Plain Kotlin, without Android |
| `data/` | Fetching and saving the prayer times, the settings, the background update |
| `alerts/` | Athan and reminder: planning, alarms, vibration, sound, notifications, the list of the last alerts |
| `glances/` | What the tile and the complications share: what they show in the next 48 hours, and when they ask for an update |
| `tile/` | The tile |
| `complication/` | The three complications |
| `ui/` | Screens, with Compose for Wear OS. Here: the list of all pages, the language of the app, how it writes a time |
| `ui/main/` | The main screen: countdown, ring and today's times |
| `ui/settings/` | The settings, one page for each |
| `ui/alert/` | The alert screen |
| `ui/test/` | The page to test the alerts |
| `ui/theme/` | Colours |

Texts are in `app/src/main/res/values` (English) and `values-ar` (Arabic). Library versions are in `gradle/libs.versions.toml`.

## Build and test

You need:

- Java 21
- The Android SDK with `platforms;android-36` and `build-tools;36.0.0`, and `ANDROID_HOME` set to its folder. The build doesn't download missing SDK packages.

Run everything from the `wear/` folder:

```bash
cd wear
./gradlew testDebugUnitTest verifyRoborazziDebug lintDebug assembleRelease
```

Tests never use the real server. They use a small one on the computer itself (`FakeServer`).

### Screenshot tests

The tests draw the screens for the 40 mm and 44 mm watch, in English and Arabic, and compare them with the pictures in `app/src/test/screenshots`. If a picture differs, a comparison is saved in `app/build/outputs/roborazzi`.

After changing a screen on purpose, record the pictures again and look at them before you commit them:

```bash
./gradlew recordRoborazziDebug
```

For a new screen, call `roundScreenshots("name") { YourScreen() }` in a test, as in `AlertScreenTest`.

The tile's pictures in `res/drawable-nodpi` and `res/drawable-ar-nodpi` are for the watch's list of tiles. If you change the tile, copy `tile-large-en.png` and `tile-large-ar.png` there as `tile_preview.png`.

### Test on simulated watches

**Actions > Galaxy Watch alert test** tests the alerts on simulated watches with Wear OS 3, 4, 5 and 6. It runs on every push to `add-flipclock-reminders-galaxyWear` that changes the alerts, the times, the settings, the manifest or the test itself. You can also start it by hand. It checks:

- an athan while the watch sleeps and saves battery, and how late it comes
- **Stop** on the alert screen, on the notification and in the open app
- a pause: the watch stays asleep at the athan in it, and the next athan comes without opening the app
- a reminder that an athan replaces, and one that comes during the athan
- a restart of the watch, and an update of the app
- on Wear OS 6, the app on a dimmed display

The log has a line with `PASS`, `FAIL` or `INFO` for each check. `INFO` is what the watch does and the app can't change. Screenshots and logs are at the bottom of the page.

To run it on your own computer, start a simulated watch and then run the script. It changes the watch's settings and the app's data, so don't use it with a real watch:

```bash
./gradlew assembleDebug
watch-test/run.sh app/build/outputs/apk/debug/app-debug.apk
```

### Build on GitHub

Every push to `add-flipclock-reminders-galaxyWear` that changes `wear/` runs the tests and builds a signed test APK. The mobile app has its own build, **Android test build**. It skips pushes that only change the watch app.

- **With the [permanent key](#permanent-key):** each build replaces its app's file on the public [test-builds release](https://github.com/engasa/Kelowa-Prayer-Times-mobile/releases/tag/test-builds). The addresses stay the same, and nobody needs to sign in to download:
  - [kelowna-prayer-times-watch.apk](https://github.com/engasa/Kelowa-Prayer-Times-mobile/releases/download/test-builds/kelowna-prayer-times-watch.apk), the watch app
  - [kelowna-prayer-times-with-flipclock.apk](https://github.com/engasa/Kelowa-Prayer-Times-mobile/releases/download/test-builds/kelowna-prayer-times-with-flipclock.apk), the mobile app
- **Without it:** nothing is published, and the APK is signed with a test key that can change.

In both cases the APK is also on the page of the build for 30 days: open the run under **Actions > Galaxy Watch test build** and download `kelowna-prayer-times-watch` at the bottom. For this you need to be signed in to GitHub, and the download is a ZIP file with the APK in it.

If a screenshot test fails, the same page has `changed-screenshots` with the comparisons.

### Permanent key

**What is the key?** It works like a personal stamp. Every Android app is stamped, or signed, when it is built. Android installs an update only if it has the same stamp as the version before.

**Do the watch and the phone need separate keys?** No. One key is for both apps.

**How does it get into the APK?** You save the key once in the settings of the fork, as two secrets. GitHub then signs every APK with it.

**What happens without it?** The apps work the same, and you can install the APK from the [page of the build](#build-on-github). GitHub then makes a test key for each app, with two drawbacks:

- GitHub deletes the test key after about a week without a build. The next version then doesn't install over the last one: you have to uninstall the app first, and lose its settings.
- The public download page stays empty.

So you can test first and add the key later. Then you uninstall both test apps one last time.

This is set up since December 30, 2026. The steps are here in case the key has to be made again. Only the owner of the fork can do it. Installed apps then have to be uninstalled once.

**1. Create the key on your own computer**

Open a terminal: **Git Bash** on Windows (part of [Git for Windows](https://gitforwindows.org)), **Terminal** on macOS or Linux. Run these commands one after the other. They create the key in a new folder, `kelowna-test-signing` in your home folder:

```bash
mkdir -m 700 ~/kelowna-test-signing
cd ~/kelowna-test-signing
openssl rand -hex 16 > password.txt
MSYS_NO_PATHCONV=1 openssl req -x509 -newkey rsa:4096 -sha256 -days 10000 -nodes -subj "/CN=Kelowna prayer times test builds" -keyout key.pem -out cert.pem
openssl pkcs12 -export -inkey key.pem -in cert.pem -name kelowna-test -passout file:password.txt -out kelowna-test-signing.p12
openssl base64 -A -in kelowna-test-signing.p12 -out kelowna-test-signing.txt
rm key.pem cert.pem
```

Don't change the name `kelowna-test`: the builds look for it. The text after `CN=` can be read by anyone who has the APK, so don't put your own name there.

The folder now has three files:

| File | What it is |
| --- | --- |
| `kelowna-test-signing.p12` | The key |
| `password.txt` | Its password |
| `kelowna-test-signing.txt` | The key as text, for GitHub |

**2. Back up the key and the password**

Save `kelowna-test-signing.p12` and the password in a safe place, for example a password manager. GitHub never shows a secret again. If you lose them, you can't make another update for the installed apps.

Never put these files into the repository, an issue or a chat. The repository is public, and with the key and the password anyone can make an update that Android accepts for your apps.

**3. Add the two secrets on GitHub**

1. Open the [secrets of the fork](https://github.com/engasa/Kelowa-Prayer-Times-mobile/settings/secrets/actions). They are under **Settings > Secrets and variables > Actions**.
2. Click **New repository secret**. Name: `SIGNING_KEYSTORE_BASE64`. Secret: everything in `kelowna-test-signing.txt`, which is one long line. Click **Add secret**.
3. Click **New repository secret** again. Name: `SIGNING_PASSWORD`. Secret: the text in `password.txt`. Click **Add secret**.

These commands copy a file, so that you only have to paste it. Use the same command with `password.txt` for the second secret:

| Computer | Command |
| --- | --- |
| Windows | `clip < kelowna-test-signing.txt` |
| macOS | `pbcopy < kelowna-test-signing.txt` |
| Linux | `cat kelowna-test-signing.txt`, then copy what it shows |

Then delete `kelowna-test-signing.txt`. You don't need it again.

**4. Build both apps again**

Under **Actions**, open the latest run of **Galaxy Watch test build** on `add-flipclock-reminders-galaxyWear` and click **Re-run all jobs**. Do the same with **Android test build**. Both files are then on the release.

If the key or the password is wrong, or only one secret is there, the build stops and says why. It doesn't use the test key instead.

**5. Uninstall both test apps once**

The installed versions have the old test key, so the first version with the permanent key can't replace them. Uninstall the mobile test app and the watch app, then install the new ones. This deletes their settings. After that, updates install normally.

### Sign an APK on your own computer

You only need this if you build the release APK yourself with `./gradlew assembleRelease`. GitHub does it for its own builds.

Without a key, that APK is unsigned and can't be installed. To sign it with the [permanent key](#permanent-key), create the file `wear/key.properties` with these four lines:

```properties
storeFile=/path/to/kelowna-test-signing.p12
storePassword=the text in password.txt
keyAlias=kelowna-test
keyPassword=the text in password.txt
```

On Windows, write the path with `/` too, for example `C:/Users/...`. Git ignores `key.properties`; never commit it or the key.

The APK is then `app/build/outputs/apk/release/app-release.apk`.
