package com.kelownamasjid.wear.data

import android.app.Application
import com.kelownamasjid.wear.time.PrayerId
import java.time.Duration
import java.time.Instant
import java.time.LocalDate
import java.time.LocalTime
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.async
import kotlinx.coroutines.cancelAndJoin
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment

private val JUNE_2 = LocalDate.of(2026, 6, 2)

/** Late in the evening in Kelowna, already the next day in UTC. */
private val JUNE_2_LATE = Instant.parse("2026-06-03T06:59:59Z")

/** 00:30 in Kelowna. For the server it is still December 29. */
private val DEC_30_EARLY = Instant.parse("2026-12-30T07:30:00Z")
private val DEC_29 = LocalDate.of(2026, 12, 29)

@RunWith(RobolectricTestRunner::class)
class PrayerTimesRepositoryTest {
    @get:Rule
    val server = FakeServer()

    private val context: Application = RuntimeEnvironment.getApplication()

    @Volatile
    private var now = JUNE_2_LATE

    @Volatile
    private var method = CalculationMethod.HANAFI

    @Volatile
    private var changes = 0

    private fun repository() =
        PrayerTimesRepository(server.api(), PrayerTimesStore(context), { method }, { now }, { changes++ })

    private fun PrayerTimesRepository.fajrTimes() = days.value.associate { it.date to it.times[PrayerId.FAJR] }

    private fun fajr(date: LocalDate, hour: Int = 4) =
        mapOf(date to LocalTime.of(hour, 0), date.plusDays(1) to LocalTime.of(hour, 1))

    @Test
    fun `saves today and tomorrow in Kelowna`() = runBlocking {
        val repository = repository()
        assertTrue(repository.update())
        assertEquals(fajr(JUNE_2), repository.fajrTimes())
        assertEquals(fajr(JUNE_2), repository().fajrTimes())
        assertEquals(1, changes)
    }

    @Test
    fun `needs an update unless both days are saved for the method`() = runBlocking {
        val repository = repository()
        assertTrue(repository.needsUpdate())
        repository.update()
        assertFalse(repository.needsUpdate())
        assertFalse(repository().needsUpdate())

        assertTrue("tomorrow is missing", repository.needsUpdate(now + Duration.ofSeconds(1)))
        assertTrue("both are missing", repository.needsUpdate(now + Duration.ofDays(2)))
        assertTrue("today is missing", repository.needsUpdate(now - Duration.ofDays(1)))
        method = CalculationMethod.HANBALI
        assertTrue("other method", repository.needsUpdate())
    }

    @Test
    fun `downloads only if necessary`() = runBlocking {
        val repository = repository()
        assertTrue(repository.updateIfNeeded())
        assertTrue(repository.updateIfNeeded())
        assertEquals(2, server.requests.size)

        method = CalculationMethod.HANBALI
        assertTrue(repository.updateIfNeeded())
        assertEquals(fajr(JUNE_2, hour = 5), repository.fajrTimes())
    }

    @Test
    fun `keeps the saved times when an update fails`() = runBlocking {
        val repository = repository()
        repository.update()
        now += Duration.ofDays(1)
        // Only the second request fails, today's times alone must not be saved either
        server.answer = { if ("day=tomorrow" in it) 500 to "" else 200 to server.athanTimes(fajr = "03:00 AM") }
        assertFalse(repository.update())
        assertFalse(repository.updateIfNeeded())
        assertEquals(fajr(JUNE_2), repository.fajrTimes())
        assertEquals(fajr(JUNE_2), repository().fajrTimes())
        assertEquals(1, changes)
    }

    @Test
    fun `an answer without one of the athans doesn't replace a complete saved day`() = runBlocking {
        val repository = repository()
        repository.update()
        val saved = repository.days.value
        now += Duration.ofDays(1)
        server.answer = { query ->
            val (status, text) = server.usualAnswer(query)
            status to if ("day=tomorrow" in query) text else text.replace("\"fajr\"", "\"other\"")
        }
        assertFalse(repository.updateIfNeeded())
        assertEquals(saved, repository.days.value)
        assertEquals(saved, repository().days.value)
        assertEquals(1, changes)
        assertTrue("tries again later", repository.needsUpdate())

        server.answer = server::usualAnswer
        assertTrue(repository.updateIfNeeded())
        assertFalse(repository.needsUpdate())
    }

