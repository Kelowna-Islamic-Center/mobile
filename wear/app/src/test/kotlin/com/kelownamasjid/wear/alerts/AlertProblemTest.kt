package com.kelownamasjid.wear.alerts

import android.app.Application
import android.app.NotificationManager
import android.content.ComponentName
import android.content.Intent
import android.content.IntentFilter
import android.provider.Settings
import androidx.activity.ComponentActivity
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.annotation.Implementation
import org.robolectric.annotation.Implements
import org.robolectric.shadows.ShadowAlarmManager
import org.robolectric.shadows.ShadowNotificationManager
import org.robolectric.shadows.ShadowSettings

/** Robolectric can't change the answer to this question itself. */
@Implements(NotificationManager::class)
class FullScreenNotificationManager : ShadowNotificationManager() {
    @Implementation
    fun canUseFullScreenIntent() = isAllowed

    companion object {
        var isAllowed = true
    }
}

@RunWith(RobolectricTestRunner::class)
@Config(shadows = [FullScreenNotificationManager::class])
class AlertProblemTest {
    private val app: Application = RuntimeEnvironment.getApplication()

    @Before
    fun setUp() {
        ShadowAlarmManager.setCanScheduleExactAlarms(true)
        FullScreenNotificationManager.isAllowed = true
    }

    private fun addPage(action: String, scheme: String? = null) {
        val filter = IntentFilter(action).apply { scheme?.let(::addDataScheme) }
        val page = ComponentName(app, "Page")
        shadowOf(app.packageManager).addActivityIfNotPresent(page)
        shadowOf(app.packageManager).addIntentFilterForActivity(page, filter.apply { addCategory(Intent.CATEGORY_DEFAULT) })
    }

    private fun openedPage(problem: AlertProblem): String? {
        problem.openSettings(Robolectric.buildActivity(ComponentActivity::class.java).get())
        return shadowOf(app).nextStartedActivity?.action
    }

    @Test
    fun `finds what isn't allowed`() {
        assertEquals(emptyList<AlertProblem>(), AlertProblem.find(app))
        app.shownNotifications().setNotificationsEnabled(false)
        FullScreenNotificationManager.isAllowed = false
        ShadowAlarmManager.setCanScheduleExactAlarms(false)
        assertEquals(AlertProblem.entries, AlertProblem.find(app))
    }

    @Test
    fun `a watch that lets the app open the screen itself needs no full-screen intent`() {
        FullScreenNotificationManager.isAllowed = false
        ShadowSettings.setCanDrawOverlays(true)
        assertEquals(emptyList<AlertProblem>(), AlertProblem.find(app))
    }

    @Test
    fun `opens the setting, else the app's settings, else nothing`() {
        shadowOf(app).checkActivities(true)
        assertNull(openedPage(AlertProblem.FULL_SCREEN))
        addPage(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, "package")
        assertEquals(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, openedPage(AlertProblem.FULL_SCREEN))
        addPage(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT, "package")
        assertEquals(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT, openedPage(AlertProblem.FULL_SCREEN))
        addPage(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
        assertEquals(Settings.ACTION_APP_NOTIFICATION_SETTINGS, openedPage(AlertProblem.NOTIFICATIONS))
    }
}
