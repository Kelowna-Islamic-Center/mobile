package com.kelownamasjid.kelowna_islamic_center;

/** When a pause of the alerts counts. The same rule as in alert_pause_service.dart. */
final class AlertPause {
  // How far the clock of the device can be set back during a pause without ending it
  private static final long CLOCK_TOLERANCE_MILLIS = 10 * 60 * 1000L;

  private AlertPause() {}

  /** One that starts in the future was set while the clock was wrong. A start or end of 0 is missing. */
  static boolean isActive(long startMillis, long endMillis, long nowMillis) {
    return startMillis > 0 && startMillis - CLOCK_TOLERANCE_MILLIS <= nowMillis && nowMillis < endMillis;
  }
}
