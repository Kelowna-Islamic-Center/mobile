package com.kelownamasjid.wear.alerts

import android.content.ContentResolver
import android.content.Context
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer
import android.net.Uri
import android.os.PowerManager
import android.provider.Settings
import android.util.Log
import androidx.core.net.toUri
import com.kelownamasjid.wear.R
import java.io.IOException

private const val TAG = "AlertSound"

class AlertSound(private val context: Context) {
    private val audioManager = context.getSystemService(AudioManager::class.java)
    private val focus = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)
        .setAudioAttributes(ALARM_AUDIO)
        .build()
    private var player: MediaPlayer? = null

    /**
     * Plays the sound for [kind] once at the alarm volume. Returns false if it can't be heard.
     * If it plays, one of the two is called later, unless [stop] comes first.
     */
    fun start(kind: AlertKind, onEnd: () -> Unit, onError: () -> Unit): Boolean {
        stop()
        if (audioManager.getStreamVolume(AudioManager.STREAM_ALARM) == 0) return false

        val new = MediaPlayer()
        try {
            new.setAudioAttributes(ALARM_AUDIO)
            new.setDataSource(context, uri(kind))
            new.setWakeMode(context, PowerManager.PARTIAL_WAKE_LOCK)
            new.setOnCompletionListener { if (it == player) onEnd() }
            new.setOnErrorListener { failed, what, extra ->
                Log.w(TAG, "Playing failed: $what, $extra")
                if (failed == player) onError()
                true
            }
            new.prepare()
            // Other sounds get quieter. If Android refuses this, the alert plays all the same.
            audioManager.requestAudioFocus(focus)
            player = new
            new.start()
            return true
        } catch (e: IOException) {
            Log.w(TAG, "The sound can't be played", e)
        } catch (e: RuntimeException) {
            // MediaPlayer throws several kinds, depending on what is wrong
            Log.w(TAG, "The sound can't be played", e)
        }
        new.release()
        player = null
        audioManager.abandonAudioFocusRequest(focus)
        return false
    }

    fun stop() {
        // Before releasing it, so that its last callbacks are ignored
        val old = player ?: return
        player = null
        old.release()
        audioManager.abandonAudioFocusRequest(focus)
    }

    private fun uri(kind: AlertKind): Uri = when (kind) {
        AlertKind.ATHAN ->
            "${ContentResolver.SCHEME_ANDROID_RESOURCE}://${context.packageName}/${R.raw.athan_default}".toUri()
        AlertKind.REMINDER -> Settings.System.DEFAULT_NOTIFICATION_URI
    }
}
