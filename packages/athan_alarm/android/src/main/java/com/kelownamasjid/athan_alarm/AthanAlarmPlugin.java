package com.kelownamasjid.athan_alarm;

import android.content.Context;

import androidx.annotation.NonNull;

import com.kelownamasjid.kelowna_islamic_center.AthanAlarmScheduler;
import com.kelownamasjid.kelowna_islamic_center.AthanAudioForegroundService;

import java.util.ArrayList;
import java.util.List;

import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;

/**
 * Registers the alarm channel in every Flutter engine, including the one Workmanager starts without an activity.
 * An exception thrown while handling a call reaches Dart as a PlatformException.
 */
public class AthanAlarmPlugin implements FlutterPlugin, MethodChannel.MethodCallHandler {
  private static final String CHANNEL = "com.kelownamasjid.kelowna_islamic_center/athan_alarm";

  private Context context;
  private MethodChannel channel;
  private final AthanAudioForegroundService.PlaybackListener playbackListener =
    isPlaying -> channel.invokeMethod("playbackChanged", isPlaying);

  @Override
  public void onAttachedToEngine(@NonNull FlutterPluginBinding binding) {
    context = binding.getApplicationContext();
    channel = new MethodChannel(binding.getBinaryMessenger(), CHANNEL);
    channel.setMethodCallHandler(this);
    AthanAudioForegroundService.addPlaybackListener(playbackListener);
  }

  @Override
  public void onDetachedFromEngine(@NonNull FlutterPluginBinding binding) {
    AthanAudioForegroundService.removePlaybackListener(playbackListener);
    channel.setMethodCallHandler(null);
    RescheduleLock.abandon(this);
  }

  @Override
  public void onMethodCall(@NonNull MethodCall call, @NonNull MethodChannel.Result result) {
    switch (call.method) {
      case "isAthanAlarmServiceAvailable":
        result.success(true);
        return;
      case "acquireRescheduleLock":
        RescheduleLock.acquire(this, result);
        return;
      case "releaseRescheduleLock":
        RescheduleLock.release(this);
        result.success(null);
        return;
      case "scheduleAthanAlarm": {
        Integer id = call.argument("id");
        Long triggerAtMillis = call.argument("triggerAtMillis");
        String title = call.argument("title");
        String body = call.argument("body");
        String soundResName = call.argument("soundResName");
        String soundFilePath = call.argument("soundFilePath");
        String soundVolume = call.argument("soundVolume");

        if (id == null || triggerAtMillis == null || title == null || body == null) {
          result.error("bad_args", "Missing required scheduleAthanAlarm arguments", null);
          return;
        }

        AthanAlarmScheduler.scheduleAthanAlarm(
          context,
          id,
          triggerAtMillis,
          title,
          body,
          soundResName == null ? "athan_default" : soundResName,
          soundFilePath,
          soundVolume
        );

        result.success(null);
        return;
      }
      case "cancelAthanAlarm": {
        Integer id = call.argument("id");
        if (id == null) {
          result.error("bad_args", "Missing id", null);
          return;
        }

        AthanAlarmScheduler.cancelAthanAlarm(context, id);
        result.success(null);
        return;
      }
      case "cancelAthanAlarms": {
        List<Integer> ids = new ArrayList<>();
        List<?> rawIds = call.argument("ids");
        if (rawIds != null) {
          for (Object rawId : rawIds) {
            if (rawId instanceof Integer) {
              ids.add((Integer) rawId);
            }
          }
        }

        AthanAlarmScheduler.cancelAthanAlarms(context, ids);
        result.success(null);
        return;
      }
      case "isPlaying":
        result.success(AthanAudioForegroundService.isPlaying());
        return;
      case "stopPlayback":
        AthanAudioForegroundService.stop(context);
        result.success(null);
        return;
      case "triggerTestAthanNow": {
        String title = call.argument("title");
        String body = call.argument("body");
        String soundResName = call.argument("soundResName");
        String soundFilePath = call.argument("soundFilePath");
        String soundVolume = call.argument("soundVolume");

        AthanAlarmScheduler.startAthanAudioNow(
          context,
          Math.abs((int) System.currentTimeMillis()),
          title == null ? "Athan Reminder" : title,
          body == null ? "Test Athan alert" : body,
          soundResName == null ? "athan_default" : soundResName,
          soundFilePath,
          soundVolume
        );

        result.success(null);
        return;
      }
      default:
        result.notImplemented();
    }
  }
}
