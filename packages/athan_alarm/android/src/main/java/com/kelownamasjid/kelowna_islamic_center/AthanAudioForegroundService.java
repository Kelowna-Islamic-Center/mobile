package com.kelownamasjid.kelowna_islamic_center;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Service;
import android.content.ContentResolver;
import android.content.Context;
import android.content.Intent;
import android.media.AudioAttributes;
import android.media.AudioFocusRequest;
import android.media.AudioManager;
import android.media.MediaPlayer;
import android.media.RingtoneManager;
import android.net.Uri;
import android.os.Build;
import android.os.Handler;
import android.os.IBinder;
import android.os.Looper;
import android.os.PowerManager;
import android.os.SystemClock;
import android.util.Log;

import androidx.annotation.Nullable;
import androidx.core.app.NotificationCompat;

import java.io.File;
import java.io.IOException;
import java.util.ArrayList;
import java.util.List;

public class AthanAudioForegroundService extends Service {
  private static final String TAG = "AthanAudioService";
  // Silent, because this service plays the sound itself. The sound of an existing channel can't be changed, hence the new id.
  private static final String CHANNEL_ID = "athan_playback_silent_channel";
  private static final String OLD_CHANNEL_ID = "athan_playback_channel";
  private static final String CHANNEL_NAME = "Athan Playback";
  // The sound of every reminder, also of one with an own file, and of no athan
  private static final String SOUND_SYSTEM_NOTIFICATION = "system_notification";
  private static final String FINISHED_REMINDER_TAG = "finished_reminder";
  private static final String VOLUME_NOTIFICATION = "notification";
  // The reminder sound can be shorter than a second, and its pop-up disappears with the service.
  private static final long MIN_REMINDER_MILLIS = 6000;
  // Some phone sounds are marked to repeat, which Android does forever at alarm volume.
  private static final long MAX_DEFAULT_REMINDER_MILLIS = 30000;

  // The app and the background engine each listen. Main thread only, like the service itself.
  private static final List<PlaybackListener> playbackListeners = new ArrayList<>();
  private static boolean playing;

  private final Handler handler = new Handler(Looper.getMainLooper());
  private final PlaybackQueue queue = new PlaybackQueue();
  // Of the alert that plays. The finished one is null for an athan.
  private int foregroundId;
  private Notification foregroundNotification;
  @Nullable
  private Notification finishedNotification;
  private long startedAt;
  private MediaPlayer mediaPlayer;
  private AudioManager audioManager;
  private AudioFocusRequest audioFocusRequest;
  // Decides which volume of the phone applies
  private AudioAttributes audioAttributes;

  public interface PlaybackListener {
    void onPlaybackChanged(boolean isPlaying);
  }

  public static void addPlaybackListener(PlaybackListener listener) {
    playbackListeners.add(listener);
  }

  public static void removePlaybackListener(PlaybackListener listener) {
    playbackListeners.remove(listener);
  }

  static boolean isReminder(String soundResName) {
    return SOUND_SYSTEM_NOTIFICATION.equals(soundResName);
  }

  public static boolean isPlaying() {
    return playing;
  }

  /** Stops the sound and removes its notification. Does nothing if nothing plays. */
  public static void stop(Context context) {
    context.stopService(new Intent(context, AthanAudioForegroundService.class));
  }

  private static void setPlaying(boolean isPlaying) {
    if (playing == isPlaying) {
      return;
    }

    playing = isPlaying;
    for (PlaybackListener listener : new ArrayList<>(playbackListeners)) {
      listener.onPlaybackChanged(isPlaying);
    }
  }

  @Override
  public void onCreate() {
    super.onCreate();
    audioManager = (AudioManager) getSystemService(AUDIO_SERVICE);
    ensureNotificationChannel();
  }

