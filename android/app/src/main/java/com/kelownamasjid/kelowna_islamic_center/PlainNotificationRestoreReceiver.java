package com.kelownamasjid.kelowna_islamic_center;

import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.util.Log;

import com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

import java.time.LocalDateTime;
import java.time.ZoneId;

/**
 * Lets flutter_local_notifications set its notifications again after a reboot or app update, but without the ones whose
 * time has passed. It would show those at once, e.g. "10 minutes left" hours too late.
 * Reads the list that the plugin stores in loadScheduledNotifications and saveScheduledNotifications (checked in 20.1.0).
 */
public class PlainNotificationRestoreReceiver extends ScheduledNotificationBootReceiver {
	private static final String TAG = "PlainNotificationRestore";
	// Name of both the preferences file and the key in it
	private static final String SCHEDULED_NOTIFICATIONS = "scheduled_notifications";

	@Override
	public void onReceive(Context context, Intent intent) {
		try {
			removeExpired(context.getSharedPreferences(SCHEDULED_NOTIFICATIONS, Context.MODE_PRIVATE), System.currentTimeMillis());
			super.onReceive(context, intent);
		} catch (RuntimeException e) {
			// The next Dart run schedules everything again
			Log.w(TAG, "Could not restore notifications", e);
		}
	}

	static void removeExpired(SharedPreferences prefs, long now) {
		String stored = prefs.getString(SCHEDULED_NOTIFICATIONS, null);
		if (stored == null) {
			return;
		}

		try {
			JSONArray notifications = new JSONArray(stored);
			JSONArray remaining = new JSONArray();
			for (int i = 0; i < notifications.length(); i++) {
				JSONObject notification = notifications.optJSONObject(i);
				if (notification != null && isStillNeeded(notification, now)) {
					remaining.put(notification);
				}
			}

			if (remaining.length() < notifications.length()) {
				prefs.edit().putString(SCHEDULED_NOTIFICATIONS, remaining.toString()).apply();
			}
		} catch (JSONException e) {
			// The plugin can't read it either and would fail on every use
			Log.w(TAG, "Removing an unreadable list of notifications", e);
			prefs.edit().remove(SCHEDULED_NOTIFICATIONS).apply();
		}
	}

	private static boolean isStillNeeded(JSONObject notification, long now) {
		if (notification.has("repeatInterval") || notification.has("repeatIntervalMilliseconds") || notification.has("matchDateTimeComponents")) {
			return true;
		}

		try {
			long time = notification.has("timeZoneName")
				? LocalDateTime.parse(notification.getString("scheduledDateTime"))
					.atZone(ZoneId.of(notification.getString("timeZoneName"))).toInstant().toEpochMilli()
				: notification.getLong("millisecondsSinceEpoch");
			return time > now;
		} catch (JSONException | RuntimeException e) {
			// One bad entry would stop the plugin from restoring the others
			Log.w(TAG, "Dropping a notification without a valid time", e);
			return false;
		}
	}
}
