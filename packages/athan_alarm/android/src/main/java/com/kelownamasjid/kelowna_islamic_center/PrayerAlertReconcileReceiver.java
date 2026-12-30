package com.kelownamasjid.kelowna_islamic_center;

import android.app.AlarmManager;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;

/**
 * Handles system events that can break the timing of prayer alerts.
 * Native alarms that Android dropped are set again right here. For everything else (plain notifications, alarms from an
 * older app version, a changed clock) a flag tells the prayer_alert_scheduler_service in Dart to reschedule
 * on its next run, in the app or in the background.
 */
public class PrayerAlertReconcileReceiver extends BroadcastReceiver {
  private static final String FLUTTER_PREFS = "FlutterSharedPreferences";
  private static final String DIRTY_KEY = "flutter.prayerAlertNativeDirty";

  @Override
  public void onReceive(Context context, Intent intent) {
    SharedPreferences prefs = context.getSharedPreferences(FLUTTER_PREFS, Context.MODE_PRIVATE);
    prefs.edit().putBoolean(DIRTY_KEY, true).apply();

    String action = intent.getAction();
    if (Intent.ACTION_BOOT_COMPLETED.equals(action)
      || AlarmManager.ACTION_SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED.equals(action)) {
      AthanAlarmScheduler.restoreAlarms(context);
    }
  }
}
