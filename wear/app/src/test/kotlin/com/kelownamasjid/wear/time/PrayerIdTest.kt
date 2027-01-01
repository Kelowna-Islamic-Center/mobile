package com.kelownamasjid.wear.time

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class PrayerIdTest {
    @Test
    fun `finds every prayer by its id, whatever the case`() {
        PrayerId.entries.forEach {
            assertEquals(it, PrayerId.fromApiId(it.apiId))
            assertEquals(it, PrayerId.fromApiId(it.apiId.uppercase()))
        }
    }

    @Test
    fun `ignores unknown ids`() {
        assertNull(PrayerId.fromApiId("witr"))
    }
}