    @Test
    fun `downloads again when midnight passes meanwhile`() = runBlocking {
        server.answer = { query ->
            if ("day=tomorrow" in query) now = JUNE_2_LATE + Duration.ofSeconds(2)
            server.usualAnswer(query)
        }
        val repository = repository()
        assertTrue(repository.update())
        assertEquals(4, server.requests.size)
        assertEquals(fajr(JUNE_2.plusDays(1)), repository.fajrTimes())
    }

    @Test
    fun `downloads again when the method changes meanwhile`() = runBlocking {
        server.answer = { query -> server.usualAnswer(query).also { method = CalculationMethod.HANBALI } }
        val repository = repository()
        assertTrue(repository.update())
        assertEquals(listOf("", "day=tomorrow", "method=hanbali", "day=tomorrow&method=hanbali"), server.requests)
        assertEquals(fajr(JUNE_2, hour = 5), repository.fajrTimes())
        assertFalse(repository.needsUpdate())
    }

    @Test
    fun `gives up without saving when the day changes every time`() = runBlocking {
        server.answer = { query -> server.usualAnswer(query).also { now += Duration.ofDays(1) } }
        val repository = repository()
        assertFalse(repository.update())
        assertEquals(4, server.requests.size)
        assertTrue(repository.days.value.isEmpty())
    }

    @Test
    fun `overlapping updates share a download, even if the first caller is cancelled`() = runBlocking {
        val asked = CountDownLatch(1)
        val release = CountDownLatch(1)
        server.answer = { query ->
            asked.countDown()
            release.await()
            server.usualAnswer(query)
        }
        val repository = repository()
        val first = async(start = CoroutineStart.UNDISPATCHED) { repository.update() }
        assertTrue(asked.await(5, TimeUnit.SECONDS))
        val second = async(start = CoroutineStart.UNDISPATCHED) { repository.update() }
        first.cancelAndJoin()
        release.countDown()
        assertTrue(second.await())
        assertEquals(2, server.requests.size)

        assertTrue(repository.update())
        assertEquals(4, server.requests.size)
    }

    @Test
    fun `in winter waits until 1 AM for the server's new day`() = runBlocking {
        now = Instant.parse("2026-12-29T19:00:00Z")
        val repository = repository()
        repository.update()
        now = DEC_30_EARLY
        assertTrue(repository.updateIfNeeded())
        now = Instant.parse("2026-12-30T07:59:59Z")
        assertTrue(repository.updateIfNeeded())
        assertEquals(2, server.requests.size)

        now = Instant.parse("2026-12-30T08:00:00Z")
        assertTrue(repository.needsUpdate())
        assertTrue(repository.updateIfNeeded())
        assertEquals(
            mapOf(DEC_29 to LocalTime.of(4, 0)) + fajr(DEC_29.plusDays(1)),
            repository.fajrTimes(),
        )
    }

    @Test
    fun `a first start before 1 AM in winter saves yesterday and today`() = runBlocking {
        now = DEC_30_EARLY
        val repository = repository()
        assertTrue(repository.updateIfNeeded())
        assertEquals(fajr(DEC_29), repository.fajrTimes())
        assertFalse(repository.needsUpdate())
    }

    @Test
    fun `downloads again when the server's day changes meanwhile in winter`() = runBlocking {
        now = Instant.parse("2026-12-30T07:59:59Z")
        server.answer = { query ->
            if ("day=tomorrow" in query) now = Instant.parse("2026-12-30T08:00:01Z")
            server.usualAnswer(query)
        }
        val repository = repository()
        assertTrue(repository.update())
        assertEquals(4, server.requests.size)
        assertEquals(fajr(DEC_29.plusDays(1)), repository.fajrTimes())
    }

    @Test
    fun `midnight in Kelowna during a download changes nothing in winter`() = runBlocking {
        now = Instant.parse("2026-12-30T06:59:59Z")
        server.answer = { query -> server.usualAnswer(query).also { now = DEC_30_EARLY } }
        val repository = repository()
        assertTrue(repository.update())
        assertEquals(2, server.requests.size)
        assertEquals(fajr(DEC_29), repository.fajrTimes())
    }

    @Test
    fun `in summer the server's new day starts at midnight`() = runBlocking {
        val repository = repository()
        repository.update()
        now = Instant.parse("2026-06-03T07:30:00Z") // 00:30
        assertTrue(repository.needsUpdate())
        assertTrue(repository.updateIfNeeded())
        assertEquals(
            mapOf(JUNE_2 to LocalTime.of(4, 0)) + fajr(JUNE_2.plusDays(1)),
            repository.fajrTimes(),
        )
    }
}
