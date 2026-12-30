package com.kelownamasjid.kelowna_islamic_center;

/** Decides which alert plays: the newest one, but a reminder never interrupts an athan. */
final class PlaybackQueue {
  private boolean isAthanActive;
  private int lastStartId;

  /** For every start of the service. Returns false if the athan goes on and this reminder must stay silent. */
  boolean start(int startId, boolean isReminder) {
    lastStartId = startId;
    if (isReminder && isAthanActive) {
      return false;
    }

    isAthanActive = !isReminder;
    return true;
  }

  /**
   * When the alert that plays is over. Returns the id to stop the service with. It's the last one that arrived, because Android
   * ignores an older one, such as that of an athan after a silent reminder. A newer start that is still on its way keeps the service alive.
   */
  int finish() {
    isAthanActive = false;
    return lastStartId;
  }
}