  @Override
  public int onStartCommand(Intent intent, int flags, int startId) {
    if (intent == null) {
      stopSelf(startId);
      return START_NOT_STICKY;
    }

    int alarmId = intent.getIntExtra(AthanAlarmScheduler.EXTRA_ALARM_ID, Math.abs((int) System.currentTimeMillis()));
    String title = intent.getStringExtra(AthanAlarmScheduler.EXTRA_TITLE);
    String body = intent.getStringExtra(AthanAlarmScheduler.EXTRA_BODY);
    String soundResName = intent.getStringExtra(AthanAlarmScheduler.EXTRA_SOUND_RES);
    String soundFilePath = intent.getStringExtra(AthanAlarmScheduler.EXTRA_SOUND_FILE);

    title = title == null ? "Athan Reminder" : title;
    body = body == null ? "Prayer time" : body;

    Notification newFinishedNotification = isReminder(soundResName)
      ? buildFinishedReminderNotification(alarmId, title, body)
      : null;

    if (!queue.start(startId, newFinishedNotification != null)) {
      // Android expects this for every start. The athan's own notification keeps its place and its Stop button.
      startForeground(foregroundId, foregroundNotification);
      showFinishedReminder(newFinishedNotification);
      return START_NOT_STICKY;
    }

    // A reminder that is still playing makes way, but its text stays
    showFinishedReminder(finishedNotification);
    finishedNotification = newFinishedNotification;

    audioAttributes = new AudioAttributes.Builder()
      .setUsage(VOLUME_NOTIFICATION.equals(intent.getStringExtra(AthanAlarmScheduler.EXTRA_SOUND_VOLUME))
        ? AudioAttributes.USAGE_NOTIFICATION
        : AudioAttributes.USAGE_ALARM)
      .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
      .build();

    foregroundId = alarmId;
    foregroundNotification = buildForegroundNotification(alarmId, title, body);

    // If another alert is still showing, Android removes its notification when the id changes here.
    startForeground(foregroundId, foregroundNotification);
    startedAt = SystemClock.elapsedRealtime();
    playSound(soundResName == null ? "athan_default" : soundResName, soundFilePath);

    return START_NOT_STICKY;
  }

  @Override
  public void onDestroy() {
    releasePlayer();
    abandonAudioFocus();
    setPlaying(false);
    super.onDestroy();
  }

  @Nullable
  @Override
  public IBinder onBind(Intent intent) {
    return null;
  }

  private void playSound(String soundResName, String soundFilePath) {
    // An earlier alert (e.g. the reminder) may still be playing, so replace it completely.
    releasePlayer();
    abandonAudioFocus();

    requestAudioFocus();

    mediaPlayer = createPlayer(soundResName, soundFilePath);
    if (mediaPlayer == null) {
      finishAlert();
      return;
    }

    mediaPlayer.setWakeMode(this, PowerManager.PARTIAL_WAKE_LOCK);
    mediaPlayer.setOnCompletionListener(this::finishIfCurrent);
    mediaPlayer.setOnErrorListener((player, what, extra) -> {
      finishIfCurrent(player);
      return true;
    });
    mediaPlayer.start();
    setPlaying(true);

    if (finishedNotification != null && (soundFilePath == null || soundFilePath.isEmpty())) {
      handler.postDelayed(this::finishAlert, MAX_DEFAULT_REMINDER_MILLIS);
    }
  }

  /** Ignores callbacks from a player that has been replaced. */
  private void finishIfCurrent(MediaPlayer player) {
    if (player != mediaPlayer) {
      return;
    }

    long remainingMillis = startedAt + MIN_REMINDER_MILLIS - SystemClock.elapsedRealtime();
    if (finishedNotification == null || remainingMillis <= 0) {
      finishAlert();
      return;
    }

    // Nothing plays anymore, so let other sounds return to normal and hide the stop button in the app.
    abandonAudioFocus();
    setPlaying(false);
    handler.postDelayed(this::finishAlert, remainingMillis);
  }

  /**
   * Leaves the reminder text behind as a separate notification, so the service can stay in the
   * foreground until it stops or a newer alert takes over. The id keeps the service alive when
   * a newer alert is already queued but has not reached onStartCommand yet.
   */
  private void finishAlert() {
    showFinishedReminder(finishedNotification);
    finishedNotification = null;
    stopSelf(queue.finish());
  }

  private void showFinishedReminder(@Nullable Notification notification) {
    NotificationManager notificationManager = getSystemService(NotificationManager.class);
    if (notification != null && notificationManager != null) {
      // The tag keeps this apart from the alarm ids. The fixed id lets a newer reminder replace an old one.
      notificationManager.notify(FINISHED_REMINDER_TAG, 0, notification);
    }
  }

  @Nullable
  private MediaPlayer createPlayer(String soundResName, String soundFilePath) {
    if (soundFilePath != null && !soundFilePath.isEmpty()) {
      File file = new File(soundFilePath);
      MediaPlayer player = file.isFile() ? createPlayerFromUri(Uri.fromFile(file)) : null;
      if (player != null) {
        return player;
      }
    }

    // Used for the short reminder, so this must never fall through to a full athan.
    if (isReminder(soundResName)) {
      return createPlayerFromUri(RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION));
    }

    int soundResId = getResources().getIdentifier(soundResName, "raw", getPackageName());
    if (soundResId == 0) {
      soundResId = getResources().getIdentifier("athan_default", "raw", getPackageName());
    }

