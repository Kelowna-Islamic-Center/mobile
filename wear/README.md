# Kelowna prayer times for Galaxy Watch

A standalone Wear OS app that shows the Kelowna prayer times and alerts you. It doesn't need a phone. It is made for the Galaxy Watch 5 and works on Wear OS 3 and newer (Android 11 to 16).

## What it does

The app is in development. **Working now:**

- The app shows the next athan and today's times, in English or Arabic, and saves them for offline use. The final design comes later
- Athan and reminder alerts with vibration or sound, also after a restart
- A page to test the alerts

**Not built yet:**

- Main screen with the next prayer and a countdown
- Settings. Until then every athan is on, reminders are off, and only the alert type can be changed, on the test page
- A tile with the next prayer
- Two complications for the watch face: the past athan and the next athan

## How the code is organised

`wear/` is a Gradle project of its own, separate from the Flutter app. All code is in the module `app`, in the package `com.kelownamasjid.wear`:

| Folder | What it holds |
| --- | --- |
| `time/` | Prayers and times: Kelowna's time, which athan or prayer is past or next, the Friday rules. Plain Kotlin, without Android |
| `data/` | Fetching and saving the prayer times, the settings, the background update |
| `alerts/` | Athan and reminder: planning, alarms, vibration, sound, notifications, the list of the last alerts |
| `ui/` | Screens, with Compose for Wear OS. Also the language of the app and how it writes a time |
| `ui/alert/` | The screen that opens when an alert starts |
| `ui/test/` | The page to test the alerts |
| `ui/theme/` | Colours |

Texts are in `app/src/main/res/values` (English) and `values-ar` (Arabic). Library versions are in `gradle/libs.versions.toml`.

## How the prayer times are fetched and kept

- The watch fetches the times of today and tomorrow itself, over any internet connection it has.
- It checks every 8 hours, and again when the calculation method (Hanafi or Hanbali) changes. It downloads only if something is missing. Android can delay this while the watch saves battery.
- It keeps the times of the last week. Without a connection for longer, it uses the latest times it has.
- Times and settings can be read after a restart, before the watch is unlocked.

### Dates and time zone

- Kelowna stays on UTC-7 all year since March 2026. The app has this rule built in, because the time zone data on a watch may be older. The time zone set on the watch doesn't matter.
- The server doesn't know this rule yet. In winter its day starts an hour late, at 1:00 AM in Kelowna. The app takes this into account, so times are saved under the right date. It fetches the new day after 1:00 AM.
- If the server is corrected, change the zone in `data/ServerDay.kt`.

## How alerts work

- The app plans the alerts of the next 48 hours and saves this plan. It plans again after every alert and prayer, and whenever the times or the settings change.
- Each alert has an alarm of the kind that alarm clock apps use, because Android delays it least while the watch saves battery. The watch may show it as the next alarm.
- The app also wakes at every prayer without an alert, to keep its times up to date.
- The alarms only wake the app. What it does then comes from the saved plan, so an alert doesn't come twice.
- After a restart, an app update or a change of the clock, the app sets its alarms again. This works before the watch is unlocked.
- If the watch was off or busy, an alert still comes up to 10 minutes late. After that it is skipped. If several are due, only the latest comes.

| Alert | Vibrate | Sound |
| --- | --- | --- |
| Athan | 30 seconds | The athan once, about 3 minutes |
| Reminder | Twice, briefly | The watch's notification sound, at most 10 seconds |

The sound uses the alarm volume. If that is 0 or the sound can't be played, the watch vibrates instead. A reminder shows for 15 seconds, then a quiet notification stays until the athan.

### Without permission

- **Notifications off:** alerts still vibrate or play, but the alert screen doesn't open. Open the app to stop the alert.
- **Alert screen not allowed to open by itself** (Android 14 and newer): there is only a notification with a Stop button.
- **Exact alarms off** (only possible on Android 12): alerts can be late, and there is only a notification that vibrates.

If the app is force-stopped in the watch's settings, Android removes its alarms. Open the app once to set them again.

### Test the alerts

Open the app and scroll down to **Test alert**.

- **Athan now** and **Reminder now** show the alert at once.
- **Athan in 1 minute** and **Athan in 15 minutes** set a real alarm. Use the longer one, leave the app and let the screen turn off, to see whether the alert comes on time while the watch sleeps.
- **Next alert** is what comes next, tests included.
- **Last alerts** has the last 20, the newest first, with the planned time and how late the vibration or sound started. A few seconds are normal. **Missed** means that an alert didn't come, for example because the watch was off or a newer alert took its place. **Only a notification** means that Android didn't let the alert start.
- A yellow line at the top shows what Android doesn't allow the app. Tap it to open the setting.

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

### Signing

Without a key, the release APK is unsigned and can't be installed. To sign it, create `wear/key.properties`. Git ignores this file; never commit it or the key.

```properties
storeFile=/path/to/your.keystore
storePassword=...
keyAlias=...
keyPassword=...
```

The APK is then `app/build/outputs/apk/release/app-release.apk`.

### Build on GitHub

Every push to `galaxy-watch-app` that changes `wear/` runs the tests and builds a signed test APK. Open the run under **Actions > Galaxy Watch test build** and download `kelowna-prayer-times-watch` at the bottom of the page. You need to be signed in to GitHub. The APK is kept for 30 days.

If a screenshot test fails, the same page has `changed-screenshots` with the comparisons.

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

5. Unzip the download from GitHub and install the APK:

   ```bash
   adb install -r kelowna-prayer-times-watch.apk
   ```

6. Turn **Wireless debugging** off again. It drains the battery.

You pair only once. For the next version, repeat steps 4 to 6. The port can change each time.

If `adb` reports more than one device, add `-s WATCH_IP:PORT` after `adb`.

### If the update is refused

Android installs an update only if it is signed with the same key. GitHub deletes the test key after about a week without a build, and the next build then makes a new one. In that case `adb` shows `INSTALL_FAILED_UPDATE_INCOMPATIBLE`. Uninstall the app first, then install it again. This deletes its settings.

```bash
adb uninstall com.kelownamasjid.kelowna_islamic_center.wear
```
