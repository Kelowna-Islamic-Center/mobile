package com.kelownamasjid.wear.data

import android.content.Context
import android.os.UserManager
import androidx.work.BackoffPolicy
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.ExistingWorkPolicy
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import java.util.concurrent.TimeUnit

/** Downloads the prayer times without an open screen, when there is a network. */
object BackgroundUpdate {
    internal const val PERIODIC = "periodic-update"
    internal const val NOW = "update-now"

    private val constraints = Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build()

    /** Survives restarts and app updates, so it's enough to call this when the app starts unlocked. */
    fun schedule(context: Context) {
        val request = PeriodicWorkRequestBuilder<UpdateWorker>(8, TimeUnit.HOURS)
            .setConstraints(constraints)
            .build()
        workManager(context)?.enqueueUniquePeriodicWork(PERIODIC, ExistingPeriodicWorkPolicy.KEEP, request)
    }

    /** Updates as soon as there is a network. Does nothing if the saved times are up to date. */
    fun requestNow(context: Context) {
        if (!context.appData.prayerTimes.needsUpdate()) return
        val request = OneTimeWorkRequestBuilder<UpdateWorker>()
            .setConstraints(constraints)
            .setBackoffCriteria(BackoffPolicy.EXPONENTIAL, 1, TimeUnit.MINUTES)
            .build()
        // An earlier request may be waiting for hours after failures. A running download isn't lost, see the repository.
        workManager(context)?.enqueueUniqueWork(NOW, ExistingWorkPolicy.REPLACE, request)
    }

    /** WorkManager can't be used after a restart until the watch is unlocked. */
    private fun workManager(context: Context): WorkManager? {
        val isUnlocked = context.getSystemService(UserManager::class.java).isUserUnlocked
        return if (isUnlocked) WorkManager.getInstance(context) else null
    }
}

class UpdateWorker(context: Context, parameters: WorkerParameters) : CoroutineWorker(context, parameters) {
    override suspend fun doWork(): Result =
        if (applicationContext.appData.prayerTimes.updateIfNeeded()) Result.success() else Result.retry()
}