    return createPlayerFromUri(Uri.parse(ContentResolver.SCHEME_ANDROID_RESOURCE + "://" + getPackageName() + "/" + soundResId));
  }

  /** Returns null if the sound can't be played. MediaPlayer.create is no option, it prepares before the attributes can be set. */
  @Nullable
  private MediaPlayer createPlayerFromUri(Uri uri) {
    MediaPlayer player = new MediaPlayer();
    try {
      player.setAudioAttributes(audioAttributes);
      player.setDataSource(this, uri);
      player.prepare();
      return player;
    } catch (IOException | RuntimeException e) {
      Log.w(TAG, "Could not play " + uri, e);
      player.release();
      return null;
    }
  }

  private void releasePlayer() {
    handler.removeCallbacksAndMessages(null);

    if (mediaPlayer == null) {
      return;
    }

    if (mediaPlayer.isPlaying()) {
      mediaPlayer.stop();
    }

    mediaPlayer.release();
    mediaPlayer = null;
  }

  private void requestAudioFocus() {
    if (audioManager == null) {
      return;
    }

    audioFocusRequest = new AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)
      .setAudioAttributes(audioAttributes)
      .build();

    audioManager.requestAudioFocus(audioFocusRequest);
  }

  private void abandonAudioFocus() {
    if (audioManager == null) {
      return;
    }

    if (audioFocusRequest != null) {
      audioManager.abandonAudioFocusRequest(audioFocusRequest);
      audioFocusRequest = null;
    }
  }

  private Notification buildForegroundNotification(int alarmId, String title, String body) {
    PendingIntent stopPendingIntent = PendingIntent.getBroadcast(
      this,
      alarmId,
      new Intent(this, AthanServiceActionReceiver.class)
        .setAction(AthanServiceActionReceiver.ACTION_STOP_ATHAN),
      PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE
    );

    PendingIntent dismissPendingIntent = PendingIntent.getBroadcast(
      this,
      alarmId + 1,
      new Intent(this, AthanServiceActionReceiver.class)
        .setAction(AthanServiceActionReceiver.ACTION_DISMISS_ATHAN),
      PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE
    );

    return new NotificationCompat.Builder(this, CHANNEL_ID)
      .setSmallIcon(getApplicationInfo().icon)
      .setContentTitle(title)
      .setContentText(body)
      .setPriority(NotificationCompat.PRIORITY_HIGH)
      .setCategory(NotificationCompat.CATEGORY_ALARM)
      .setContentIntent(buildContentPendingIntent(alarmId))
      .setOngoing(false)
      .setDeleteIntent(dismissPendingIntent)
      .setAutoCancel(false)
      // Shown again when a reminder arrives during the athan, which mustn't pop up a second time
      .setOnlyAlertOnce(true)
      .addAction(0, "Stop", stopPendingIntent)
      .build();
  }

  /** Plain and silent: nothing on it may stop the service, since an athan could be playing by then. */
  private Notification buildFinishedReminderNotification(int alarmId, String title, String body) {
    return new NotificationCompat.Builder(this, CHANNEL_ID)
      .setSmallIcon(getApplicationInfo().icon)
      .setContentTitle(title)
      .setContentText(body)
      .setCategory(NotificationCompat.CATEGORY_REMINDER)
      .setContentIntent(buildContentPendingIntent(alarmId))
      .setAutoCancel(true)
      // Only a group summary may alert and there is none, so this makes no sound or heads-up.
      .setGroup(FINISHED_REMINDER_TAG)
      .setGroupAlertBehavior(NotificationCompat.GROUP_ALERT_SUMMARY)
      .build();
  }

  @Nullable
  private PendingIntent buildContentPendingIntent(int alarmId) {
    Intent launchIntent = getPackageManager().getLaunchIntentForPackage(getPackageName());
    if (launchIntent == null) {
      return null;
    }

    return PendingIntent.getActivity(
      this,
      alarmId,
      launchIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TOP),
      PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE
    );
  }

  private void ensureNotificationChannel() {
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
      return;
    }

    NotificationManager notificationManager = getSystemService(NotificationManager.class);
    if (notificationManager == null) {
      return;
    }

    NotificationChannel channel = new NotificationChannel(
      CHANNEL_ID,
      CHANNEL_NAME,
      NotificationManager.IMPORTANCE_HIGH
    );

    channel.setDescription("Foreground playback for Athan alerts");
    channel.setLockscreenVisibility(Notification.VISIBILITY_PUBLIC);
    channel.setSound(null, null);
    notificationManager.deleteNotificationChannel(OLD_CHANNEL_ID);
    notificationManager.createNotificationChannel(channel);
  }
}
