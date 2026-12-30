package com.kelownamasjid.kelowna_islamic_center;

import android.app.Activity;
import android.content.ActivityNotFoundException;
import android.content.Context;
import android.content.Intent;
import android.database.Cursor;
import android.graphics.BitmapFactory;
import android.media.MediaCodec;
import android.media.MediaExtractor;
import android.media.MediaFormat;
import android.media.MediaPlayer;
import android.net.Uri;
import android.os.Handler;
import android.os.Looper;
import android.provider.OpenableColumns;

import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.util.HashMap;
import java.util.Map;
import java.util.function.Predicate;
import java.util.regex.Pattern;

import io.flutter.plugin.common.MethodChannel;

/**
 * Lets the user pick an audio file or a picture and keeps a private copy of it: a sound at a fixed path per slot,
 * a picture at a new path each time, because Flutter remembers the pictures it has shown by their path.
 * Except for the copy itself, everything here runs on the main thread, including the final swap,
 * so a pick that was abandoned (see dispose) can never replace the earlier file.
 */
final class CustomFilePicker {
  static final int REQUEST_CODE = 0x4B49;

  private static final long MAX_BYTES = 50L * 1024 * 1024;
  private static final String TEMP_SUFFIX = ".tmp";
  private static final String SLOT_BACKGROUND = "background";
  // CustomAudioSlot in athan_alarm_service.dart. Each has a file of its own, so replacing one never touches another.
  private static final Pattern AUDIO_SLOTS = Pattern.compile("athan(Fajr|Duhr|Asr|Maghrib|Isha)?|reminder");

  private final Activity activity;
  private final Context appContext;
  private final File directory;
  private final Handler mainHandler = new Handler(Looper.getMainLooper());

  // Main thread only. Non-null while a pick is in progress.
  private MethodChannel.Result pendingResult;
  private String pendingSlot;

  private volatile boolean disposed;

  CustomFilePicker(Activity activity) {
    this.activity = activity;
    appContext = activity.getApplicationContext();
    // No-backup storage, since a large file could exceed the auto-backup size limit.
    directory = new File(appContext.getNoBackupFilesDir(), "custom_audio");
    deleteStaleTempFiles();
  }

  void pickAudio(String slot, MethodChannel.Result result) {
    if (slot == null || !AUDIO_SLOTS.matcher(slot).matches()) {
      result.error("bad_args", "Unknown custom audio slot", null);
      return;
    }

    pick(slot, "audio/*", result);
  }

  void pickBackground(MethodChannel.Result result) {
    pick(SLOT_BACKGROUND, "image/*", result);
  }

  private void pick(String slot, String type, MethodChannel.Result result) {

    if (pendingResult != null) {
      result.error("busy", "A pick is already in progress", null);
      return;
    }

    Intent intent = new Intent(Intent.ACTION_OPEN_DOCUMENT)
      .addCategory(Intent.CATEGORY_OPENABLE)
      .setType(type);

    pendingResult = result;
    pendingSlot = slot;

    try {
      activity.startActivityForResult(intent, REQUEST_CODE);
    } catch (ActivityNotFoundException | SecurityException e) {
      takePendingResult().error("copy_failed", "No app available to pick a file", null);
    }
  }

  void onActivityResult(int resultCode, Intent data) {
    if (pendingResult == null) {
      // The activity was recreated while the picker was open, so nobody is waiting any more.
      return;
    }

    Uri uri = resultCode == Activity.RESULT_OK && data != null ? data.getData() : null;
    if (uri == null) {
      takePendingResult().success(null);
      return;
    }

    MethodChannel.Result request = pendingResult;
    boolean isPicture = SLOT_BACKGROUND.equals(pendingSlot);
    File target = new File(directory, isPicture ? SLOT_BACKGROUND + System.currentTimeMillis() : pendingSlot);
    new Thread(() -> copyInBackground(request, uri, target, isPicture), "custom-file-copy").start();
  }

  /** Call before the Flutter engine goes away. An unfinished pick is reported as cancelled. */
  void dispose() {
    disposed = true;
    if (pendingResult != null) {
      takePendingResult().success(null);
    }
  }

  private MethodChannel.Result takePendingResult() {
    MethodChannel.Result result = pendingResult;
    pendingResult = null;
    pendingSlot = null;
    return result;
  }

