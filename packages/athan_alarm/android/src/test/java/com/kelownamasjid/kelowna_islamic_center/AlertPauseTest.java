package com.kelownamasjid.kelowna_islamic_center;

import static org.junit.Assert.assertEquals;

import org.junit.Test;

public class AlertPauseTest {
  private static final long MINUTE = 60 * 1000L;
  private static final long START = 30_000_000 * MINUTE;
  private static final long END = START + 3 * 24 * 60 * MINUTE;

  @Test
  public void countsFromTenMinutesBeforeItsStartUntilItsEnd() {
    Object[][] steps = {
      {START - 10 * MINUTE - 1, false}, {START - 10 * MINUTE, true}, {START, true}, {END - 1, true}, {END, false},
      // The clock was ahead, and set right again
      {START - 5 * 24 * 60 * MINUTE, false}, {START - 20 * 24 * 60 * MINUTE, false},
    };
    for (Object[] step : steps) {
      assertEquals("" + step[0], step[1], AlertPause.isActive(START, END, (long) step[0]));
    }
  }

  @Test
  public void needsAStart() {
    assertEquals(false, AlertPause.isActive(0, END, START));
    assertEquals(false, AlertPause.isActive(0, 0, START));
  }
}
