package com.kelownamasjid.kelowna_islamic_center;

import android.app.AlarmManager;
import android.app.PendingIntent;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.os.Build;
import android.util.Log;

import org.json.JSONException;
import org.json.JSONObject;

import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Set;

/**
 * Sets, stores and cancels the native alarms. Its stored data needs no lock: the app, the background engine and the
 * receivers all run in one process and call this on the main thread, so calls never overlap.
 */
public final class AthanAlarmScheduler {
  public static final String EXTRA_ALARM_ID = "alarm_id";
  public static final String EXTRA_TITLE = "title";
  public static final String EXTRA_BODY = "body";
  public static final String EXTRA_SOUND_RES = "sound_res";
  public static final String EXTRA_SOUND_FILE = "sound_file";
  // "notification", or anything else for the alarm volume
  public static final String EXTRA_SOUND_VOLUME = "sound_volume";

  private static final String TAG = "AthanAlarmScheduler";
  private static final String PREFS = "athan_alarm_prefs";
  // Followed by the alarm id. Android forgets alarms on a reboot, so each one keeps all it takes to set it again.
  // One entry per alarm, so storing or removing one never rewrites another.
  private static final String KEY_ALARM_PREFIX = "alarm_";
  // Alarms set by app versions up to 5.0.2, which stored only their ids. Never added to any more.
  private static final String KEY_LEGACY_IDS = "scheduled_athan_ids";

  static final String FLUTTER_PREFS = "FlutterSharedPreferences";
  // pausedUntilKey in alert_pause_service.dart
  private static final String KEY_PAUSED_UNTIL = "flutter.alertsPausedUntil";
  // An end further away was set while the clock was wrong. The same limit as in alert_pause_service.dart.
  private static final long LONGEST_PAUSE_MILLIS = 8 * 24 * 60 * 60 * 1000L;

  private AthanAlarmScheduler() {}

  public static void scheduleAthanAlarm(
    Context context,
    int id,
    long triggerAtMillis,
    String title,
    String body,
    String soundResName,
    String soundFilePath,
    String soundVolume
  ) {
    JSONObject alarm = new JSONObject();
    try {
      alarm.put("triggerAtMillis", triggerAtMillis);
      alarm.put("title", title);
      alarm.put("body", body);
      alarm.put("soundResName", soundResName);
      alarm.put("soundFilePath", soundFilePath);
      alarm.put("soundVolume", soundVolume);
    } catch (JSONException e) {
      throw new IllegalArgumentException(e);
    }

    setExactAlarm(context, id, alarm);
    // Stored last, so an alarm that could not be set is not restored later on top of its replacement.
    prefs(context).edit().putString(KEY_ALARM_PREFIX + id, alarm.toString()).apply();
  }

  /**
   * Sets the stored alarms again after Android dropped them, and forgets those whose time has passed.
   * Setting an alarm that still exists only replaces it.
   */
  static void restoreAlarms(Context context) {
    long now = System.currentTimeMillis();

    for (int id : readScheduledIds(context)) {
      String stored = prefs(context).getString(KEY_ALARM_PREFIX + id, null);
      if (stored == null) {
        // From an older app version. The next Dart run replaces it.
        continue;
      }

      try {
        JSONObject alarm = new JSONObject(stored);
        if (alarm.getLong("triggerAtMillis") <= now) {
          removeStoredAlarm(context, id);
        } else {
          setExactAlarm(context, id, alarm);
        }
      } catch (JSONException | RuntimeException e) {
        // Must not stop the other alarms. The next Dart run schedules this one again.
        Log.w(TAG, "Could not restore alarm " + id, e);
      }
    }
  }

  public static void cancelAthanAlarm(Context context, int id) {
    AlarmManager alarmManager = (AlarmManager) context.getSystemService(Context.ALARM_SERVICE);
    if (alarmManager != null) {
      PendingIntent pendingIntent = buildAlarmPendingIntent(context, id, "", "", "athan_default", null, null);
      alarmManager.cancel(pendingIntent);
      pendingIntent.cancel();
    }

    removeStoredAlarm(context, id);
  }

  /** An empty list cancels every alarm that is still tracked. */
  public static void cancelAthanAlarms(Context context, List<Integer> ids) {
    if (ids == null || ids.isEmpty()) {
      ids = new ArrayList<>(readScheduledIds(context));
    }

    for (int id : ids) {
      cancelAthanAlarm(context, id);
    }
  }

  /**
   * Whether the user paused the alerts. The scheduler in Dart already leaves out the ones in a pause. This is for those that
   * go off before it has run, or that restoreAlarms brings back.
   */
  static boolean isPaused(Context context) {
    long remaining = context.getSharedPreferences(FLUTTER_PREFS, Context.MODE_PRIVATE).getLong(KEY_PAUSED_UNTIL, 0) - System.currentTimeMillis();
    return remaining > 0 && remaining <= LONGEST_PAUSE_MILLIS;
  }

