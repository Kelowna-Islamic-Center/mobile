# Kelowna prayer times for Galaxy Watch

A standalone Wear OS app that shows the Kelowna prayer times and alerts you. It doesn't need a phone. It is made for the Galaxy Watch 5 and works on Wear OS 3 and newer (Android 11 to 16).

## What it does

The app is in development. **Working now:**

- The app starts and shows its name, in English or Arabic

**Not built yet:**

- Fetching the prayer times and saving them for offline use
- Main screen with the next prayer, a countdown and the times of the day
- Athan and reminder on or off for each prayer, with vibration or sound
- A tile with the next prayer
- Two complications for the watch face: the past athan and the next athan

## How the code is organised

`wear/` is a Gradle project of its own, separate from the Flutter app. All code is in the module `app`, in the package `com.kelownamasjid.wear`:

| Folder | What it holds |
| --- | --- |
| `time/` | Prayers and times. Plain Kotlin, without Android |
| `ui/` | Screens, with Compose for Wear OS |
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

### Screenshot tests

The tests draw the screens for the 40 mm and 44 mm watch, in English and Arabic, and compare them with the pictures in `app/src/test/screenshots`. If a picture differs, a comparison is saved in `app/build/outputs/roborazzi`.

After changing a screen on purpose, record the pictures again and look at them before you commit them:

```bash
./gradlew recordRoborazziDebug
```

For a new screen, call `roundScreenshots("name") { YourScreen() }` in a test, as in `MainScreenScreenshotTest`.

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
