package com.kelownamasjid.kelowna_islamic_center;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertTrue;

import org.junit.Test;

public class PlaybackQueueTest {
  private final PlaybackQueue queue = new PlaybackQueue();

  @Test
  public void reminderDuringAnAthanStaysSilent() {
    assertTrue(queue.start(1, false));
    assertFalse(queue.start(2, true));
    assertFalse(queue.start(3, true));
    // The athan stops the service with the newest id, an older one would leave it running
    assertEquals(3, queue.finish());
  }

  @Test
  public void athanReplacesWhatPlays() {
    assertTrue(queue.start(1, true));
    assertTrue(queue.start(2, false));
    assertFalse(queue.start(3, true));
    assertTrue(queue.start(4, false));
    assertEquals(4, queue.finish());
  }

  @Test
  public void reminderPlaysAfterTheAthan() {
    queue.start(1, false);
    queue.finish();
    assertTrue(queue.start(2, true));
    assertTrue(queue.start(3, true));
  }
}