  private void copyInBackground(MethodChannel.Result request, Uri uri, File target, boolean isPicture) {
    File temp = null;
    try {
      directory.mkdirs();
      temp = File.createTempFile("pick", TEMP_SUFFIX, directory);
      copyToFile(uri, temp);
      if (isPicture) {
        requirePicture(temp);
      } else {
        requirePlayableAudio(temp);
      }
      String name = readDisplayName(uri);

      File copied = temp;
      mainHandler.post(() -> finishPick(request, copied, target, name, isPicture));
    } catch (PickException e) {
      failPick(request, temp, e.code, e.getMessage());
    } catch (IOException | RuntimeException e) {
      failPick(request, temp, "copy_failed", "Could not copy the selected file");
    }
  }

  private void finishPick(MethodChannel.Result request, File temp, File target, String name, boolean isPicture) {
    if (pendingResult != request) {
      temp.delete();
      return;
    }

    // Same directory, so this atomically replaces any earlier file.
    if (!temp.renameTo(target)) {
      temp.delete();
      takePendingResult().error("copy_failed", "Could not save the selected file", null);
      return;
    }

    if (isPicture) {
      deleteFiles(fileName -> fileName.startsWith(SLOT_BACKGROUND) && !fileName.equals(target.getName()));
    }

    Map<String, Object> picked = new HashMap<>();
    picked.put("path", target.getAbsolutePath());
    picked.put("name", name);
    takePendingResult().success(picked);
  }

  private void failPick(MethodChannel.Result request, File temp, String code, String message) {
    if (temp != null) {
      temp.delete();
    }

    mainHandler.post(() -> {
      if (pendingResult == request) {
        takePendingResult().error(code, message, null);
      }
    });
  }

  private void copyToFile(Uri uri, File temp) throws IOException, PickException {
    try (
      InputStream input = appContext.getContentResolver().openInputStream(uri);
      FileOutputStream output = new FileOutputStream(temp)
    ) {
      if (input == null) {
        throw new IOException("Could not open the selected file");
      }

      byte[] buffer = new byte[64 * 1024];
      long total = 0;
      int read;
      while ((read = input.read(buffer)) != -1) {
        if (disposed) {
          throw new IOException("Pick abandoned");
        }

        total += read;
        if (total > MAX_BYTES) {
          throw new PickException("too_large", "The selected file is over 50 MB");
        }

        output.write(buffer, 0, read);
      }

      output.getFD().sync();
    }
  }

  private static void requirePicture(File file) throws PickException {
    BitmapFactory.Options options = new BitmapFactory.Options();
    options.inJustDecodeBounds = true;
    BitmapFactory.decodeFile(file.getPath(), options);
    if (options.outWidth <= 0 || options.outHeight <= 0) {
      throw new PickException("unsupported_file", "The selected file is not a picture");
    }
  }

  private static void requirePlayableAudio(File file) throws PickException {
    MediaExtractor extractor = new MediaExtractor();
    MediaPlayer player = new MediaPlayer();
    try {
      extractor.setDataSource(file.getPath());
      String audioMime = null;
      for (int i = 0; i < extractor.getTrackCount() && audioMime == null; i++) {
        String mime = extractor.getTrackFormat(i).getString(MediaFormat.KEY_MIME);
        if (mime != null && mime.startsWith("audio/")) {
          audioMime = mime;
        }
      }

      if (audioMime == null) {
        throw new PickException("unsupported_file", "The selected file has no audio");
      }

      // Throws if this phone has no decoder for the format.
      MediaCodec.createDecoderByType(audioMime).release();

      player.setDataSource(file.getPath());
      player.prepare();
    } catch (IOException | RuntimeException e) {
      throw new PickException("unsupported_file", "The selected file is not playable audio");
    } finally {
      player.release();
      extractor.release();
    }
  }

  private String readDisplayName(Uri uri) {
    String[] columns = { OpenableColumns.DISPLAY_NAME };
    try (Cursor cursor = appContext.getContentResolver().query(uri, columns, null, null, null)) {
      if (cursor != null && cursor.moveToFirst()) {
        String name = cursor.getString(0);
        if (name != null && !name.trim().isEmpty()) {
          return name;
        }
      }
    } catch (RuntimeException ignored) {
      // The name is only a label, so a provider that fails here should not fail the pick.
    }

    return "Custom file";
  }

  /** Removes what a copy left behind if the app was killed in the middle of it. */
  private void deleteStaleTempFiles() {
    deleteFiles(name -> name.endsWith(TEMP_SUFFIX));
  }

  private void deleteFiles(Predicate<String> isUnneeded) {
    File[] files = directory.listFiles((dir, name) -> isUnneeded.test(name));
    if (files == null) {
      return;
    }

    for (File file : files) {
      file.delete();
    }
  }

  private static final class PickException extends Exception {
    final String code;

    PickException(String code, String message) {
      super(message);
      this.code = code;
    }
  }
}
