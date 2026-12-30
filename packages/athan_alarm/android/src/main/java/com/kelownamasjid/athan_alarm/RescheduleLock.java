package com.kelownamasjid.athan_alarm;

import android.os.Handler;
import android.os.Looper;

import java.util.ArrayDeque;
import java.util.Deque;

import io.flutter.plugin.common.MethodChannel;

/**
 * Lets only one Flutter engine reschedule alerts at a time. The app and Workmanager's background engine share
 * this process, and overlapping runs could bring back an alert that the user just turned off.
 * Main thread only, which is where method calls arrive.
 */
final class RescheduleLock {
  // A run takes a few seconds at most. This only stops a hung one from blocking the other engine for good.
  private static final long MAX_HOLD_MILLIS = 60_000;

  private static final Handler mainHandler = new Handler(Looper.getMainLooper());
  private static final Deque<Request> waiting = new ArrayDeque<>();
  private static Request holder;

  private RescheduleLock() {}

  /** Answers the result with true once the owner has the lock. */
  static void acquire(Object owner, MethodChannel.Result result) {
    waiting.add(new Request(owner, result));
    grantNext();
  }

  static void release(Object owner) {
    if (holder != null && holder.owner == owner) {
      holder = null;
      grantNext();
    }
  }

  /** For an engine that goes away, possibly in the middle of a run. */
  static void abandon(Object owner) {
    waiting.removeIf(request -> request.owner == owner);
    release(owner);
  }

  private static void grantNext() {
    if (holder != null || waiting.isEmpty()) {
      return;
    }

    Request request = waiting.remove();
    holder = request;
    mainHandler.postDelayed(() -> {
      if (holder == request) {
        holder = null;
        grantNext();
      }
    }, MAX_HOLD_MILLIS);
    request.result.success(true);
  }

  private static final class Request {
    final Object owner;
    final MethodChannel.Result result;

    Request(Object owner, MethodChannel.Result result) {
      this.owner = owner;
      this.result = result;
    }
  }
}