  public static void markFired(Context context, int id) {
    removeStoredAlarm(context, id);
  }

  public static void startAthanAudioNow(
    Context context,
    int id,
    String title,
    String body,
    String soundResName,
    String soundFilePath,
    String soundVolume
  ) {
    Intent serviceIntent = new Intent(context, AthanAudioForegroundService.class)
      .putExtra(EXTRA_ALARM_ID, id)
      .putExtra(EXTRA_TITLE, title)
      .putExtra(EXTRA_BODY, body)
      .putExtra(EXTRA_SOUND_RES, soundResName)
      .putExtra(EXTRA_SOUND_FILE, soundFilePath)
      .putExtra(EXTRA_SOUND_VOLUME, soundVolume);

    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
      context.startForegroundService(serviceIntent);
    } else {
      context.startService(serviceIntent);
    }
  }

  /** Throws if exact alarms are not allowed: an inexact one may not start the playback service on Android 12+. */
  private static void setExactAlarm(Context context, int id, JSONObject alarm) {
    AlarmManager alarmManager = (AlarmManager) context.getSystemService(Context.ALARM_SERVICE);
    if (alarmManager == null
      || (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && !alarmManager.canScheduleExactAlarms())) {
      throw new IllegalStateException("Exact alarms are not allowed");
    }

    PendingIntent pendingIntent = buildAlarmPendingIntent(
      context,
      id,
      alarm.optString("title"),
      alarm.optString("body"),
      alarm.optString("soundResName", "athan_default"),
      alarm.has("soundFilePath") ? alarm.optString("soundFilePath") : null,
      alarm.optString("soundVolume")
    );

    long triggerAtMillis = alarm.optLong("triggerAtMillis");
    boolean isAthan = !AthanAudioForegroundService.SOUND_SYSTEM_NOTIFICATION.equals(alarm.optString("soundResName"));
    if (isAthan && Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
      // While the phone sleeps, Android 8 to 11 deliver only one "allow while idle" alarm per app every 9 minutes, so a
      // reminder shortly before could delay the athan. An alarm clock has no such limit, but shows an icon in the status bar.
      alarmManager.setAlarmClock(new AlarmManager.AlarmClockInfo(triggerAtMillis, buildShowAppPendingIntent(context)), pendingIntent);
    } else {
      alarmManager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAtMillis, pendingIntent);
    }
  }

  /** Opens the app when the user taps the alarm in the system UI. Null if there is nothing to open. */
  private static PendingIntent buildShowAppPendingIntent(Context context) {
    Intent launchIntent = context.getPackageManager().getLaunchIntentForPackage(context.getPackageName());
    return launchIntent == null
      ? null
      : PendingIntent.getActivity(context, 0, launchIntent, PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
  }

  private static PendingIntent buildAlarmPendingIntent(
    Context context,
    int id,
    String title,
    String body,
    String soundResName,
    String soundFilePath,
    String soundVolume
  ) {
    Intent receiverIntent = new Intent(context, AthanAlarmReceiver.class)
      .putExtra(EXTRA_ALARM_ID, id)
      .putExtra(EXTRA_TITLE, title)
      .putExtra(EXTRA_BODY, body)
      .putExtra(EXTRA_SOUND_RES, soundResName)
      .putExtra(EXTRA_SOUND_FILE, soundFilePath)
      .putExtra(EXTRA_SOUND_VOLUME, soundVolume);

    return PendingIntent.getBroadcast(
      context,
      id,
      receiverIntent,
      PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE
    );
  }

  private static SharedPreferences prefs(Context context) {
    return context.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
  }

  private static Set<Integer> readScheduledIds(Context context) {
    Set<String> raw = new HashSet<>(prefs(context).getStringSet(KEY_LEGACY_IDS, new HashSet<>()));
    for (String key : prefs(context).getAll().keySet()) {
      if (key.startsWith(KEY_ALARM_PREFIX)) {
        raw.add(key.substring(KEY_ALARM_PREFIX.length()));
      }
    }

    Set<Integer> ids = new HashSet<>();
    for (String value : raw) {
      try {
        ids.add(Integer.parseInt(value));
      } catch (NumberFormatException ignored) {
      }
    }

    return ids;
  }

  private static void removeStoredAlarm(Context context, int id) {
    SharedPreferences.Editor editor = prefs(context).edit().remove(KEY_ALARM_PREFIX + id);

    Set<String> legacyIds = new HashSet<>(prefs(context).getStringSet(KEY_LEGACY_IDS, new HashSet<>()));
    if (legacyIds.remove(String.valueOf(id))) {
      editor.putStringSet(KEY_LEGACY_IDS, legacyIds);
    }

    editor.apply();
  }
}
